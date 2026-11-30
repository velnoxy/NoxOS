#!/usr/bin/env python3
"""NoxOS paket yönetimi ve sistem arayüz komutu (nox -> DNF5/Zapret2)."""

import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys


READ_ONLY_ACTIONS = {"search", "info", "list"}
MUTATING_MAP = {
    "install": "install",
    "remove": "remove",
    "update": "upgrade",
    "upgrade": "upgrade",
}
ZAPRET2_TOOL = Path("/usr/libexec/noxos-zapret2-preset")


def privilege_prefix() -> list[str]:
    if hasattr(os, "geteuid") and os.geteuid() == 0:
        return []
    for tool in ("pkexec", "sudo"):
        if shutil.which(tool) is not None:
            return [tool]
    raise RuntimeError("Yetki yükseltme aracı (pkexec veya sudo) bulunamadı.")


def build_dnf_command(action: str, targets: list[str], installroot: str | None = None, refresh: bool = False) -> list[str]:
    if shutil.which("dnf5") is None:
        raise FileNotFoundError("dnf5 komutu bulunamadı.")

    if action in READ_ONLY_ACTIONS:
        subcommand = action
        cmd = ["dnf5", subcommand]
        if action == "list" and not targets:
            cmd.append("--installed")
        if installroot:
            cmd.append(f"--installroot={installroot}")
        cmd.extend(targets)
        return cmd

    if action not in MUTATING_MAP:
        raise ValueError(f"Desteklenmeyen nox komutu: {action}")

    dnf_action = MUTATING_MAP[action]
    cmd = [*privilege_prefix(), "dnf5", dnf_action]
    if refresh or dnf_action == "upgrade":
        cmd.append("--refresh")
    if installroot:
        cmd.append(f"--installroot={installroot}")
    cmd.extend(targets)
    return cmd


def run_zapret2_command(preset: str, root: Path = Path("/"), tool_path: Path = ZAPRET2_TOOL) -> int:
    if preset == "list":
        presets_file = root / "etc/zapret2/presets.json"
        if not presets_file.is_file():
            presets_file = Path(__file__).resolve().parents[2] / "configs/etc/zapret2/presets.json"
        if not presets_file.is_file():
            print(f"[HATA] Zapret2 preset dosyası bulunamadı: {presets_file}", file=sys.stderr)
            return 1
        print(presets_file.read_text(encoding="utf-8"))
        return 0

    if not tool_path.is_file():
        print(f"[HATA] Zapret2 ayar aracı bulunamadı: {tool_path}", file=sys.stderr)
        return 127

    cmd = [str(tool_path), "--root", str(root), "--preset", preset]
    if str(root) == "/" and hasattr(os, "geteuid") and os.geteuid() != 0:
        cmd = [*privilege_prefix(), *cmd]
    return subprocess.run(cmd, check=False).returncode


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        prog="nox",
        description="NoxOS paket yönetimi (DNF5) ve sistem aracı.",
    )
    parser.add_argument("--root", dest="installroot", help="Alternatif hedef kök dizini (--installroot)")
    parser.add_argument("--refresh", action="store_true", help="Depo meta verilerini yenile")

    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("install", "remove", "search", "info"):
        p = sub.add_parser(name)
        p.add_argument("packages", nargs="+", help="Paket adı veya arama terimi")
    for name in ("update", "upgrade", "list"):
        p = sub.add_parser(name)
        p.add_argument("packages", nargs="*", help="İsteğe bağlı paket filtreleri")

    z = sub.add_parser("zapret2")
    z.add_argument("preset", help="Preset kimliği, 'none' veya 'list'")

    args = parser.parse_args(argv)
    if args.command == "zapret2":
        try:
            return run_zapret2_command(args.preset, root=Path(args.installroot or "/"))
        except (OSError, RuntimeError) as error:
            print(f"[HATA] {error}", file=sys.stderr)
            return 1

    try:
        cmd = build_dnf_command(args.command, args.packages, args.installroot, args.refresh)
    except FileNotFoundError as error:
        print(f"[HATA] {error}", file=sys.stderr)
        return 127
    except (RuntimeError, ValueError) as error:
        print(f"[HATA] {error}", file=sys.stderr)
        return 1

    return subprocess.run(cmd, check=False).returncode


if __name__ == "__main__":
    sys.exit(main())
