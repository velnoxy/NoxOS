#!/usr/bin/env python3
"""NoxOS evrensel paket köprüsü: .deb -> RPM, Distrobox (AUR/Debian), Flatpak ve AppImage."""

from dataclasses import dataclass
import hashlib
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import subprocess
import tempfile


ARCH_CONTAINER = "noxos-arch"
ARCH_IMAGE = "docker.io/library/archlinux:latest"
DEBIAN_CONTAINER = "noxos-debian"
DEBIAN_IMAGE = "docker.io/library/debian:stable"

AUR_NAME_RE = re.compile(r"^[a-z0-9@._][a-z0-9@._+-]{0,127}$")
FLATPAK_ID_RE = re.compile(r"^[A-Za-z0-9_][A-Za-z0-9_.-]{1,127}$")
DEB_PKG_RE = re.compile(r"^[a-z0-9][a-z0-9+.-]{0,127}$")
DEB_VER_RE = re.compile(r"^[A-Za-z0-9.+:~-]{1,127}$")
SAFE_SLUG_RE = re.compile(r"[^A-Za-z0-9._-]+")

DEB_ARCH_MAP = {
    "amd64": "x86_64",
    "x86_64": "x86_64",
    "all": "noarch",
    "noarch": "noarch",
    "i386": "i686",
}


@dataclass(frozen=True)
class DebMetadata:
    name: str
    version: str
    release: str
    arch: str
    summary: str
    description: str


def require_tool(name: str) -> str:
    path = shutil.which(name)
    if path is None:
        raise FileNotFoundError(f"{name} komutu bulunamadı.")
    return path


def validate_aur_package(name: str) -> str:
    if not AUR_NAME_RE.fullmatch(name):
        raise ValueError(f"Geçersiz AUR paket adı: {name}")
    return name


def validate_flatpak_id(app_id: str) -> str:
    if not FLATPAK_ID_RE.fullmatch(app_id):
        raise ValueError(f"Geçersiz Flatpak uygulama kimliği: {app_id}")
    return app_id


def sanitize_rpm_text(text: str, fallback: str = "Converted Debian package") -> str:
    cleaned = "".join(ch if ch >= " " or ch == "\n" else " " for ch in text).strip()
    if not cleaned:
        cleaned = fallback
    return cleaned.replace("%", "%%")


def _escape_rpm_path(path_str: str) -> str:
    escaped = path_str.replace('"', '\\"').replace("%", "%%")
    return f'"{escaped}"'


def normalize_deb_version(raw: str) -> tuple[str, str]:
    if not DEB_VER_RE.fullmatch(raw):
        raise ValueError(f"Geçersiz .deb sürüm biçimi: {raw}")
    without_epoch = raw.split(":", 1)[-1]
    if "-" in without_epoch:
        upstream, rel = without_epoch.rsplit("-", 1)
    else:
        upstream, rel = without_epoch, "1"
    ver = re.sub(r"[^A-Za-z0-9.+~]", ".", upstream).strip(".") or "0"
    release = re.sub(r"[^A-Za-z0-9.+]", ".", rel).strip(".") or "1"
    return ver, f"{release}.noxdeb"


def parse_deb_control(text: str) -> DebMetadata:
    fields: dict[str, str] = {}
    current_key: str | None = None
    for line in text.splitlines():
        if not line.strip():
            break
        if line[0].isspace() and current_key is not None:
            fields[current_key] = fields[current_key] + "\n" + line.strip()
        elif ":" in line:
            key, val = line.split(":", 1)
            current_key = key.strip().lower()
            fields[current_key] = val.strip()

    raw_name = fields.get("package", "")
    if not DEB_PKG_RE.fullmatch(raw_name):
        raise ValueError(f"Geçersiz .deb paket adı: {raw_name!r}")
    rpm_name = raw_name.replace("+", "plus")

    ver, release = normalize_deb_version(fields.get("version", ""))
    raw_arch = fields.get("architecture", "amd64").lower()
    if raw_arch not in DEB_ARCH_MAP:
        raise ValueError(f"Desteklenmeyen .deb mimarisi: {raw_arch}")

    raw_desc = fields.get("description", f"{rpm_name} package")
    lines = [ln for ln in raw_desc.splitlines() if ln.strip() != "."]
    summary = sanitize_rpm_text(lines[0] if lines else raw_name, raw_name)[:120].replace("\n", " ")
    description = sanitize_rpm_text("\n".join(lines), summary)
    return DebMetadata(
        name=rpm_name,
        version=ver,
        release=release,
        arch=DEB_ARCH_MAP[raw_arch],
        summary=summary,
        description=description,
    )


def _find_archive_member(members: list[str], prefix: str) -> str:
    for item in members:
        clean = item.strip()
        if clean.startswith(prefix):
            return clean
    raise ValueError(f".deb arşivinde gerekli üye bulunamadı: {prefix}*")


def _safe_tar_members(archive: Path) -> list[str]:
    listing = subprocess.run(["tar", "-tf", str(archive)], check=True, capture_output=True, text=True)
    safe_files: list[str] = []
    for raw in listing.stdout.splitlines():
        if raw.startswith("/") or "\x00" in raw:
            raise ValueError(f"Güvensiz arşiv yolu reddedildi: {raw}")
        norm = raw[2:] if raw.startswith("./") else raw
        if not norm or norm == ".":
            continue
        posix = PurePosixPath(norm)
        if posix.is_absolute() or ".." in posix.parts:
            raise ValueError(f"Güvensiz arşiv yolu reddedildi: {raw}")
        if not raw.endswith("/"):
            safe_files.append("/" + "/".join(posix.parts))
    return safe_files


def convert_deb_to_rpm(deb_path: Path, out_dir: Path) -> Path:
    resolved_deb = deb_path.resolve()
    if not resolved_deb.is_file():
        raise FileNotFoundError(f".deb dosyası bulunamadı: {deb_path}")

    require_tool("ar")
    require_tool("tar")
    require_tool("rpmbuild")
    out_dir.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="noxos-deb2rpm-") as tmp:
        work = Path(tmp)
        unpack = work / "deb"
        topdir = work / "rpmbuild"
        payload = work / "payload"
        for sub in (unpack, payload, topdir / "SPECS", topdir / "RPMS", topdir / "BUILD", topdir / "SOURCES", topdir / "SRPMS"):
            sub.mkdir(parents=True, exist_ok=True)

        ar_list = subprocess.run(["ar", "-t", str(resolved_deb)], check=True, capture_output=True, text=True)
        members = ar_list.stdout.splitlines()
        control_member = _find_archive_member(members, "control.tar")
        data_member = _find_archive_member(members, "data.tar")

        subprocess.run(["ar", "x", str(resolved_deb), control_member, data_member], cwd=unpack, check=True)
        control_tar = unpack / control_member
        data_tar = unpack / data_member
        _safe_tar_members(control_tar)
        installed_paths = _safe_tar_members(data_tar)
        if not installed_paths:
            raise ValueError(".deb paketi kurulabilir dosya içermiyor.")

        control_dir = work / "control"
        control_dir.mkdir()
        subprocess.run(["tar", "-xf", str(control_tar), "-C", str(control_dir)], check=True)
        control_file = control_dir / "control"
        if not control_file.is_file():
            raise ValueError(".deb içinde control dosyası bulunamadı.")
        meta = parse_deb_control(control_file.read_text(encoding="utf-8", errors="replace"))

        subprocess.run(["tar", "-xf", str(data_tar), "-C", str(payload)], check=True)
        files_block = "\n".join(_escape_rpm_path(path) for path in sorted(set(installed_paths)))
        spec_content = (
            "%define _binary_payload w6.zstdio\n"
            "%global debug_package %{nil}\n"
            f"Name: {meta.name}\n"
            f"Version: {meta.version}\n"
            f"Release: {meta.release}\n"
            f"Summary: {meta.summary}\n"
            "License: Unknown\n"
            f"BuildArch: {meta.arch}\n"
            "AutoReqProv: no\n\n"
            "%description\n"
            f"{meta.description}\n\n"
            "%install\n"
            f'mkdir -p "%{{buildroot}}" && cp -a "{payload}/." "%{{buildroot}}/"\n\n'
            "%files\n"
            f"{files_block}\n"
        )
        spec_path = topdir / "SPECS" / f"{meta.name}.spec"
        spec_path.write_text(spec_content, encoding="utf-8")

        subprocess.run(
            ["rpmbuild", "-bb", "--define", f"_topdir {topdir}", str(spec_path)],
            check=True,
        )
        built_rpms = sorted((topdir / "RPMS").rglob("*.rpm"))
        if not built_rpms:
            raise RuntimeError("rpmbuild çıktı RPM dosyası üretemedi.")
        target = out_dir / built_rpms[0].name
        shutil.copy2(built_rpms[0], target)
        return target


def install_appimage(appimage_path: Path, home_dir: Path | None = None) -> tuple[Path, Path, Path]:
    resolved = appimage_path.resolve()
    if not resolved.is_file():
        raise FileNotFoundError(f"AppImage dosyası bulunamadı: {appimage_path}")

    home = home_dir or Path.home()
    stem = SAFE_SLUG_RE.sub("-", resolved.stem).strip(".-").lower() or "appimage"
    apps_dir = home / ".local/share/noxos/appimages"
    bin_dir = home / ".local/bin"
    desktop_dir = home / ".local/share/applications"
    for directory in (apps_dir, bin_dir, desktop_dir):
        directory.mkdir(parents=True, exist_ok=True)

    target_image = apps_dir / f"{stem}.AppImage"
    shutil.copy2(resolved, target_image)
    os.chmod(target_image, 0o755)

    bin_link = bin_dir / stem
    if bin_link.is_symlink() or bin_link.exists():
        bin_link.unlink()
    bin_link.symlink_to(target_image)

    digest = hashlib.sha256(target_image.read_bytes()).hexdigest()[:12]
    desktop_file = desktop_dir / f"noxos-appimage-{stem}.desktop"
    display_name = re.sub(r"[\r\n]+", " ", resolved.stem).strip() or stem
    desktop_file.write_text(
        "[Desktop Entry]\n"
        "Type=Application\n"
        f"Name={display_name}\n"
        f"Comment=NoxOS AppImage ({digest})\n"
        f"Exec={target_image}\n"
        "Terminal=false\n"
        "Categories=Utility;\n",
        encoding="utf-8",
    )
    os.chmod(desktop_file, 0o644)
    return target_image, bin_link, desktop_file


def remove_appimage(target: str, home_dir: Path | None = None) -> bool:
    home = home_dir or Path.home()
    slug = SAFE_SLUG_RE.sub("-", Path(target).stem if target.lower().endswith(".appimage") else target).strip(".-").lower()
    if not slug:
        return False
    removed = False
    for path in (
        home / ".local/share/noxos/appimages" / f"{slug}.AppImage",
        home / ".local/bin" / slug,
        home / ".local/share/applications" / f"noxos-appimage-{slug}.desktop",
    ):
        if path.is_symlink() or path.exists():
            path.unlink()
            removed = True
    return removed


def list_appimages(home_dir: Path | None = None) -> list[str]:
    home = home_dir or Path.home()
    apps_dir = home / ".local/share/noxos/appimages"
    if not apps_dir.is_dir():
        return []
    return sorted(p.stem for p in apps_dir.glob("*.AppImage") if p.is_file())


def distrobox_container_exists(name: str) -> bool:
    require_tool("distrobox")
    res = subprocess.run(["distrobox", "list", "--no-color"], check=False, capture_output=True, text=True)
    if res.returncode != 0:
        return False
    for line in res.stdout.splitlines():
        cols = [col.strip() for col in line.split("|")]
        if len(cols) >= 2 and cols[1] == name:
            return True
    return False


def ensure_distrobox_container(name: str, image: str, init_packages: list[str] | None = None) -> None:
    require_tool("podman")
    require_tool("distrobox")
    if distrobox_container_exists(name):
        return
    cmd = ["distrobox", "create", "--name", name, "--image", image, "--yes"]
    if init_packages:
        cmd.extend(["--additional-packages", " ".join(init_packages)])
    subprocess.run(cmd, check=True)


def run_aur_action(action: str, packages: list[str], upgrade_only: bool = False) -> int:
    ensure_distrobox_container(ARCH_CONTAINER, ARCH_IMAGE, init_packages=["base-devel", "git"])

    helper_setup = (
        "if command -v paru >/dev/null 2>&1; then h=paru; "
        "elif command -v yay >/dev/null 2>&1; then h=yay; "
        "else "
        "tmp=$(mktemp -d) && trap 'rm -rf \"$tmp\"' EXIT && "
        "git clone --depth 1 https://aur.archlinux.org/yay-bin.git \"$tmp/yay-bin\" && "
        "(cd \"$tmp/yay-bin\" && makepkg -si --noconfirm) && h=yay; "
        "fi; "
    )
    if action == "install":
        validated = [validate_aur_package(p) for p in packages]
        shell_cmd = helper_setup + 'exec "$h" -S --needed "$@"'
        return subprocess.run(["distrobox", "enter", ARCH_CONTAINER, "--", "sh", "-c", shell_cmd, "nox-aur", *validated], check=False).returncode
    if action == "remove":
        validated = [validate_aur_package(p) for p in packages]
        shell_cmd = helper_setup + 'exec "$h" -Rns "$@"'
        return subprocess.run(["distrobox", "enter", ARCH_CONTAINER, "--", "sh", "-c", shell_cmd, "nox-aur", *validated], check=False).returncode
    if action == "search":
        terms = [validate_aur_package(p) for p in packages]
        shell_cmd = helper_setup + 'exec "$h" -Ss "$@"'
        return subprocess.run(["distrobox", "enter", ARCH_CONTAINER, "--", "sh", "-c", shell_cmd, "nox-aur", *terms], check=False).returncode
    if action == "info":
        validated = [validate_aur_package(p) for p in packages]
        shell_cmd = helper_setup + 'exec "$h" -Si "$@"'
        return subprocess.run(["distrobox", "enter", ARCH_CONTAINER, "--", "sh", "-c", shell_cmd, "nox-aur", *validated], check=False).returncode
    if action == "list":
        cmd = ["distrobox", "enter", ARCH_CONTAINER, "--", "pacman", "-Qm"]
        if packages:
            cmd.extend(validate_aur_package(p) for p in packages)
        return subprocess.run(cmd, check=False).returncode
    if action in ("update", "upgrade"):
        shell_cmd = helper_setup + 'exec "$h" -Syu'
        return subprocess.run(["distrobox", "enter", ARCH_CONTAINER, "--", "sh", "-c", shell_cmd], check=False).returncode
    raise ValueError(f"Desteklenmeyen AUR eylemi: {action}")


def install_deb_sandbox(deb_path: Path) -> int:
    resolved = deb_path.resolve()
    if not resolved.is_file():
        raise FileNotFoundError(f".deb dosyası bulunamadı: {deb_path}")
    ensure_distrobox_container(DEBIAN_CONTAINER, DEBIAN_IMAGE)
    cmd = [
        "distrobox",
        "enter",
        DEBIAN_CONTAINER,
        "--",
        "sh",
        "-c",
        'sudo apt-get update && exec sudo apt-get install -y -- "$1"',
        "nox-deb",
        str(resolved),
    ]
    return subprocess.run(cmd, check=False).returncode


def run_flatpak_action(action: str, targets: list[str]) -> int:
    require_tool("flatpak")
    if action == "install":
        validated = [validate_flatpak_id(t) for t in targets]
        return subprocess.run(["flatpak", "install", "-y", "flathub", *validated], check=False).returncode
    if action == "remove":
        validated = [validate_flatpak_id(t) for t in targets]
        return subprocess.run(["flatpak", "uninstall", "-y", *validated], check=False).returncode
    if action == "search":
        return subprocess.run(["flatpak", "search", *targets], check=False).returncode
    if action == "info":
        validated = [validate_flatpak_id(t) for t in targets]
        return subprocess.run(["flatpak", "info", *validated], check=False).returncode
    if action == "list":
        return subprocess.run(["flatpak", "list", "--app"], check=False).returncode
    if action in ("update", "upgrade"):
        return subprocess.run(["flatpak", "update", "-y", *targets], check=False).returncode
    raise ValueError(f"Desteklenmeyen Flatpak eylemi: {action}")
