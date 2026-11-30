#!/usr/bin/env python3
"""Faz 4 .final-system/*.files kayıtlarından Faz 6 RPM sahiplik spec taslakları üretir."""

import argparse
import json
from pathlib import Path
import re
import sys


EXCLUDED_PREFIXES = (
    "/sources/",
    "/tools/",
    "/tmp/",
    "/var/tmp/",
    "/var/log/",
    "/dev/",
    "/proc/",
    "/sys/",
    "/run/",
)
EXCLUDED_EXACT = {
    "/etc/ld.so.cache",
    "/etc/machine-id",
    "/var/lib/dbus/machine-id",
}
ARCHIVE_SUFFIX_RE = re.compile(r"\.(tar\.(xz|gz|bz2|zst)|tgz)$")
VERSION_RE = re.compile(r"[-_]?([0-9][A-Za-z0-9._-]*)$")


def parse_version(archive: str) -> str:
    stem = ARCHIVE_SUFFIX_RE.sub("", archive)
    stem = re.sub(r"-src$", "", stem)
    match = VERSION_RE.search(stem)
    if not match:
        return "0"
    version = match.group(1).lstrip("._-")
    return version.replace("-", ".") or "0"


def should_track(path: str) -> bool:
    if not path.startswith("/") or path in EXCLUDED_EXACT:
        return False
    return not any(path.startswith(prefix) for prefix in EXCLUDED_PREFIXES)


def generate_specs(order_file: Path, state_dir: Path, output_dir: Path) -> dict:
    output_dir.mkdir(parents=True, exist_ok=True)
    stages = []
    for line in order_file.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        parts = line.split()
        stages.append((parts[0], parts[1]))

    # Aynı dosya birden fazla aşamada güncellendiyse son kuran aşamayı sahip say.
    owner_by_path: dict[str, str] = {}
    stage_versions: dict[str, str] = {}
    missing_stages: list[str] = []

    for stage, archive in stages:
        stage_versions[stage] = parse_version(archive)
        files_path = state_dir / f"{stage}.files"
        if not files_path.is_file():
            missing_stages.append(stage)
            continue
        for raw_line in files_path.read_text(encoding="utf-8", errors="replace").splitlines():
            path = raw_line.strip()
            if should_track(path):
                owner_by_path[path] = stage

    files_by_stage: dict[str, list[str]] = {stage: [] for stage, _ in stages}
    for path, owner in sorted(owner_by_path.items()):
        files_by_stage[owner].append(path)

    generated = []
    for stage, archive in stages:
        if stage in missing_stages:
            continue
        version = stage_versions[stage]
        owned = files_by_stage[stage]
        spec_path = output_dir / f"noxos-base-{stage}.spec"
        list_path = output_dir / f"noxos-base-{stage}.files"
        list_path.write_text("\n".join(owned) + ("\n" if owned else ""), encoding="utf-8")
        files_block = "\n".join(f'"{p}"' for p in owned)
        spec_body = (
            f"Name:           noxos-base-{stage}\n"
            f"Version:        {version}\n"
            "Release:        1%{?dist}\n"
            f"Summary:        NoxOS LFS 12.4-systemd base package ({stage})\n"
            "License:        Upstream-Manifest\n"
            "AutoReqProv:    no\n\n"
            "%description\n"
            f"RPM ownership manifest generated from {archive}.\n\n"
            "%install\n"
            'mkdir -p "%{buildroot}"\n'
            f'if [ -n "%{{?noxos_rootfs}}" ] && [ -f "{list_path.name}" ]; then\n'
            f'  while IFS= read -r abs_path; do\n'
            '    [ -n "$abs_path" ] || continue\n'
            '    rel=${abs_path#/}\n'
            '    if [ -e "%{noxos_rootfs}/$rel" ] || [ -L "%{noxos_rootfs}/$rel" ]; then\n'
            '      install -d "%{buildroot}/$(dirname "$rel")"\n'
            '      cp -a "%{noxos_rootfs}/$rel" "%{buildroot}/$rel"\n'
            "    fi\n"
            f'  done < "{list_path.name}"\n'
            "fi\n\n"
            "%files\n"
            f"{files_block}\n"
        )
        spec_path.write_text(spec_body, encoding="utf-8")
        generated.append({"stage": stage, "version": version, "files": len(owned), "spec": spec_path.name})

    manifest = {
        "order_file": str(order_file),
        "generated_specs": len(generated),
        "missing_stages": missing_stages,
        "tracked_files": len(owner_by_path),
        "packages": generated,
    }
    (output_dir / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    return manifest


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--order", type=Path, required=True, help="final-system-order.txt yolu")
    parser.add_argument("--state-dir", type=Path, required=True, help=".final-system dizini")
    parser.add_argument("--output-dir", type=Path, required=True, help="Üretilecek spec dizini")
    args = parser.parse_args(argv)
    manifest = generate_specs(args.order, args.state_dir, args.output_dir)
    print(
        f"{manifest['generated_specs']} RPM spec üretildi, "
        f"{manifest['tracked_files']} tekil dosya eşlendi "
        f"({len(manifest['missing_stages'])} eksik aşama)."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
