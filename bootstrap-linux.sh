#!/usr/bin/env bash
# Bootstrap a fresh Linux account. Needs only curl and sudo up front.
#
#   1. mise, then just Ruby (precompiled, so no build tools needed yet)
#   2. install.rb, first pass: system packages (build tools, direnv), links,
#      settings, stubs, and a first ~/.tsi
#   3. every tool in mise/config.toml (tig can build now that the build tools exist)
#   4. install.rb, second pass: ~/.tsi picks up the tools from step 3

set -euo pipefail

cd "$(dirname "$0")"

if [ ! -e ~/.local/bin/mise ]; then
  curl https://mise.run | sh
fi

# Use the repo's mise config directly (~/.tsi, which normally sets this, doesn't exist yet).
export MISE_GLOBAL_CONFIG_FILE="$PWD/mise/config.toml"
# mise itself lives in ~/.local/bin; put it on PATH so install.rb's shell-init
# detection (command_exists?('mise')) sees it, not just the shims.
export PATH="$HOME/.local/bin:$PATH"
eval "$(~/.local/bin/mise activate bash --shims)"

# gh first: authenticated GitHub requests avoid rate limits while mise downloads tools.
mise install gh
if ! gh auth status; then
  gh auth login
fi

# 1. Just Ruby, enough to run install.rb
mise install ruby

# 2. First pass
ruby install.rb

# 3. Everything else (--yes answers mise's prompts, e.g. trusting the community tig plugin)
mise install --yes

# 4. Second pass
ruby install.rb
