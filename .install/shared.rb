# frozen_string_literal: true

require_relative './plan_maker'
require_relative './plan_registry'

Dir["#{__dir__}/modules/*.rb"].each do |fn|
  require_relative fn
end

# Runs the plan immediately, or registers it when collect_plans is active.
def plan(label = nil, **options, &block)
  if PlanRegistry.current
    PlanRegistry.current.register(label, **options, &block)
  else
    raise ArgumentError, "plan: #{options.keys.join(', ')} need collect_plans" unless options.empty?

    PlanMaker.plan(label, &block)
  end
end

# Start collecting plans (see PlanRegistry); finish with run_plans.
def collect_plans
  PlanRegistry.collect!
end

def drop_plan(label)
  (PlanRegistry.current || raise('drop_plan: needs collect_plans')).drop(label)
end

# Loads the overlay files (sorted), then runs every collected plan in order.
def run_plans(overlay_dir: '~/.dotfiles-overlay')
  registry = PlanRegistry.current || raise('run_plans: needs collect_plans')
  Dir[File.join(File.expand_path(overlay_dir), '*.rb')].sort.each do |fn|
    puts "overlay: #{fn.sub(Dir.home, '~')}"
    load fn
  end
  PlanRegistry.finish!
  registry.run
end

def if_exe(exe)
  exe_found = `which #{exe} 2>/dev/null`.strip != ''
  return unless exe_found

  yield
end
