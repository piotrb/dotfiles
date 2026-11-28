# frozen_string_literal: true

require_relative './_common'

# Manages Claude Code settings from install.rb:
#
#   claude_code do
#     # DSL commands go here
#   end
#
# Skeleton only: the DSL has no commands yet, so the plan is always empty.
class ClaudeCodeDSL < BasicObject
  attr_reader :entries

  def self.read(&block)
    interface = new
    interface.instance_eval(&block) if block
    interface.entries
  end

  def initialize
    @entries = []
  end
end

class ClaudeCodePlanner
  def initialize(&block)
    @entries = ClaudeCodeDSL.read(&block)
  end

  def plan
    @entries.map do |type, *args|
      raise ArgumentError, "unhandled entry: #{[type, *args].inspect}"
    end
  end
end

module ClaudeCodeModule
  include CommonModule

  module Actions
    def apply_plan(claude_plan, **kwargs)
      raise ArgumentError, "unhandled kwargs: #{kwargs.inspect}" unless kwargs.empty?

      claude_plan.each do |component, *args|
        raise ArgumentError, "unhandled component: #{[component, *args].inspect}"
      end
    end
  end

  def evaluate(&block)
    claude_plan = ClaudeCodePlanner.new(&block).plan
    with_plan do |plan|
      plan << action(:apply_plan, claude_plan) unless claude_plan.empty?
    end
  end
end

ModuleRegistry.register_module :claude_code, ClaudeCodeModule
