#!/usr/bin/bash
# Installs the clean-system command and its entry in the app launcher.
set -euxo pipefail

install -Dpm0755 "${CTX}/system_files/usr/bin/clean-system" /usr/bin/clean-system
install -Dpm0644 "${CTX}/system_files/usr/share/applications/clean-system.desktop" \
    /usr/share/applications/clean-system.desktop

# Without lsof the command cannot tell which temporary files are still in use.
test -x /usr/bin/lsof
test -x /usr/bin/python3
# The launcher entry opens its terminal with this.
test -x /usr/bin/xdg-terminal-exec
/usr/bin/clean-system --help >/dev/null
