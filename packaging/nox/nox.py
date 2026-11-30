#!/usr/bin/env python3
"""NoxOS birleşik paket yöneticisi (DNF5/RPM, .deb, AUR, Flatpak, AppImage) ve Zapret2 CLI."""

import argparse
import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def _load_universal():
    for candidate in (Path(__file__).resolve().parent / "universal.py", Path("/usr/libexec/noxos/universal.py")):
        if candidate.is_file():
            spec = importlib.util.spec_from_file_location("nox_universal", candidate)
            if spec and spec.loader:
                module = importlib.util.module_from_spec(spec)
                spec.loader.exec_module(module)
                return module
    raise RuntimeError("NoxOS evrensel paket köprü modülü (universal.py) bulunamadı.")


universal = _load_universal()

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


def classify_target(target: str, explicit_backend: str | None = None) -> tuple[str, str]:
    if explicit_backend:
        return explicit_backend, target.split(":", 1)[-1] if target.startswith(f"{explicit_backend}:") else target
    lower = target.lower()
    if lower.startswith("aur:"):
        return "aur", target[4:]
    if lower.startswith("flatpak:"):
        return "flatpak", target[8:]
    if lower.startswith("appimage:"):
        return "appimage", target[9:]
    if lower.endswith(".deb"):
        return "deb", target
    if lower.endswith(".appimage"):
        return "appimage", target
    return "dnf", target


def _explicit_backend(args: argparse.Namespace) -> str | None:
    if getattr(args, "aur", False):
        return "aur"
    if getattr(args, "flatpak", False):
        return "flatpak"
    if getattr(args, "appimage", False):
        return "appimage"
    return None


def _run_dnf(action: str, targets: list[str], installroot: str | None, refresh: bool) -> int:
    cmd = build_dnf_command(action, targets, installroot, refresh)
    return subprocess.run(cmd, check=False).returncode


def _handle_package_action(args: argparse.Namespace) -> int:
    action = args.command
    backend_override = _explicit_backend(args)
    raw_targets: list[str] = list(getattr(args, "packages", []) or [])

    if action in ("update", "upgrade") and not raw_targets and backend_override is None:
        code = _run_dnf(action, [], args.installroot, args.refresh)
        if code != 0 or not getattr(args, "all_backends", False):
            return code
        if shutil.which("flatpak") is not None:
            flat_code = universal.run_flatpak_action("update", [])
            if flat_code != 0:
                return flat_code
        if shutil.which("distrobox") is not None and universal.distrobox_container_exists(universal.ARCH_CONTAINER):
            return universal.run_aur_action("update", [])
        return 0

    if action == "list" and not raw_targets:
        if backend_override == "aur":
            return universal.run_aur_action("list", [])
        if backend_override == "flatpak":
            return universal.run_flatpak_action("list", [])
        if backend_override == "appimage":
            for item in universal.list_appimages():
                print(item)
            return 0
        code = _run_dnf("list", [], args.installroot, args.refresh)
        if code == 0 and getattr(args, "all_backends", False):
            for item in universal.list_appimages():
                print(f"appimage:{item}")
        return code

    grouped: dict[str, list[str]] = {"dnf": [], "deb": [], "aur": [], "flatpak": [], "appimage": []}
    for raw in raw_targets:
        kind, value = classify_target(raw, backend_override)
        grouped[kind].append(value)

    if grouped["dnf"]:
        code = _run_dnf(action, grouped["dnf"], args.installroot, args.refresh)
        if code != 0:
            return code

    for deb_file in grouped["deb"]:
        if action != "install":
            raise ValueError(".deb dosya yolu yalnızca 'nox install' için kullanılabilir.")
        deb_path = Path(deb_file)
        if getattr(args, "sandbox", False):
            code = universal.install_deb_sandbox(deb_path)
            if code != 0:
                return code
        else:
            with tempfile.TemporaryDirectory(prefix="noxos-deb-rpm-") as tmp:
                rpm_file = universal.convert_deb_to_rpm(deb_path, Path(tmp))
                code = _run_dnf("install", [str(rpm_file)], args.installroot, args.refresh)
                if code != 0:
                    return code

    for app_target in grouped["appimage"]:
        if action == "install":
            img, link, desktop = universal.install_appimage(Path(app_target))
            print(f"AppImage kuruldu: {img} (komut: {link}, menü: {desktop})")
        elif action == "remove":
            if not universal.remove_appimage(app_target):
                print(f"[HATA] AppImage bulunamadı: {app_target}", file=sys.stderr)
                return 1
            print(f"AppImage kaldırıldı: {app_target}")
        elif action == "list":
            for item in universal.list_appimages():
                if not app_target or app_target in item:
                    print(item)
        else:
            raise ValueError(f"AppImage için desteklenmeyen komut: {action}")

    if grouped["aur"]:
        code = universal.run_aur_action(action, grouped["aur"])
        if code != 0:
            return code

    if grouped["flatpak"]:
        code = universal.run_flatpak_action(action, grouped["flatpak"])
        if code != 0:
            return code

    return 0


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
        description="NoxOS evrensel paket yöneticisi (DNF5, .deb, AUR, Flatpak, AppImage) ve Zapret2 aracı.",
    )
    parser.add_argument("--root", dest="installroot", help="Alternatif hedef kök dizini (--installroot)")
    parser.add_argument("--refresh", action="store_true", help="Depo meta verilerini yenile")

    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("install", "remove", "search", "info"):
        p = sub.add_parser(name)
        backend_grp = p.add_mutually_exclusive_group()
        backend_grp.add_argument("--aur", action="store_true", help="Arch Distrobox AUR arka ucunu kullan")
        backend_grp.add_argument("--flatpak", action="store_true", help="Flatpak (Flathub) arka ucunu kullan")
        backend_grp.add_argument("--appimage", action="store_true", help="AppImage arka ucunu kullan")
        if name == "install":
            p.add_argument("--sandbox", action="store_true", help=".deb paketini RPM yerine Debian Distrobox içinde kur")
        p.add_argument("packages", nargs="+", help="Paket adı, 'aur:<ad>', 'flatpak:<id>' veya '.rpm/.deb/.AppImage' yolu")

    for name in ("update", "upgrade", "list"):
        p = sub.add_parser(name)
        backend_grp = p.add_mutually_exclusive_group()
        backend_grp.add_argument("--aur", action="store_true", help="Arch Distrobox AUR arka ucunu kullan")
        backend_grp.add_argument("--flatpak", action="store_true", help="Flatpak (Flathub) arka ucunu kullan")
        if name == "list":
            backend_grp.add_argument("--appimage", action="store_true", help="Kurulu AppImage uygulamalarını listele")
        p.add_argument("--all", dest="all_backends", action="store_true", help="DNF5 ile birlikte Flatpak ve AUR/AppImage katmanlarını da kapsa")
        p.add_argument("packages", nargs="*", help="İsteğe bağlı paket filtreleri")

    d2r = sub.add_parser("deb2rpm", help=".deb paketini yerel .rpm paketine dönüştür")
    d2r.add_argument("deb_file", type=Path, help="Dönüştürülecek .deb dosyası")
    d2r.add_argument("--out-dir", type=Path, default=Path("."), help="Çıktı RPM dizini")

    sc = sub.add_parser("setup-containers", help="AUR (Arch) ve .deb sandbox (Debian) Distrobox katmanlarını hazırla")
    sc.add_argument("--target", choices=("arch", "debian", "all"), default="all")

    z = sub.add_parser("zapret2")
    z.add_argument("preset", help="Preset kimliği, 'none' veya 'list'")

    args = parser.parse_args(argv)
    try:
        if args.command == "zapret2":
            return run_zapret2_command(args.preset, root=Path(args.installroot or "/"))
        if args.command == "deb2rpm":
            rpm_path = universal.convert_deb_to_rpm(args.deb_file, args.out_dir)
            print(f"RPM üretildi: {rpm_path}")
            return 0
        if args.command == "setup-containers":
            if args.target in ("arch", "all"):
                universal.ensure_distrobox_container(
                    universal.ARCH_CONTAINER,
                    universal.ARCH_IMAGE,
                    init_packages=["base-devel", "git"],
                )
            if args.target in ("debian", "all"):
                universal.ensure_distrobox_container(universal.DEBIAN_CONTAINER, universal.DEBIAN_IMAGE)
            return 0
        return _handle_package_action(args)
    except FileNotFoundError as error:
        print(f"[HATA] {error}", file=sys.stderr)
        return 127
    except (OSError, RuntimeError, ValueError, subprocess.CalledProcessError) as error:
        print(f"[HATA] {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
