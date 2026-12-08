#!/usr/bin/env python3
"""Build local Arch packages on disk, sequentially, inside a memory-limited scope."""

import argparse
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile
import tomllib


def git(repo: Path, *args: str) -> str:
    return subprocess.check_output(["git", "-C", str(repo), *args], text=True).strip()


def snapshot(repo: Path, archive: Path, prefix: str, metadata: dict) -> None:
    names = subprocess.check_output(["git", "-C", str(repo), "ls-files", "-c", "-o", "--exclude-standard", "-z"]).decode().split("\0")
    with tarfile.open(archive, "w") as tar:
        for name in sorted(set(filter(None, names))):
            path = repo / name
            if not path.is_file() and not path.is_symlink():
                continue
            if path.is_symlink() and not path.resolve().is_relative_to(repo):
                raise ValueError(f"Source symlink escapes repository: {path}")
            tar.add(path, arcname=f"{prefix}/{name}", recursive=False)
        content = (json.dumps(metadata, indent=2) + "\n").encode()
        info = tarfile.TarInfo(f"{prefix}/.caelestia-source.json")
        info.size = len(content)
        info.mode = 0o644
        tar.addfile(info, io.BytesIO(content))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--configs", type=Path, help="dotfiles checkout; default: sibling caelestia-configs")
    parser.add_argument("--output", type=Path, help="output directory; default: build-niri/packages")
    parser.add_argument("--reuse-build", action="store_true", help="reuse this checkout's build-niri; reconfigure and refresh it before packaging")
    parser.add_argument("--prepare-only", action="store_true", help="prepare source archives and recipe without compiling")
    parser.add_argument("--bounded", action="store_true", help=argparse.SUPPRESS)
    args = parser.parse_args()
    if os.geteuid() == 0:
        parser.error("run as the normal user, without sudo")
    if not args.bounded:
        command = ["systemd-run", "--user", "--scope", "--quiet", "-p", "MemoryMax=1200M",
                   "-p", "MemorySwapMax=256M", sys.executable, str(Path(__file__).resolve()),
                   *sys.argv[1:], "--bounded"]
        raise SystemExit(subprocess.run(command).returncode)
    shell = Path(__file__).resolve().parents[2]
    configs = (args.configs or shell.parent / "caelestia-configs").resolve()
    output = (args.output or shell / "build-niri/packages").resolve()
    work = output / "work"
    temporary = work / "tmp"
    temporary.mkdir(parents=True, exist_ok=True)
    for directory in [output, temporary]:
        filesystem = subprocess.check_output(["findmnt", "-n", "-o", "FSTYPE", "-T", str(directory)], text=True).strip()
        if filesystem in {"tmpfs", "ramfs"}:
            parser.error(f"refusing to build on {filesystem}: {directory}")
    if shutil.disk_usage(output).free < 2 * 1024**3:
        parser.error("at least 2 GiB free disk space is required")
    tag = git(shell, "describe", "--tags", "--abbrev=0").removeprefix("v")
    if not all(part.isdecimal() for part in tag.split(".")):
        parser.error(f"non-numeric CMake version: {tag}")
    metadata = {
        "shell_version": tag,
        "shell_revision": git(shell, "rev-parse", "HEAD"),
        "configs_revision": git(configs, "rev-parse", "HEAD"),
        "shell_dirty": bool(git(shell, "status", "--porcelain")),
        "configs_dirty": bool(git(configs, "status", "--porcelain")),
        "package_version": tag + ".r" + git(shell, "rev-list", "--count", "HEAD") + "." + datetime.now(timezone.utc).strftime("%Y%m%d%H%M%S"),
    }
    archives = [work / "caelestia-shell.tar", work / "caelestia-configs.tar"]
    snapshot(shell, archives[0], "caelestia-shell", metadata)
    snapshot(configs, archives[1], "caelestia-configs", metadata)
    checksums = []
    for archive in archives:
        with archive.open("rb") as handle:
            checksums.append(hashlib.file_digest(handle, "sha256").hexdigest())
    recipe = (shell / "packaging/arch/PKGBUILD").read_text()
    recipe = recipe.replace("@SHELL_SHA256@", checksums[0]).replace("@CONFIGS_SHA256@", checksums[1])
    manifest = tomllib.loads((configs / "manifest.toml").read_text())
    packages = list(manifest.get("packages", []))
    for component in manifest["components"]:
        if component.get("default", False):
            packages.extend(component.get("packages", []))
    dependencies = [name for name in dict.fromkeys(packages) if not name.startswith("local:")]
    recipe = recipe.replace("@APP_DEPENDENCIES@", " ".join(shlex_quote(name) for name in dependencies))
    (work / "PKGBUILD").write_text(recipe)
    shutil.copy2(shell / "packaging/arch/caelestia-niri.install", work)
    config = work / "makepkg.conf"
    config.write_text('source /etc/makepkg.conf\n' +
                      f'BUILDDIR={shlex_quote(str(work))}\nPKGDEST={shlex_quote(str(output))}\n' +
                      'MAKEFLAGS="-j1"\nCOMPRESSZST=(zstd -c -T1 -1)\nPKGEXT=".pkg.tar.zst"\n')
    (output / "sources.json").write_text(json.dumps(metadata | {"source_sha256": checksums}, indent=2) + "\n")
    print(json.dumps(metadata, indent=2), flush=True)
    print(f"Prepared recipe: {work / 'PKGBUILD'}", flush=True)
    if args.prepare_only:
        return
    env = dict(os.environ, TMPDIR=str(temporary), BUILDDIR=str(work), PKGDEST=str(output),
               SRCDEST=str(work), SRCPKGDEST=str(output), LOGDEST=str(work),
               CMAKE_BUILD_PARALLEL_LEVEL="1", MAKEFLAGS="-j1",
               SOURCE_DATE_EPOCH=git(shell, "log", "-1", "--format=%ct"))
    if args.reuse_build:
        build = shell / "build-niri"
        cache = build / "CMakeCache.txt"
        if not cache.is_file() or f"CMAKE_HOME_DIRECTORY:INTERNAL={shell}" not in cache.read_text():
            parser.error("build-niri does not belong to this source checkout")
        env.update(CAELESTIA_REUSE_BUILD_DIR=str(build), CAELESTIA_REUSE_SOURCE_DIR=str(shell))
    # Extract each snapshot into a clean source tree so deleted files cannot
    # survive from a previous package. --reuse-build keeps its external cache.
    subprocess.run(["makepkg", "--config", str(config), "--force", "--cleanbuild"], cwd=work, env=env, check=True)
    latest = output / "latest"
    latest.mkdir(exist_ok=True)
    for name in ["caelestia-shell-niri", "caelestia-configs-niri", "caelestia-niri"]:
        candidates = list(output.glob(f"{name}-{metadata['package_version']}-1-*.pkg.tar.zst"))
        if len(candidates) != 1:
            raise RuntimeError(f"Expected one freshly built package for {name}, got {candidates}")
        link = latest / f"{name}.pkg.tar.zst"
        link.unlink(missing_ok=True)
        link.symlink_to(candidates[0])
        print(link, flush=True)


def shlex_quote(value: str) -> str:
    import shlex
    return shlex.quote(value)


if __name__ == "__main__":
    main()
