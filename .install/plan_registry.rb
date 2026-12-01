# frozen_string_literal: true

require_relative './plan_maker'

# Collects plans instead of running them, so later files (overlays) can reopen
# a plan by label, add plans, or drop them before anything runs.
#
#   collect_plans                       # install.rb: start collecting
#   plan 'Claude Code' do ... end       # registers
#   run_plans                           # loads ~/.dotfiles-overlay/*.rb, then runs in order
#
# Reopening (same label) appends the block to the plan, which keeps its original
# position and runs as one plan. Unlabeled plans can't be reopened. Modules are
# additive by default; removing things takes support in the module (see claude_code).
class PlanRegistry
  Entry = Struct.new(:label, :blocks)

  class << self
    attr_reader :current

    def collect!
      @current = new
    end

    def finish!
      @current = nil
    end
  end

  def initialize
    @entries = []
  end

  def register(label = nil, before: nil, after: nil, &block)
    raise ArgumentError, 'plan: a block is required' unless block

    existing = label && @entries.find { |entry| entry.label == label }
    if existing
      raise ArgumentError, "plan [#{label}]: before:/after: only apply when the plan is first defined" if before || after

      existing.blocks << block
      return
    end

    raise ArgumentError, "plan [#{label}]: before: and after: are mutually exclusive" if before && after

    @entries.insert(insert_index(label, before, after), Entry.new(label, [block]))
  end

  def drop(label)
    index = index_of(label, 'drop_plan')
    @entries.delete_at(index)
  end

  def run
    @entries.each do |entry|
      blocks = entry.blocks
      PlanMaker.plan(entry.label) { blocks.each { |block| instance_exec(&block) } }
    end
  end

  private

  def insert_index(label, before, after)
    return index_of(before, "plan [#{label}] before:") if before
    return index_of(after, "plan [#{label}] after:") + 1 if after

    @entries.length
  end

  def index_of(label, context)
    @entries.index { |entry| entry.label == label } || raise(ArgumentError, "#{context}: no plan labelled [#{label}]")
  end
end
