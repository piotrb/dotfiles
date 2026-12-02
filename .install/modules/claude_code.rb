# frozen_string_literal: true

require 'fileutils'
require 'json'

require_relative './_common'

# Manages Claude Code settings from install.rb (and overlays):
#
#   claude_code do
#     env 'ENABLE_LSP_TOOL', '1'   # ensure settings.json env.ENABLE_LSP_TOOL == "1"
#     unset_env 'OLD_FLAG'         # ensure settings.json env has no OLD_FLAG key
#     set 'worktree.baseRef', 'head' # ensure a dotted key equals a value (any JSON)
#     unset 'someOldSetting'       # ensure a dotted key is absent
#
#     permissions do
#       allow 'SendMessage'          # ensure permissions.allow includes this rule
#       ask 'Bash(git push *)'       # ensure permissions.ask includes this rule
#     end
#
#     marketplace 'mine', directory: '~/plugins', auto_update: true do  # or git: / github:
#       plugin 'foo'                 # enabledPlugins["foo@mine"] = true, no options
#       plugin 'bar' do
#         option 'debug', true       # pluginConfigs["bar@mine"].options == exactly these
#       end
#     end
#     plugin 'baz@claude-plugins-official'
#   end
#
# Layers: every `claude_code` block in a plan (the base, then overlays from
# ~/.dotfiles-overlay) is evaluated in order on one shared state, so later ones
# can add to or override earlier ones:
#
#   marketplace 'mine' do          # reopen by name (a source replaces the old one)
#     plugin 'bar' do              # a block replaces that plugin's options
#       option 'debug', false
#     end
#     drop_plugin 'foo'            # opt out of a plugin an earlier layer declared
#   end
#   drop_marketplace 'other'       # ...or a whole marketplace and its plugins
#   set 'theme', 'light'           # later set/unset of the same key wins
#
# A source-less marketplace that is well known (claude-plugins-official) is
# declared with its known source; any other source-less one only scopes plugins.
# `env` is owned exactly too: once any env var is declared, every other key
# already in settings.json env is planned for removal. `permissions` rules are
# the opposite: they accumulate across layers and are only ever added, so rules
# already in the file (e.g. ones allowed by hand) are kept.
# Marketplaces with a source are owned exactly: any other entry already in
# extraKnownMarketplaces is planned for removal (unless none are declared).
# Likewise, inside a marketplace block, enabledPlugins / pluginConfigs entries
# for that marketplace that aren't declared as plugins are planned for removal.
#
# Only purpose-built commands are public. They all compile down to operations
# on the internal SettingsFile engine, which plans one write per file.
class ClaudeCodeDSL < BasicObject
  MARKETPLACE_SOURCES = %i[directory git github].freeze

  # Marketplaces that need no source in the DSL: declaring one without a source
  # adds its extraKnownMarketplaces entry from here.
  KNOWN_MARKETPLACES = {
    'claude-plugins-official' => { github: 'anthropics/claude-plugins-official' }
  }.freeze

  def self.read(blocks)
    interface = new
    blocks.each { |block| interface.__layer(&block) }
    interface.__finish
  end

  def initialize
    @settings = {}             # key path => op (later set/unset of a key replaces it)
    @marketplaces = {}         # name => extraKnownMarketplaces entry
    @scoped_marketplaces = {}  # names that had a block: their plugins are owned exactly
    @plugins = {}              # plugin id => options
    @permissions = {}          # 'allow' / 'ask' => rules
    @dropped_plugins = {}
    @dropped_marketplaces = {}
    @marketplace = nil
    @layer_plugins = {}
  end

  # Evaluates one claude_code block on top of what earlier ones declared.
  def __layer(&block)
    @layer_plugins = {}
    @marketplace = nil
    instance_eval(&block)
  end

  # Turns the merged state into ops for the settings engine.
  def __finish
    entries = @settings.values
    env_names = @settings.values.filter_map { |op, path, _| path[1] if op == :set && path.length == 2 && path[0] == 'env' }
    entries << [:only_keys, ['env'], env_names] unless env_names.empty?
    @permissions.each { |list, rules| entries << [:include_all, ['permissions', list], rules] }
    @marketplaces.each { |name, entry| entries << [:set, ['extraKnownMarketplaces', name], entry] }
    @plugins.each do |id, options|
      entries << [:set, ['enabledPlugins', id], true]
      options.each { |key, value| entries << [:set, ['pluginConfigs', id, 'options', key], value] }
      entries << [:only_keys, ['pluginConfigs', id, 'options'], options.keys]
    end
    @dropped_marketplaces.each_key { |name| entries << [:unset, ['extraKnownMarketplaces', name]] }
    entries << [:only_keys, ['extraKnownMarketplaces'], @marketplaces.keys] unless @marketplaces.empty?
    (@scoped_marketplaces.keys + @dropped_marketplaces.keys).uniq.each do |name|
      %w[enabledPlugins pluginConfigs].each do |key|
        entries << [:prune_suffix, [key], ["@#{name}", @plugins.keys]]
      end
    end
    @dropped_plugins.each_key do |id|
      entries << [:unset, ['enabledPlugins', id]]
      entries << [:unset, ['pluginConfigs', id]]
    end
    entries
  end

  def env(name, value)
    setting [:set, ['env', name.to_s], value.to_s]
  end

  def unset_env(name)
    setting [:unset, ['env', name.to_s]]
  end

  # Generic settings: dotted key path, value is any JSON value (scalar, array or
  # object). Objects are set exactly, replacing whatever was there.
  def set(key, value)
    setting [:set, key_path(key), ::JSON.parse(::JSON.generate(value))]
  end

  def unset(key)
    setting [:unset, key_path(key)]
  end

  # Ensures the rules are in permissions.allow / permissions.ask. Rules from
  # every layer accumulate, and rules already in the file are kept.
  def permissions(&block)
    ::ClaudeCodePermissionsDSL.read(&block).each do |list, rules|
      @permissions[list] = (@permissions.fetch(list, []) + rules).uniq
    end
  end

  # Declares a marketplace (extraKnownMarketplaces.<name>, set exactly) when a
  # source is given, and scopes `plugin` calls in the block to it. With no
  # source it only scopes plugins, except for the well-known marketplaces in
  # KNOWN_MARKETPLACES (e.g. claude-plugins-official), which are still declared.
  # Calling it again with the same name reopens it: a new source replaces the
  # old one, and an omitted auto_update keeps the earlier value.
  def marketplace(name, auto_update: nil, **source, &block)
    name = name.to_s
    @dropped_marketplaces.delete(name)
    declare_marketplace(name, source, auto_update)
    return unless block

    @scoped_marketplaces[name] = true
    previous = @marketplace
    @marketplace = name
    instance_eval(&block)
  ensure
    @marketplace = previous if block
  end

  # Enables a plugin and owns its options exactly: the `option` lines in the
  # block are the whole of pluginConfigs.<id>.options (none = no options).
  # Declaring it again in a later layer with a block replaces the options;
  # without a block they are kept.
  def plugin(name, &block)
    id = plugin_id(name)
    ::Kernel.raise ::ArgumentError, "claude_code: plugin #{id} listed twice" if @layer_plugins.key?(id)

    @layer_plugins[id] = true
    @dropped_plugins.delete(id)
    @plugins[id] = ::ClaudeCodePluginDSL.read(id, &block) if block || !@plugins.key?(id)
  end

  # Removes a plugin an earlier layer declared (and plans its removal from the
  # settings file). Does nothing if it was never declared.
  def drop_plugin(name)
    id = plugin_id(name)
    @plugins.delete(id)
    @dropped_plugins[id] = true
  end

  # Removes a marketplace and every plugin declared from it.
  def drop_marketplace(name)
    name = name.to_s
    @marketplaces.delete(name)
    @scoped_marketplaces.delete(name)
    @plugins.delete_if { |id, _| id.end_with?("@#{name}") }
    @dropped_marketplaces[name] = true
  end

  private

  def setting(op)
    @settings.delete(op[1])
    @settings[op[1]] = op
  end

  def declare_marketplace(name, source, auto_update)
    current = @marketplaces[name]
    if source.empty?
      return current['autoUpdate'] = auto_update if current && !auto_update.nil?
      return if current

      source = KNOWN_MARKETPLACES.fetch(name, {})
      return if source.empty?
    end

    entry = marketplace_entry(name, source, auto_update)
    entry['autoUpdate'] = current['autoUpdate'] if auto_update.nil? && current&.key?('autoUpdate')
    @marketplaces[name] = entry
  end

  def marketplace_entry(name, source, auto_update)
    unknown = source.keys - MARKETPLACE_SOURCES
    ::Kernel.raise ::ArgumentError, "claude_code: marketplace #{name}: unknown option(s) #{unknown.inspect}" unless unknown.empty?
    unless source.length == 1
      ::Kernel.raise ::ArgumentError, "claude_code: marketplace #{name}: give exactly one of #{MARKETPLACE_SOURCES.inspect}"
    end

    type, location = source.first
    source_hash = case type
                  when :directory then { 'source' => 'directory', 'path' => ::File.expand_path(location.to_s) }
                  when :git then { 'source' => 'git', 'url' => location.to_s }
                  when :github then { 'source' => 'github', 'repo' => location.to_s }
                  end
    entry = { 'source' => source_hash }
    entry['autoUpdate'] = auto_update unless auto_update.nil?
    entry
  end

  def plugin_id(name)
    name = name.to_s
    return name if name.include?('@')

    ::Kernel.raise ::ArgumentError, "claude_code: plugin #{name}: use name@marketplace outside a marketplace block" unless @marketplace

    "#{name}@#{@marketplace}"
  end

  def key_path(key)
    parts = key.to_s.split('.', -1)
    ::Kernel.raise ::ArgumentError, "claude_code: invalid key #{key.inspect}" if parts.empty? || parts.any?(&:empty?)

    parts
  end
end

# The `plugin 'x' do ... end` block: collects option lines.
class ClaudeCodePluginDSL < BasicObject
  def self.read(id, &block)
    interface = new(id)
    interface.instance_eval(&block) if block
    interface.__options
  end

  def initialize(id)
    @id = id
    @options = {}
  end

  def option(key, value)
    key = key.to_s
    ::Kernel.raise ::ArgumentError, "claude_code: plugin #{@id}: option #{key} listed twice" if @options.key?(key)

    @options[key] = ::JSON.parse(::JSON.generate(value))
  end

  def __options
    @options
  end
end

# The `permissions do ... end` block: collects allow and ask rules.
class ClaudeCodePermissionsDSL < BasicObject
  def self.read(&block)
    interface = new
    interface.instance_eval(&block) if block
    interface.__rules
  end

  def initialize
    @rules = { 'allow' => [], 'ask' => [] }
  end

  def allow(rule)
    @rules['allow'] << rule.to_s
  end

  def ask(rule)
    @rules['ask'] << rule.to_s
  end

  def __rules
    @rules.reject { |_list, rules| rules.empty? }
  end
end

# Internal engine: applies set/unset operations to a JSON file and reports
# which ones would change it. Keys not touched by an operation are preserved.
class ClaudeCodeSettingsFile
  MISSING = Object.new.freeze

  attr_reader :path

  def initialize(path)
    @path = path
  end

  def read
    return {} unless File.exist?(path)

    data = JSON.parse(File.read(path))
    raise ArgumentError, "#{path}: expected a JSON object at the top level" unless data.is_a?(Hash)

    data
  rescue JSON::ParserError => e
    raise ArgumentError, "#{path}: invalid JSON, refusing to touch it (#{e.message})"
  end

  # Returns [new_data, changes]; changes are [op, key_path, before, after] for
  # operations that actually alter the data.
  def apply(data, ops)
    data = deep_copy(data)
    changes = []
    ops.each do |op, key_path, value|
      before = dig(data, key_path)
      case op
      when :set
        next if before == value

        replaced = non_object_parent(data, key_path)
        changes << [:replace_parent, *replaced] if replaced
        store(data, key_path, value)
        changes << [op, key_path, before, value]
      when :unset
        next if before.equal?(MISSING)

        delete(data, key_path)
        changes << [op, key_path, before, MISSING]
      when :only_keys
        changes.concat(only_keys(data, key_path, before, value))
      when :prune_suffix
        changes.concat(prune_suffix(data, key_path, before, *value))
      when :include_all
        changes.concat(include_all(data, key_path, before, value))
      else
        raise ArgumentError, "unhandled op: #{op.inspect}"
      end
    end
    [data, changes]
  end

  # Writes atomically (temp file + rename) next to the real file, keeping its mode.
  def write(data)
    target = File.exist?(path) ? File.realpath(path) : path
    FileUtils.mkdir_p(File.dirname(target))
    tmp = "#{target}.tmp.#{Process.pid}"
    File.write(tmp, "#{JSON.pretty_generate(data)}\n")
    File.chmod(File.stat(target).mode, tmp) if File.exist?(target)
    File.rename(tmp, target)
  ensure
    FileUtils.rm_f(tmp) if tmp && File.exist?(tmp)
  end

  private

  # Removes every key under key_path that isn't in keep (each shown as an
  # unset). If that leaves the object empty it is removed too, and so is its
  # parent if that becomes empty (no `{}` leftovers like pluginConfigs.x = {}).
  def only_keys(data, key_path, node, keep)
    return [] if node.equal?(MISSING)
    unless node.is_a?(Hash)
      delete(data, key_path)
      return [[:unset, key_path, node, MISSING]]
    end

    changes = []
    (node.keys - keep).each do |key|
      changes << [:unset, key_path + [key], node.delete(key), MISSING]
    end
    return changes unless node.empty?

    changes << [:unset, key_path, {}, MISSING] if changes.empty?
    delete(data, key_path)
    parent = dig(data, key_path[0..-2])
    delete(data, key_path[0..-2]) if key_path.length > 1 && parent.is_a?(Hash) && parent.empty?
    changes
  end

  # Removes keys under key_path ending in suffix that aren't in keep.
  def prune_suffix(data, key_path, node, suffix, keep)
    return [] unless node.is_a?(Hash)

    node.keys.select { |k| k.end_with?(suffix) && !keep.include?(k) }.map do |key|
      [:unset, key_path + [key], node.delete(key), MISSING]
    end
  end

  # Appends the values that aren't in the array at key_path yet. Entries already
  # there are kept, so rules added by hand survive.
  def include_all(data, key_path, node, values)
    unless node.equal?(MISSING) || node.is_a?(Array)
      raise ArgumentError, "#{key_path.join('.')}: expected an array, found #{node.class}"
    end

    current = node.equal?(MISSING) ? [] : node
    missing = values - current
    return [] if missing.empty?

    replaced = non_object_parent(data, key_path)
    store(data, key_path, current + missing)
    changes = [[:set, key_path, node, current + missing]]
    changes.unshift([:replace_parent, *replaced]) if replaced
    changes
  end

  # The first parent on key_path that exists but isn't an object, which setting
  # key_path would overwrite with {}: [parent_path, old_value, {}], or nil.
  def non_object_parent(data, key_path)
    node = data
    key_path[0..-2].each_with_index do |key, index|
      return nil unless node.key?(key)
      return [key_path[0..index], node[key], {}] unless node[key].is_a?(Hash)

      node = node[key]
    end
    nil
  end

  def dig(data, key_path)
    key_path.reduce(data) do |node, key|
      return MISSING unless node.is_a?(Hash) && node.key?(key)

      node[key]
    end
  end

  def store(data, key_path, value)
    parent = key_path[0..-2].reduce(data) do |node, key|
      node[key] = {} unless node[key].is_a?(Hash)
      node[key]
    end
    parent[key_path[-1]] = value
  end

  def delete(data, key_path)
    parent = dig(data, key_path[0..-2])
    parent.delete(key_path[-1]) if parent.is_a?(Hash)
  end

  def deep_copy(data)
    JSON.parse(JSON.generate(data))
  end
end

class ClaudeCodePlanner
  def self.config_dir
    File.expand_path(ENV.fetch('CLAUDE_CONFIG_DIR', '~/.claude'))
  end

  def initialize(blocks)
    @ops = ClaudeCodeDSL.read(blocks)
    check_conflicts!
  end

  # Returns [settings_path, ops, changes]; changes is empty when nothing to do.
  def plan
    settings = ClaudeCodeSettingsFile.new(File.join(self.class.config_dir, 'settings.json'))
    _, changes = settings.apply(settings.read, @ops)
    [settings.path, @ops, changes]
  end

  private

  # Two entries conflict when they target the same key with different intent,
  # or when one key is nested inside another (e.g. 'worktree' and 'worktree.baseRef').
  def check_conflicts!
    # only_keys / prune_suffix sit above the sets they belong to, so they are exempt.
    ops = @ops.uniq.reject { |op, _| %i[only_keys prune_suffix].include?(op) }
    ops.combination(2).each do |a, b|
      shorter, longer = [a[1], b[1]].sort_by(&:length)
      next unless longer[0, shorter.length] == shorter

      raise ArgumentError, "claude_code: conflicting entries for #{shorter.join('.')}: #{a.inspect} vs #{b.inspect}"
    end
  end
end

module ClaudeCodeModule
  include CommonModule

  module Actions
    module ActionProxy
      def format_value(value)
        value.equal?(ClaudeCodeSettingsFile::MISSING) ? '(missing)' : JSON.generate(value)
      end

      def format_for_print_for_write_settings
        path, _ops, changes = @args
        lines = ["settings #{path.sub(Dir.home, '~')}"]
        changes.each do |op, key_path, before, after|
          after_text = op == :unset ? '(unset)' : format_value(after)
          line = "  #{key_path.join('.')}: #{format_value(before)} -> #{after_text}"
          line += '   !! not an object, will be REPLACED' if op == :replace_parent
          lines << line
        end
        lines.join("\n")
      end
    end

    # Re-reads the file and re-applies the ops at write time, so edits Claude
    # Code made between planning and confirmation are kept.
    def write_settings(path, ops, _planned_changes, **kwargs)
      raise ArgumentError, "unhandled kwargs: #{kwargs.inspect}" unless kwargs.empty?

      settings = ClaudeCodeSettingsFile.new(path)
      data, changes = settings.apply(settings.read, ops)
      return puts("settings: #{path} already up to date") if changes.empty?

      puts "settings: writing #{path} (#{changes.length} change(s))"
      settings.write(data)
    end
  end

  # Called once per plan with every claude_code call in it (base + overlays),
  # as [args, kwargs, block] triples, so the blocks merge into one settings plan.
  def evaluate_all(calls)
    blocks = calls.map { |_args, _kwargs, block| block }.compact
    path, ops, changes = ClaudeCodePlanner.new(blocks).plan
    with_plan do |plan|
      plan << action(:write_settings, path, ops, changes) unless changes.empty?
    end
  end
end

ModuleRegistry.register_module :claude_code, ClaudeCodeModule
