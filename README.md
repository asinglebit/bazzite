# Bazzite noctalia swayfx image

<img width="1536" height="864" alt="image (1)" src="https://github.com/user-attachments/assets/ddd9ff47-8579-4152-9553-3b005620f3a0" />

A [Bazzite](https://bazzite.gg)-derived bootc image running [SwayFX][swayfx] — [Sway][sway] with
blur, rounded corners and shadows — instead of KDE Plasma, with Bazzite's gaming and hardware stack
intact: ogc kernel, patched mesa/Xwayland/bluez/wireplumber, Steam, gamescope, MangoHud, sched_ext,
`ujust`.


Everything that is not the compositor is [noctalia][noctalia]: bar, launcher, notifications and
control centre, session menu, lock screen, OSD, clipboard, screenshots and the polkit agent, from
one TOML directory and one palette. `noctalia-greeter` is the login screen. The look is flat
greyscale — the desktop's half lives in `dotfiles/`, the login screen's in the image.

Built for `ghcr.io/ublue-os/bazzite-nvidia-open:stable` on an RTX 4070 Ti (nvidia-open 610.x),
Fedora 44. Sway is the only session offered.

## What is in here

| Path | What it is |
| --- | --- |
| `Containerfile` | `FROM ghcr.io/ublue-os/bazzite-nvidia-open:stable`, then one `RUN` of `build_files/build.sh` |
| `Justfile` | Every command below. `build-image` is the single build path, so CI and a local build produce the same image |
| `build_files/` | The build, in order: `10` desktop packages + NVIDIA env + fonts + icons, `15` swap sway for swayfx, `17` the greeter, `18` the shell, `20` greetd as DM, `30` remove Plasma, `35` compilers, and `-devel` headers for an unrelated project, `36` voxtype dictation, `37` the boot job for flatpak video codecs, `38` the clean-up command, `40` branding, `45` patch upstream's broken `bazzite-user-setup`, `50` cosign trust |
| `system_files/` | Copied verbatim into the image: greetd config, the greeter's wrapper and `greeter.toml`, the systemd units for the shell and voxtype, the boot job that puts back flatpak video codecs, `clean-system` and its launcher entry, tmpfiles rules, the gschema override, and the comment-only `/etc/sway/config.d/` files that retire Fedora's drop-ins |
| `dotfiles/` | Per-user **desktop** config — outputs, input, appearance, effects, wallpaper, GTK theming, `noctalia/`, `voxtype/`. Symlinked into `~/.config`; never enters the image |
| `flatpaks.list` | The apps this desktop adds on top of Bazzite's own set, and the defaults it takes back off. `just install-flatpaks` reconciles both; nothing here enters the image |
| `docs/` | An Obsidian vault: architecture, components, the reasoning behind each choice, and what updates when. Start at `docs/README.md` |
| `verify.sh` | Post-boot checks: the assertions needing a running session, a GPU and a seat, which the build cannot make |
| `.github/workflows/build.yml` | Nightly rebuild → rechunk → in-image checks → push → cosign sign → verify |
| `cosign.pub` | Public half of the CI signing key. `cosign.key` lives only in the `SIGNING_SECRET` Actions secret |
| `.workspace` | The tmux window this repo opens in: a guitar in each of the six repos this desktop is built out of, over one atrium. Read by tmuxbar's `workspace up`; nothing in the build touches it |

Shell, toolchains, tmux and Ghostty's own config are a separate, portable repo:
[asinglebit/dotfiles](https://github.com/asinglebit/dotfiles). The two are independent — exactly
one owns any given path under `~/.config` — so nothing here needs it.

## Install the published image

CI publishes `ghcr.io/asinglebit/bazzite-sway:sway` plus a dated tag (`sway-20260906`), both the
same manifest and one signature. There is deliberately **no `:latest`**: deployments track the
`:sway` ref, and a bare `bootc switch ghcr.io/asinglebit/bazzite-sway` resolving elsewhere would
silently change what the machine follows.

```bash
just switch-remote sway     # verifies the cosign signature
sudo systemctl reboot
```

The GHCR package has to be public first, or the pull gets a 401 — new packages are private even on
a public repo. That first pull is trust-on-first-use, because the trust ships *inside* the image
being installed; everything after it is verified, since bootc stores the whole
`ostree-image-signed:` ref and reuses it verbatim. If the switch is refused,
`just bootstrap-remote sway` does the same pull unverified — move to `switch-remote` afterwards.
Don't reach for `bootc switch --enforce-container-sigpolicy`: it demands the *default* policy
require signatures, which Bazzite's does not.

### Updating

The OS never updates on its own — no timer, no update agent. (Chrome does, once a day; see
[Per-user setup](#per-user-setup).) Because the nightly tracks upstream, this
is also how kernel, mesa and NVIDIA driver updates arrive.

```bash
just update-check   # metadata only, no layers
just update         # stage; applies at the next reboot
just update-now     # stage and reboot straight into it
```

### Updating without this repo

The update recipes are one-line wrappers, and bootc stores the image ref *inside the deployment*,
so a machine that already follows the published tag needs no checkout to keep current:

| | |
| --- | --- |
| `just update-check` | `sudo bootc upgrade --check` |
| `just update` | `sudo bootc upgrade` |
| `just update-now` | `sudo bootc upgrade --apply` |
| `just rollback` | `sudo bootc rollback --apply` |
| `just status` | `bootc status` |
| `just switch-remote sway` | `sudo bootc switch ostree-image-signed:docker://ghcr.io/asinglebit/bazzite-sway:sway` |
| `just bootstrap-remote sway` | `sudo bootc switch ghcr.io/asinglebit/bazzite-sway:sway` |

The catch is that `bootc upgrade` re-resolves whichever ref the deployment already carries, so it
is not enough on a machine that got here through `just switch`. That one follows
`ostree-unverified-image:containers-storage:localhost/bazzite-sway:sway` — its own podman
storage — and will never see a CI build however many times the workflow runs. `bootc status` says
which; if the ref reads `containers-storage`, the move onto GHCR is a one-time `bootc switch`,
after which plain `bootc upgrade` is enough forever.

Take that first switch **unverified**, and deliberately so. A locally built machine has no
`asinglebit` rule in `policy.json` and no `/etc/pki/containers/asinglebit.pub`, because a local
build passes no registry and `50-signing.sh` skips the trust setup — so the `ostree-image-signed:`
ref matches nothing and falls through to the `""` catch-all, which is `insecureAcceptAnything`. It
would pull unverified while *looking* verified, the same trap the next section is about. Use
`bootstrap-remote`, reboot, confirm the pubkey landed, then move to `switch-remote`.

Both prerequisites above still apply — a published image to upgrade to ([Running the CI
yourself](#running-the-ci-yourself)) and a readable package. To keep that package private rather
than public, put a pull secret at `/etc/ostree/auth.json`: bootc reads that, not a user's `podman
login`.

### Confirming verification is actually on

The first two checks can both pass while verification silently falls through to the catch-all. The
third is the one that proves it.

```bash
podman image trust show | grep asinglebit    # 1. rule loaded
just update-check                            # 2. policy evaluated on a real pull

# 3. negative control: same policy, wrong key. Must be REFUSED in about a second.
jq '.transports.docker["ghcr.io/asinglebit"][0].keyPaths =
    ["/etc/pki/containers/ublue-os.pub"]' \
   /etc/containers/policy.json > /var/tmp/wrongkey.json
skopeo --policy /var/tmp/wrongkey.json copy \
   docker://ghcr.io/asinglebit/bazzite-sway:sway dir:/var/tmp/sigproof
#    expect: Source image rejected: cryptographic signature verification failed
rm -rf /var/tmp/wrongkey.json /var/tmp/sigproof
```

If step 3 copies instead of failing, updates are going through unverified. `skopeo inspect` is no
use here — it does not apply the policy at all. To check a published image by hand:
`cosign verify --key cosign.pub ghcr.io/asinglebit/bazzite-sway:sway`.

## Build and apply locally

```bash
just insurance          # pin the running deployment, disable uupd — do this once
just build              # ~40 min cold; the base image alone is ~13 GB extracted
just switch             # point the system at localhost/bazzite-sway:sway
sudo systemctl reboot
```

A local build passes no registry, so `40-branding.sh` keeps the `containers-storage` ref and
`50-signing.sh` skips the trust setup entirely — the image stays unsigned and says so.

| | |
| --- | --- |
| `just stage` | Download and stage without committing to a reboot |
| `just build-image tag registry pull` | The parameterised form. `just build` is `build-image sway`; CI passes a registry and `newer` |
| `just rechunk` | Only if `switch` fails with `Missing ostree.final-diffid` ([bazzite#1892][diffid]) |
| `just clean` | Drop local build layers. Does not touch the OS or its deployments |
| `just status` | `bootc`, `rpm-ostree` and `ostree` status together |

Two things about the build that are easy to get wrong: it must run as **root** (the recipe uses
`sudo podman`, because bootc reads root's containers-storage), and never `--squash` — it rewrites
layer diffids, which is the `Missing ostree.final-diffid` bug above.

Rebuilding the *same* tag then needs `bootc upgrade`, not `switch`: `switch` compares the image
reference rather than its content and would leave the previous build staged. `just switch` detects
that and falls through automatically.

## Per-user setup

The image carries the desktop and no per-user config.

```bash
just link-dotfiles && swaymsg reload   # this repo's desktop config
just install-flatpaks                  # the apps on top of Bazzite's own set
just flatpak-overrides                 # let both browsers read USB drives
systemctl --user enable --now chrome-update.timer   # update Chrome once a day
just greeter-avatar                    # bind the login-screen avatar to this account
voxtype setup --download               # the Whisper model behind $mod+x dictation
systemctl --user restart voxtype       # start dictation now rather than at the next login
just check-shell-config                # optional: validate the config as committed
```

`link-dotfiles` is idempotent, backs up anything in the way, and prunes symlinks this repo no
longer ships. The desktop works without it — the image retires Fedora's sway drop-ins in `/etc`, so
a first login gets a working bar and launcher on stock defaults. What it adds is the palette, the
monitor layout, the per-screen workspaces and the plugins.

`install-flatpaks` is the apps half of the same idea, and `flatpaks.list` has two sections.
`[install]` is what this desktop adds, system-wide from Flathub, and holds only apps Bazzite does
not already ship — its own set, in `/usr/share/ublue-os/bazzite/flatpak/install`, is reinstalled on
first boot and is ignored here. `[remove]` is the other direction: Bazzite defaults this desktop
does without, which would otherwise come back on a reinstall. Uninstalling leaves `~/.var/app`
alone, so their settings survive.

Those two sections are the only apps it will ever act on. An app installed by hand and written
down nowhere is reported rather than removed, so you can add it to a section or deal with it
yourself.

It also puts back the codec pack that gives flatpaks H.264 and HEVC. One copy serves every runtime
on the same freedesktop base, and flatpak uninstalls it along with any one of them, so a prune such
as `ujust clean-system` can leave Haruna saying "No video track detected". The image also does this
by itself at every boot, with `flatpak-codecs-restore.service`. `verify.sh` fails while a pack is
missing.

`flatpak-overrides` lets both browsers read USB drives, which mount under `/run/media`, outside
their sandbox. Without it a typed path or a dragged-in file is not found, and a double-click hands
over that one file alone, so the page loses its own styles and images. The access is read-only.

`chrome-update.timer` updates Chrome from Flathub once a day. Chrome on Linux cannot update itself,
so something else has to. If Chrome is open, the new version starts the next time you open it.

`greeter-avatar` cannot be part of the image: the greeter reads the user's `IconFile` from
AccountsService, which is per-user state under `/var`. Without it the login screen draws its stock
line-art person. Re-run after a reinstall; `verify.sh` reports whether it has been.

`voxtype setup --download` fetches the 1.6 GB model into `~/.local/share/voxtype` and skips it when
it is already there. Press `$mod+x`, speak, press it again, and the text is typed into the focused
window. The service waits for the config `link-dotfiles` provides, which is why the first time
needs the restart; after that it starts with the session. See `docs/Components/Dictation.md`.

## Cleaning up

```bash
clean-system             # asks about each group, then asks once more before deleting
clean-system --list      # only shows what is there
clean-system --help      # all options and groups
```

It is part of the image, and "Clean System" in the launcher starts it in a terminal. It cleans
recent lists, the clipboard, typed commands, browser history and cache, the trash, old temporary
files, screenshots older than 30 days, old crash dumps and logs, and unused flatpak parts. What it
leaves alone is in `docs/Components/Applications.md`.

## Checking and recovering

```bash
./verify.sh              # post-boot checks against the running session
just greeter-preview     # the real login screen, nested, against a fake greetd
just rollback            # previous deployment
just restore             # all the way back to stock upstream Bazzite
```

Or hold **Shift** at boot and pick the older entry — `40-branding.sh` labels them `Bazzite Sway`
so they are distinguishable under pressure.

**If the login screen is black:** `Ctrl+Alt+F2`, point `command =` in `/etc/greetd/config.toml` at
the `tuigreet` line written in its comments, `systemctl restart greetd`. greetd is
`Restart=always` with `StartLimitBurst=5` and `Conflicts=getty@tty1.service`, so five failures in
thirty seconds leaves VT 1 dead — logind's other five VTs still work.

**If the bar is gone but nothing else is,** it is probably switched off rather than broken:
`$mod+period` disables every bar through noctalia's own `enabled` setting and turns them back on,
and `~/.config/sway/noctalia-bar-toggle.sh print` says which state they are in.

**If the shell is dead,** the session is a compositor and a wallpaper and the only symptom is
silence: no bar, no notifications, no lock, and `pkexec` hangs rather than failing. `$mod+Return`
still opens a terminal — that binding is in `/etc/sway/config` and does not go through the shell.
`sudo rm /etc/sway/config.d/90-bar.conf` and log out gives stock waybar back; `90-swayidle.conf`
restores swayidle and swaylock. bootc 3-way merges `/etc`, so those deletions persist.

## Running the CI yourself

The workflow needs one secret and one permission:

```bash
COSIGN_PASSWORD="" cosign generate-key-pair    # produces cosign.key + cosign.pub
```

Commit `cosign.pub`; put the contents of `cosign.key` in the repo secret `SIGNING_SECRET`
(Settings → Secrets and variables → Actions). `cosign.key` is gitignored and must stay that way.
The job checks the secret exists before spending forty minutes on a build, because a run that
built, pushed and *then* failed to sign would leave an unsigned image on GHCR that the policy baked
into it refuses on every later `bootc upgrade`.

It triggers on a nightly cron (12:00 UTC), on pushes to `main` that touch something able to change
the image (`**.md`, `dotfiles/**` and `verify.sh` are ignored), on pull requests, and manually via
`workflow_dispatch`. Pull requests build and run the in-image checks but do not push or sign.

## Known limitations

- **The settings GUI outranks this repo.** noctalia merges its defaults, then
  `~/.config/noctalia/*.toml`, then `~/.local/state/noctalia/settings.toml` — and the last is
  written by clicking in the settings window and wins. `verify.sh` reports that file if it exists;
  deleting it hands control back — and also re-enables the bar, because `$mod+period` writes
  `bar.<name>.enabled` into the same file.
- **A rollback restores the image, not `dotfiles/`.** The two roll back separately and neither
  knows about the other.
- **`$mod+1`..`0` is per-screen.** Every screen owns ten workspaces by its left-to-right position —
  1–10 on the left, 11–20 in the middle, 21–30 on the right — so a number key never moves focus to
  another monitor. Unplugging a screen strands its ten on the others and shifts the screens to its
  right down by ten until it is back; `verify.sh` warns about it.
- **Dictation picks one language per recording.** Whisper decides between English and Russian for
  the whole clip, so English terms inside a Russian sentence can come out in Cyrillic. The model
  comes from Hugging Face when `voxtype setup --download` runs, outside the image and unpinned.
- **No HDR** (SwayFX is built on sway 1.12, which has it, but its `fx_renderer` cannot do the
  colour transforms HDR needs) and **no Vulkan renderer** (`fx_renderer` is GLES2-only). VRR
  does work.
- **No screen recording** — noctalia's capture is stills. **Screen sharing is whole-output only**;
  `xdg-desktop-portal-wlr` has no window picker, which is why the bar has a `privacy` widget.
- **The login screen does not match the desktop exactly.** noctalia-greeter treats
  `[appearance.palette]` as seed colours and tone-adjusts them, and its caret ignores the palette
  outright. Everything stays neutral grey; it just is not the same grey.
- **Five of six noctalia plugins are fetched from GitHub** at first use and cached outside the
  image, untracked and unpinned. Only `asinglebit/bazzite-sway` is in this repo. `auto_update` is
  `"none"`, so nothing re-fetches on its own.
- Don't use `ujust toggle-nvk` or the `40-nvidia.just` toggles — they do naive string substitution
  on the image URI and break on a custom ref. `ujust verify-image` is safe; it no-ops here.
- Lost with Plasma: Sunshine virtual monitors / KWin screencast, `kscreen-doctor` custom
  resolutions, `bazzite-powersave`'s qdbus path (`tuned-ppd` still works).

## Prior art

- [wayblueorg/wayblue](https://github.com/wayblueorg/wayblue) — sway/hyprland/river on Fedora
  Atomic; source of the NVIDIA environment settings.
- [gabeklavans/bazzite-niri](https://github.com/gabeklavans/bazzite-niri) — Bazzite-derived,
  Plasma removed, wlroots-family compositor.
- [ublue-os/image-template](https://github.com/ublue-os/image-template) — the Containerfile and
  Justfile shape.

[sway]: https://swaywm.org
[swayfx]: https://github.com/WillPower3309/swayfx
[noctalia]: https://docs.noctalia.dev/noctalia/
[diffid]: https://github.com/ublue-os/bazzite/issues/1892
