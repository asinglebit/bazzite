#!/usr/bin/bash
# Installs the boot job that puts back flatpak video codecs after Bazzite's cleanup removes them.
set -euxo pipefail

UNITS=/usr/lib/systemd/system

# The job starts from this unit, so upstream renaming it would quietly stop the job.
test -e "${UNITS}/bazzite-flatpak-manager.service"

install -Dpm0755 "${CTX}/system_files/usr/libexec/flatpak-codecs-restore" \
    /usr/libexec/flatpak-codecs-restore
for f in flatpak-codecs-restore.service bazzite-flatpak-manager.service.d/10-restore-codecs.conf; do
    install -Dpm0644 "${CTX}/system_files${UNITS}/${f}" "${UNITS}/${f}"
done
