# frozen_string_literal: true

require 'digest'
require 'fileutils'
require 'open3'

require_relative './_common'

# Renders shell-init.rb into ~/.tsi/{env,rc}.{sh,zsh}.
#
#   plan 'Shell init' do
#     shell_init 'shell-init.rb'                 # output_dir: '~/.tsi' by default
#   end
#
# The config file is plain Ruby evaluated once into a list of tools. Compile-time
# conditions are ordinary Ruby (`if command_exists?('x')`), so a skipped tool is
# never declared. Everything that varies per output file (the target shell, and
# the once:/if_env: wrappers) is applied while rendering. Baked commands run
# while planning, so the plan can show exactly what would change.
module ShellInit
  REPO = File.expand_path('../..', __dir__)
  SHELLS = %i[zsh bash].freeze
  TARGETS = [
    [:env, :bash, 'env.sh'],
    [:env, :zsh, 'env.zsh'],
    [:rc, :bash, 'rc.sh'],
    [:rc, :zsh, 'rc.zsh']
  ].freeze
  RULE = "# #{'=' * 76}"
  SHELL_TOKEN = '{{shell}}'
  META = /\A# @tool body:(\h+) config:(\h+)\z/

  # A parsed section: body lines plus the hashes from its `# @tool` line
  # (nil for files written before the metadata existed).
  Section = Struct.new(:lines, :body_hash, :config_hash)

  # Collapse 3+ blank lines to 2 and trim blank lines at both ends, as lines.
  def self.normalize(text)
    text = text.gsub("\n\n\n\n", "\n\n\n") while text.include?("\n\n\n\n")
    text.split("\n", -1).drop_while(&:empty?).reverse.drop_while(&:empty?).reverse
  end

  def self.digest(lines)
    Digest::SHA256.hexdigest(lines.join("\n"))[0, 12]
  end

  # eval "$(command)" at shell start, or (baked) the command's output embedded.
  EvalCommand = Struct.new(:command, :baked) do
    def bake_in
      EvalCommand.new(command, true)
    end
  end

  Entry = Struct.new(:snippet, :shell, :once, :if_env)
  Tool = Struct.new(:name, :levels)

  # `shell` in the config: interpolates as a token that each output file
  # replaces with zsh / bash. It can't be compared, because the config is read
  # once for both shells.
  class ShellPlaceholder
    def to_s
      SHELL_TOKEN
    end
    alias inspect to_s

    def ==(_other)
      raise ArgumentError, 'shell-init: `shell` is only known when rendering; ' \
                           'use `add ..., shell: :zsh` to target one shell'
    end
  end

  # The object shell-init.rb is evaluated on. A plain Object (not BasicObject)
  # so ENV, File, system and friends work as normal Ruby.
  class DSL
    attr_reader :tools

    def self.read(path)
      dsl = new
      dsl.instance_eval(File.read(path), path)
      dsl.tools
    end

    def initialize
      @tools = []
      @tool = nil
      @level = nil
    end

    # ---- structure -----------------------------------------------------------

    def tool(name)
      name = name.to_s
      fail!("tool #{name.inspect} declared inside tool #{@tool.name.inspect}") if @tool
      fail!("tool #{name.inspect} declared twice") if @tools.any? { |t| t.name == name }

      begin
        @tool = Tool.new(name, { env: [], rc: [] })
        yield
        @tools << @tool
      ensure
        @tool = nil
      end
    end

    # env / rc: a block of `add` calls, or one snippet (same as a one-`add` block).
    def env(snippet = nil, **options, &block)
      level(:env, snippet, options, &block)
    end

    def rc(snippet = nil, **options, &block)
      level(:rc, snippet, options, &block)
    end

    def add(snippet, shell: nil, once: nil, if_env: nil)
      fail!('add must be inside env or rc') unless @level
      unless snippet.is_a?(String) || snippet.is_a?(EvalCommand)
        fail!("add: expected a string or eval_command(...), got #{snippet.inspect}")
      end
      fail!("add: shell must be one of #{SHELLS.inspect}, got #{shell.inspect}") unless shell.nil? || SHELLS.include?(shell)
      unless if_env.nil? || (if_env.is_a?(Hash) && if_env.length == 1)
        fail!("add: if_env must be a single-key hash like { TERM_PROGRAM: 'kiro' }, got #{if_env.inspect}")
      end

      @tool.levels[@level] << Entry.new(snippet, shell, once&.to_s, if_env)
      nil
    end

    # ---- snippets ------------------------------------------------------------

    def eval_command(command)
      EvalCommand.new(command.to_s, false)
    end

    def shell
      @shell ||= ShellPlaceholder.new
    end

    def export(name, value)
      %(export #{name}="#{shell_value(value)}")
    end

    def prepend_path(*dirs)
      fail!('prepend_path needs at least one path') if dirs.empty?
      export('PATH', "#{dirs.join(':')}:$PATH")
    end

    def append_path(*dirs)
      fail!('append_path needs at least one path') if dirs.empty?
      export('PATH', "$PATH:#{dirs.join(':')}")
    end

    # Single-quoted, so $vars and ~ expand when the alias is used, not when
    # the file is sourced. Embedded ' becomes '\''.
    def shell_alias(name, command)
      %(alias #{name}='#{command.to_s.gsub("'", %q('\\\\''))}')
    end

    # ---- compile-time checks -------------------------------------------------

    def command_exists?(name)
      name = name.to_s
      return executable_file?(name) if name.include?('/')

      ENV.fetch('PATH', '').split(File::PATH_SEPARATOR).any? { |dir| executable_file?(File.join(dir, name)) }
    end

    def path_exists?(path)
      File.exist?(File.expand_path(path))
    end

    private

    def level(name, snippet, options)
      fail!("#{name} must be inside a tool") unless @tool
      fail!("#{name} can't be nested inside #{@level}") if @level

      begin
        @level = name
        if block_given?
          fail!("#{name}: pass either a snippet or a block, not both") unless snippet.nil? && options.empty?
          yield
        else
          fail!("#{name}: needs a snippet or a block") if snippet.nil?
          add(snippet, **options)
        end
      ensure
        @level = nil
      end
    end

    # Double-quoted shell value: escape embedded quotes, and turn a leading ~/
    # into $HOME/ (tilde doesn't expand inside double quotes).
    def shell_value(value)
      value.to_s.split(':', -1).map { |part| part.sub(%r{\A~(?=/|\z)}, '$HOME') }.join(':').gsub('"', '\"')
    end

    def executable_file?(path)
      File.file?(path) && File.executable?(path)
    end

    def fail!(message)
      where = @tool ? " (tool #{@tool.name.inspect})" : ''
      raise ArgumentError, "shell-init: #{message}#{where}"
    end
  end

  # Turns the tool list into the text of one output file.
  class Renderer
    def initialize(tools, dotfiles_dir:, source:)
      @tools = tools
      @dotfiles_dir = dotfiles_dir
      @source = source
      @bakes = {}
    end

    def render(level, shell, filename)
      body = []
      @tools.each do |tool|
        entries = tool.levels[level].select { |entry| entry.shell.nil? || entry.shell == shell }
        next if entries.empty?

        lines = ShellInit.normalize(entries.map { |entry| render_entry(entry, shell, tool) }.join("\n"))
        config = ShellInit.normalize(entries.map { |entry| render_entry(entry, shell, tool, with_bakes: false) }.join("\n"))
        meta = "# @tool body:#{ShellInit.digest(lines)} config:#{ShellInit.digest(config)}"
        body.push('', '', RULE, "# #{tool.name}", RULE, meta, *lines)
      end
      body_text = body.join("\n")

      preamble = []
      preamble << %(current_shell="#{shell}") if body_text.include?('current_shell')
      preamble << %(DOTFILES_DIR="#{@dotfiles_dir}") if body_text.include?('DOTFILES_DIR')

      parts = [
        '# AUTO-GENERATED by the shell_init install module -- DO NOT EDIT',
        '# regenerate with: df-compile  (or the "Shell init" plan in install.rb)',
        "# target: level=#{level} shell=#{shell} -> #{filename}",
        "# source: #{@source}",
        '#',
        '# Detection was baked at generation time. Tools that only appear after',
        '# another tool activates (e.g. mise-managed) are included only if they',
        "# were present in the compiling shell's environment."
      ]
      parts.push('', *preamble) unless preamble.empty?
      parts << body_text

      text = parts.join("\n")
      text = text.gsub("\n\n\n\n", "\n\n\n") while text.include?("\n\n\n\n")
      "#{text.gsub(/\A\n+|\n+\z/, '')}\n"
    end

    private

    # with_bakes: false renders a baked entry as just its `# rendered:` line, which
    # gives the config hash: what the section is before any command runs.
    def render_entry(entry, shell, tool, with_bakes: true)
      text = case entry.snippet
             when String
               for_shell(entry.snippet, shell).sub(/\n+\z/, '')
             when EvalCommand
               command = for_shell(entry.snippet.command, shell)
               if !entry.snippet.baked
                 %(eval "$(#{command})")
               elsif with_bakes
                 "# rendered: #{command}\n#{bake(command, tool)}"
               else
                 "# rendered: #{command}"
               end
             end
      text = wrap_once(text, entry.once) if entry.once
      text = wrap_if_env(text, entry.if_env) if entry.if_env
      text
    end

    def for_shell(text, shell)
      text.gsub(SHELL_TOKEN, shell.to_s)
    end

    def bake(command, tool)
      @bakes[command] ||= begin
        stdout, stderr, status = Open3.capture3('bash', '-c', command)
        unless status.success?
          raise ArgumentError, "shell-init: tool #{tool.name.inspect}: bake_in command failed " \
                               "(exit #{status.exitstatus}): #{command}\n#{stderr.strip}"
        end
        stdout.sub(/\n+\z/, '')
      end
    end

    def wrap_once(text, var)
      %(if [ -z "${#{var}:-}" ]; then\n  export #{var}=1\n#{indent(text)}\nfi)
    end

    def wrap_if_env(text, if_env)
      var, value = if_env.first
      %(if [ "$#{var}" = "#{value}" ]; then\n#{indent(text)}\nfi)
    end

    def indent(text)
      text.split("\n", -1).map { |line| line.empty? ? line : "  #{line}" }.join("\n")
    end
  end

  # Splits a rendered file into its preamble lines and { tool name => Section }
  # by the section headers, to describe changes per tool. Only used for the
  # summary; whether a file is written is decided by comparing the full text.
  def self.sections(text)
    lines = text.split("\n", -1)
    preamble = []
    sections = {}
    current = nil
    index = 0
    while index < lines.length
      if lines[index] == RULE && lines[index + 2] == RULE && lines[index + 1]&.start_with?('# ')
        current = lines[index + 1][2..]
        sections[current] = Section.new([], nil, nil)
        index += 3
        if (match = META.match(lines[index].to_s))
          sections[current].body_hash, sections[current].config_hash = match.captures
          index += 1
        end
        next
      end
      (current ? sections[current].lines : preamble) << lines[index]
      index += 1
    end
    sections.each_value { |section| section.lines = normalize(section.lines.join("\n")) }
    [normalize(preamble.join("\n")), sections]
  end

  # Minimal LCS line diff: returns ["+ line", "- line", ...] for changed lines only.
  def self.line_diff(old_lines, new_lines)
    table = Array.new(old_lines.length + 1) { Array.new(new_lines.length + 1, 0) }
    old_lines.each_index.reverse_each do |i|
      new_lines.each_index.reverse_each do |j|
        table[i][j] = old_lines[i] == new_lines[j] ? table[i + 1][j + 1] + 1 : [table[i + 1][j], table[i][j + 1]].max
      end
    end
    out = []
    i = j = 0
    while i < old_lines.length || j < new_lines.length
      if i < old_lines.length && j < new_lines.length && old_lines[i] == new_lines[j]
        i += 1
        j += 1
      elsif i < old_lines.length && (j >= new_lines.length || table[i + 1][j] >= table[i][j + 1])
        out << "- #{old_lines[i]}"
        i += 1
      else
        out << "+ #{new_lines[j]}"
        j += 1
      end
    end
    out
  end

  # Human summary of all changed files, grouped by tool:
  #
  #   ~ (header)   env, rc  (sh, zsh)
  #       - old header line
  #       + new header line
  #   ~ node       env  (sh, zsh)
  #       - old line
  #       + new line
  #   ~ direnv     rc  (sh, zsh)  [baked output changed]
  #   + wsl_home   rc  (sh, zsh)
  #
  # A tool that changed differently in different files gets one sub-heading
  # per distinct change. `changes` is [[filename, dest, current, content], ...].
  SPECIAL_FIRST = ['(header)', '(metadata)'].freeze
  SPECIAL_LAST = ['(order changed)'].freeze

  def self.describe_changes(changes)
    lines = []
    new_files = []
    by_tool = Hash.new { |hash, key| hash[key] = [] } # name => [[mark, diff, tag, filename]]
    order = []
    note = lambda do |name, mark, diff, filename, tag = nil|
      order << name unless order.include?(name)
      by_tool[name] << [mark, diff, tag, filename]
    end

    changes.each do |filename, _dest, current, content|
      new_preamble, new_sections = sections(content)
      if current.nil?
        new_files << [filename, new_sections.length]
        next
      end

      old_preamble, old_sections = sections(current)
      if old_sections.empty? && !current.start_with?('# AUTO-GENERATED')
        lines << "! #{filename}: changed (no tool sections found in the current file)"
        next
      end

      note.call('(header)', '~', line_diff(old_preamble, new_preamble), filename) if new_preamble != old_preamble
      metadata_only = false
      new_sections.each do |name, section|
        old = old_sections[name]
        if old.nil?
          note.call(name, '+', [], filename)
        elsif old.lines != section.lines
          note.call(name, '~', line_diff(old.lines, section.lines), filename, change_tag(old, section))
        elsif old.body_hash != section.body_hash || old.config_hash != section.config_hash
          metadata_only = true
        end
      end
      note.call('(metadata)', '~', [], filename) if metadata_only
      (old_sections.keys - new_sections.keys).each { |name| note.call(name, '-', [], filename) }
      common = new_sections.keys & old_sections.keys
      note.call('(order changed)', '~', [], filename) if common != (old_sections.keys & new_sections.keys)
    end

    unless new_files.empty?
      tools = new_files.map(&:last).max
      lines << "+ new files    #{places(new_files.map(&:first))}  (#{tools} tools)"
    end

    order = (SPECIAL_FIRST & order) + (order - SPECIAL_FIRST - SPECIAL_LAST) + (SPECIAL_LAST & order)
    width = order.map(&:length).max.to_i
    order.each do |name|
      groups = by_tool[name].group_by { |mark, diff, tag, _| [mark, diff, tag] }
      marks = groups.keys.map(&:first).uniq
      mark = marks.length == 1 ? marks.first : '~'
      if groups.length == 1
        (_, diff, tag), entries = groups.first
        lines << "#{mark} #{name.ljust(width)}   #{places(entries.map(&:last))}#{"  [#{tag}]" if tag}"
        diff.each { |line| lines << "    #{line}" }
      else
        lines << "#{mark} #{name}"
        groups.each do |(group_mark, diff, tag), entries|
          lines << "    #{group_mark} #{places(entries.map(&:last))}#{"  [#{tag}]" if tag}"
          diff.each { |line| lines << "      #{line}" }
        end
      end
    end
    lines
  end

  # Why a section's body changed, when the metadata can tell: the current file
  # was edited by hand (its body no longer matches its own hash), or only the
  # baked output changed (same config hash as before).
  def self.change_tag(old, new)
    return nil unless old.body_hash

    return 'edited by hand, will be overwritten' if digest(old.lines) != old.body_hash
    return 'baked output changed' if old.config_hash == new.config_hash

    nil
  end

  # ["env.sh", "env.zsh", "rc.zsh"] -> "env (sh, zsh), rc (zsh)"; when every
  # level has the same shells: "env, rc  (sh, zsh)".
  def self.places(filenames)
    by_level = {}
    filenames.each do |filename|
      level, ext = filename.split('.', 2)
      (by_level[level] ||= []) << ext
    end
    by_level.each_value(&:sort!)
    shell_sets = by_level.values.uniq
    return "#{by_level.keys.join(', ')}  (#{shell_sets.first.join(', ')})" if shell_sets.length == 1

    by_level.map { |level, shells| "#{level} (#{shells.join(', ')})" }.join(', ')
  end
end

module ShellInitModule
  include CommonModule

  module Actions
    module ActionProxy
      def format_for_print_for_write_files
        output_dir, source, changes = @args
        lines = ["#{output_dir.sub(Dir.home, '~')}  (from #{File.basename(source)})"]
        ShellInit.describe_changes(changes).each { |line| lines << "  #{line}" }
        lines.join("\n")
      end
    end

    # Writes the files rendered while planning, each atomically (temp + rename).
    def write_files(output_dir, _source, changes, **kwargs)
      raise ArgumentError, "unhandled kwargs: #{kwargs.inspect}" unless kwargs.empty?

      FileUtils.mkdir_p(output_dir)
      changes.each do |filename, dest, _current, content|
        puts "shell_init: writing #{dest}"
        tmp = "#{dest}.tmp.#{Process.pid}"
        File.write(tmp, content)
        File.rename(tmp, dest)
      ensure
        FileUtils.rm_f(tmp) if tmp && File.exist?(tmp)
      end
    end
  end

  def evaluate(config, output_dir: '~/.tsi')
    source = File.expand_path(config)
    output_dir = File.expand_path(output_dir)
    renderer = ShellInit::Renderer.new(ShellInit::DSL.read(source), dotfiles_dir: ShellInit::REPO, source: source)

    changes = ShellInit::TARGETS.filter_map do |level, shell, filename|
      content = renderer.render(level, shell, filename)
      dest = File.join(output_dir, filename)
      current = File.exist?(dest) ? File.read(dest) : nil
      [filename, dest, current, content] unless current == content
    end

    with_plan do |plan|
      plan << action(:write_files, output_dir, source, changes) unless changes.empty?
    end
  end
end

ModuleRegistry.register_module :shell_init, ShellInitModule
