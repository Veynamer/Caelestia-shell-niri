# Local Arch packages for Caelestia on niri

This builds three pacman packages from the current shell and dotfiles checkouts:

- `caelestia-shell-niri`: the shell, assets, version helper and all native QML plugins.
- `caelestia-configs-niri`: niri configuration for the stock session, application templates,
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
The extracted package sources are cleared on each build so deleted files cannot
remain in new packages; the external `build-niri` cache is retained in reuse mode.

Inspect the files, then install all three packages in one transaction:

```sh
sudo pacman -U build-niri/packages/latest/*.pkg.tar.zst
```

The local package names conflict with the upstream shell package, and the
configs package replaces the standalone Firefox theme host. Pacman owns all
system files and can uninstall them normally. The metapackage never restarts
a running shell or writes into a home directory from a pacman hook.

As your desktop user, apply dotfiles:

```sh
caelestia-niri-apply --init-theme
```

Existing files are kept by default. Missing niri defaults are copied into
`$XDG_CONFIG_HOME/niri` for the stock session. To replace application templates
and helper scripts (existing niri KDL is always kept):

```sh
caelestia-niri-apply --overwrite --init-theme
```

Replaced files are backed up under `$XDG_STATE_HOME/caelestia/config-backups`.
Unrelated files are not removed. No old compositor configuration is installed.
Firefox profiles must exist before their userChrome/user.js templates can be
applied. The apply helper does not run application/package install hooks.

Choose the standard **Niri** entry in the display manager, or run `niri-session`
from a TTY. The packages install no separate desktop session or compositor
launcher. Stock niri reads `$XDG_CONFIG_HOME/niri/config.kdl` (normally
`~/.config/niri/config.kdl`). There is no generated fallback profile under the
state directory and no launcher setting `NIRI_CONFIG`.

`caelestia-niri-apply` prepares theme hooks and validates the config at apply
time. It preserves existing niri KDL, including personal keyboard/output settings,
even with `--overwrite`. Missing files are added; updated helper scripts can be
applied with `--overwrite`. Review/merge changes to existing KDL explicitly.
It does not change, reload or restart the running session.

Caelestia starts from niri's config after its display and socket exist. An
existing personal config needs one autostart entry (do not duplicate it):

```kdl
spawn-sh-at-startup "exec sh \"${XDG_CONFIG_HOME:-$HOME/.config}/niri/scripts/session.sh\""
```

Personal configs also need the desired Caelestia binds/theme includes; use
`/usr/share/caelestia-niri/dots/niri/config.kdl` as a reference. Existing configs
are never extended automatically. Shell preferences in `caelestia/shell.json`
are retained. A user Quickshell `caelestia` override must be moved aside if it
shadows `/etc/xdg/quickshell/caelestia`.

Upgrading from the former packages removes the package-owned
`caelestia-niri-session` command and **Caelestia (niri)** login entry. Select
**Niri** on the next login. Existing personal config/startup entries keep working;
an old generated state-directory profile is no longer used or deleted by setup.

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
config and its includes intact. Personal overrides stay in
`$XDG_CONFIG_HOME/caelestia/niri-user.kdl`. Reapply application templates explicitly
when wanted. Rebuild after relevant Qt/Quickshell ABI changes.
