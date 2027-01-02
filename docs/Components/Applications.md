# Applications

## Flatpaks

Apps live outside the image. That keeps the image small, lets apps update without a
rebuild or a reboot, and is the sanctioned path on an atomic system — layering a GUI app
with `rpm-ostree` would make every future rebase carry it.

The cost is that a fresh install comes up without them, so `flatpaks.list` at the repo
root writes them down and `just install-flatpaks` reconciles. Two sections:

- **`[install]`** — apps this desktop adds. Only things Bazzite does *not* already ship;
  its own set lives at `/usr/share/ublue-os/bazzite/flatpak/install` and is reinstalled by
  `bazzite-flatpak-manager.service` on first boot, so repeating it here would be noise.
- **`[remove]`** — Bazzite defaults this desktop does without, which would otherwise come
  back on a reinstall. Uninstalling leaves `~/.var/app` alone, so their settings survive.

Those two sections are the only apps the recipe acts on. An app installed by hand and
written down nowhere is *reported*, never removed — unlike a dangling symlink, a flatpak
can be holding the only copy of its own data.

Bazzite ships Flathub **filtered** through `/usr/share/ublue-os/flatpak-blocklist`, which
denies Steam and Lutris because the image already carries them. Those two can never be
installed from this list.

## Chrome updates

Chrome on Linux cannot update itself; it waits for whatever installed it. Here that is
Flatpak, so `dotfiles/systemd/user/chrome-update.timer` runs `flatpak update` for Chrome
once a day, or at the next login if the PC was off. It needs no password. If Chrome is open,
the new version starts the next time you open it.

## USB drives

Drives mount under `/run/media/$USER`, outside both browsers' sandboxes, so
`just flatpak-overrides` grants Chrome and Firefox read-only access there. Without it a
page on a drive is either not found or, from a double-click, handed over as that one file
alone, missing its own styles, scripts and images.

exFAT and NTFS drives work for files. Bazzite's "Unsupported filesystem" pop-up only means
games misbehave on them, so `40-branding.sh` disables it rather than have it fire on every
plug-in.

## Video codecs

Flathub's runtimes leave out H.264 and HEVC. The `org.freedesktop.Platform.codecs-extra`
extension puts them back, and one copy of it serves every runtime built on the same
freedesktop release, GNOME and KDE ones included. Haruna, the default player, and Firefox
both decode through it.

Flatpak uninstalls that copy along with *any* runtime that names it, without checking
whether the others still do. So a prune that retires one old runtime takes the pack from
all the rest, and Haruna answers every H.264 file with "No video track detected".
`ujust clean-system` prunes, and so does `bazzite-flatpak-manager`, which reruns at boot
whenever an update changes it.

So the image fixes this itself. `flatpak-codecs-restore.service` starts at every boot, right
after `bazzite-flatpak-manager` finishes. It reads which pack each installed app's runtime
asks for and puts back any that is missing, unpinned, so it still goes once nothing needs it.
With no internet it tries again every minute, ten times at most.

After `ujust clean-system` the pack stays gone until the next boot. `just install-flatpaks`
does the same check right away. `verify.sh` fails while a pack is missing. A plain
`flatpak update` restores it too, as a side effect of updating everything else.

## Cleaning up

`system_files/usr/bin/clean-system` clears what piles up with use. It asks about each group,
then shows what was picked and asks "Are you sure?" once more. No option skips that last
question. "Clean System" in the launcher runs the same command in a terminal.

It is not `ujust clean-system`, which is Bazzite's own recipe and only prunes podman,
flatpak and the package caches.

| Group | Cleans |
| --- | --- |
| `recent` | Recent files, the history of Haruna, Okular and Gwenview, thumbnails |
| `clipboard` | noctalia's copied items and notifications |
| `terminal` | Typed commands |
| `browsers` | Chrome and Firefox history, tabs and cache |
| `trash` | The trash in the home folder |
| `temp` | Own files in `/tmp` that nothing uses and nothing changed for 2 days |
| `screenshots` | Screenshots older than 30 days, directly in `~/Pictures` |
| `system` | Crash dumps older than 3 days and logs older than 7, with a password |
| `flatpak` | Runtimes that no app needs |
| `downloads`, `tools` | Download caches and old mise versions, only with `--all` |

It leaves alone: other drives, projects, games and their saves, browser logins and
bookmarks, `.blend` files in `/tmp`, and the NVIDIA shader cache, without which games
stutter at first. A group is skipped while its app is open.

After pruning flatpaks it runs `flatpak-codecs-restore`, so Haruna keeps its
[[#Video codecs|video codecs]].

The numbers of days are settings at the top of the script.

## The terminal

**ghostty**, from Terra, in its own dnf transaction so Terra cannot quietly satisfy
anything else in the image. `ghostty-terminfo` matters as much as the binary: without
`xterm-ghostty` in terminfo, every ssh session misbehaves in confusing ways.

`/etc/sway/config` is **edited in place** to set `$term ghostty` rather than overridden
from a drop-in, because sway reads `$term` before it ever reaches the drop-in directory.
Both the build and `verify.sh` grep for the edited line; if it ever stops matching,
`$mod+Return` quietly opens foot again.

**foot stays installed** as the fallback, deliberately — losing the only terminal is a bad
way to find a bug.

`dotfiles/xdg-terminals.list` tells `xdg-terminal-exec(1)` which one to open. The vendor
list still names foot and has no ghostty entry, so without it the spec falls back to
scanning every desktop entry with `Categories=TerminalEmulator` and picking one.

## What left with Plasma

`build_files/30-kde-remove.sh` removes the Plasma session and KDE applications by name —
never a glob, which would take things still wanted — and keeps the Qt libraries other
tools need (`--no-autoremove`).

Removed because noctalia does the same job: `SwayNotificationCenter`, `mako`, `rofi`,
`wlogout`, `cliphist`, `swappy`, `mate-polkit`. Also gone: `hyprlock` and `hypridle`, and
the hypr COPR with them, which took the image from three third-party repos down to two.

`rofi` needs an explicit `--exclude` at install time, because `sway-config-fedora`
recommends `rofi-wayland` and the `rofi` package *provides* that name.

Kept on purpose: `btrfs-assistant`, `bazzite-updater`, `kf6-kwallet`, and the whole
Bazzite gaming stack — Steam, gamescope, MangoHud, the ogc kernel, the patched Xwayland.
`verify.sh` checks all of it, because a broken versionlock would be easy to miss.

Lost with Plasma, and not replaced: Sunshine virtual monitors and KWin screencast,
`kscreen-doctor` custom resolutions, and `bazzite-powersave`'s qdbus path — `tuned-ppd`
still works.

## Compilers

`build_files/35-devel-install.sh` puts `clang`, `lld`, `llvm` and `gcc-c++` in the image.
They used to be layered on with `rpm-ostree install`, but `just switch` drops layered
packages without asking, so they would be gone after the next restart.

## An unrelated tenant

The same script also installs a handful of `-devel` headers (`gtk3`,
`webkit2gtk4.1`, `libsoup3`, `dbus`, `libappindicator-gtk3`, `libX11`) for building a
Tauri app that has nothing to do with this desktop. It is called out here so nobody
mistakes it for a desktop dependency and spends time working out what needs WebKit.

Related: [[Cadence]], [[Operations]], [[Decisions]].
