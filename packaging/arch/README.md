# Local Arch packages for Caelestia on niri

This builds three pacman packages from the current shell and dotfiles checkouts:

- `caelestia-shell-niri`: the shell, assets, version helper and all native QML plugins.
- `caelestia-configs-niri`: niri configuration, session entry, application templates,
  portal configuration and the Firefox native messaging host.
- `caelestia-niri`: a metapackage depending on both and the default applications
  listed in the dotfiles manifest.

Build from the shell checkout as the normal user:

```sh
python3 packaging/arch/build.py --reuse-build
```

The dotfiles checkout defaults to the sibling `caelestia-configs`; override it
with `--configs /path/to/checkout`. Sources include tracked and untracked
non-ignored files, so a local commit or publication is not required. They are
archived with SHA-256 checksums and revision metadata before makepkg runs.

The helper runs in a user systemd scope with MemoryMax=1200M and
MemorySwapMax=256M. It uses one build job, no LTO/debug package, single-threaded
compression, and disk-backed `build-niri/packages` output/TMPDIR. Tmpfs is
rejected. The `--reuse-build` mode reconfigures and refreshes this checkout's
existing build; omit it for a fresh build from the snapshot. Missing build
dependencies are reported by makepkg, not installed automatically. AUR runtime
dependencies must be available before pacman can install the packages.

Inspect the files, then install all three packages in one transaction:

```sh
sudo pacman -U build-niri/packages/latest/*.pkg.tar.zst
```

The local package names conflict with the upstream shell package, and the
configs package replaces the standalone Firefox theme host. Pacman owns all
system files and can uninstall them normally. The metapackage never restarts
a running shell or writes into a home directory from a pacman hook.

As your desktop user, apply application templates:

```sh
caelestia-niri-apply --init-theme
```

Existing files are kept by default. To apply the packaged versions over them:

```sh
caelestia-niri-apply --overwrite --init-theme
```

Replaced files are backed up under `$XDG_STATE_HOME/caelestia/config-backups`.
Unrelated files are not removed. No old compositor configuration is installed.
Firefox profiles must exist before their userChrome/user.js templates can be
applied. The apply helper does not run application/package install hooks.

Choose **Caelestia (niri)** in the display manager, or run
`caelestia-niri-session` from a TTY. It validates and uses
`$XDG_CONFIG_HOME/niri/config.kdl` (normally `~/.config/niri/config.kdl`) when
present, including all personal keyboard, output and other settings. It neither
rewrites that file nor substitutes another profile when validation fails.
Only when no personal config exists does it generate a fallback in the user
state directory from the packaged KDL and personal `caelestia/niri-user.kdl`.

The launcher prepares theme hooks/environment and delegates session supervision
to the stock `niri-session`. Caelestia itself starts from niri's config, after
its display and socket exist. An existing personal config needs one autostart
entry (do not duplicate an existing Caelestia startup):

```kdl
spawn-sh-at-startup "exec sh \"${CAELESTIA_NIRI_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/niri}/scripts/session.sh\""
```

For the packaged session, `CAELESTIA_NIRI_DIR` points to the packaged scripts.
Personal configs also need the desired Caelestia binds/theme includes; use
`/usr/share/caelestia-niri/dots/niri/config.kdl` as a reference. Existing configs
are never extended automatically. Shell preferences in `caelestia/shell.json`
are retained. A user Quickshell `caelestia` override must be moved aside if it
shadows `/etc/xdg/quickshell/caelestia`.

The built-in Logout command on niri requests `niri msg action quit
--skip-confirmation`, letting `niri-session` clean up and return to the display
manager. Custom external session commands remain configurable.

Do not run a second shell from the old session's autostart. Disable the old
shell's autostart before the next login if it is enabled; package installation
does not stop it. Keep using the CLI for wallpaper/colour controls; manage this
native installation through pacman instead of CLI install/update.

The configs package depends on matugen and supplies `caelestia-matugen`.
Choosing a wallpaper in the adapted shell generates its dynamic palette with
matugen and applies Caelestia application/niri theme hooks. For terminal use:

```sh
caelestia-matugen wallpaper -f /path/to/wallpaper.jpg
```

The adapter leaves an existing `~/.config/matugen/config.toml` intact. Its own
configuration is under `/usr/share/caelestia-niri/dots/niri/scripts/matugen.toml`.
Shell previews and light/dark/variant controls use the same provider.
After updating packages, restart the shell manually to load the updated QML.
**Nexus → Wallpaper & style → Interface scale (%)** adjusts the shell from
75–150%; it does not change niri output scaling.

Package updates replace packaged shell/KDL files, leaving the personal niri
config and its includes intact. Fallback-profile overrides stay in
`$XDG_CONFIG_HOME/caelestia/niri-user.kdl`. Reapply application templates explicitly
when wanted. Rebuild after relevant Qt/Quickshell ABI changes.
