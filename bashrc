#!/bin/bash
# Interactive shell: environment, then runtime config (generated from shell-init.rb by df-compile / install.rb)
[ -r ~/.tsi/env.sh ] && . ~/.tsi/env.sh
[ -r ~/.tsi/rc.sh ]  && . ~/.tsi/rc.sh
