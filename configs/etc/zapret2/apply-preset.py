#!/usr/bin/env python3
"""NoxOS Zapret2 preset seçicisi: hedef kökte yapılandırma ve servis durumunu ayarlar."""

import argparse
import json
import os
from pathlib import Path
import shlex
import sys


DEFAULT_PRESETS_FILE = Path("/etc/zapret2/presets.json")


def load_presets(presets_file: Path = DEFAULT_PRESETS_FILE) -> list[dict]:
    data = json.loads(presets_file.read_text(encoding="utf-8"))
    if not isinstance(data, list) or not data:
        raise ValueError("Geçersiz Zapret2 preset listesi.")
    seen = set()
    for item in data:
        pid = item.get("id", "")
        if not pid or pid == "none" or pid in seen or not item.get("label") or not item.get("args"):
            raise ValueError(f"Geçersiz Zapret2 preset kaydı: {item}")
        seen.add(pid)
    return data


def resolve_under_root(root: Path, rel: str) -> Path:
    resolved_root = root.resolve()
    target = resolved_root / rel.lstrip("/")
    resolved_parent = target.parent.resolve()
    if resolved_parent != resolved_root and resolved_root not in resolved_parent.parents:
        raise ValueError(f"Hedef yol kök dışına çıkıyor: {rel}")
    return target


def apply_preset(root: Path, preset_id: str, presets_file: Path | None = None) -> dict | None:
    root = root.resolve()
    if presets_file is None:
        in_root = root / "etc/zapret2/presets.json"
        presets_file = in_root if in_root.is_file() else DEFAULT_PRESETS_FILE

    presets = {item["id"]: item for item in load_presets(presets_file)}
    selected = None
    if preset_id != "none":
        if preset_id not in presets:
            raise ValueError(f"Bilinmeyen Zapret2 preseti: {preset_id}")
        selected = presets[preset_id]

    conf_path = resolve_under_root(root, "etc/zapret2/noxos.conf")
    conf_path.parent.mkdir(parents=True, exist_ok=True)
    if selected is None:
        content = (
            "# NoxOS Zapret2 yapılandırması\n"
            "ZAPRET2_ENABLED=0\n"
            "ZAPRET2_PRESET=none\n"
            'ZAPRET2_LABEL="Devre Dışı"\n'
            'ZAPRET2_ARGS=""\n'
            "ZAPRET2_QNUM=200\n"
        )
    else:
        content = (
            "# NoxOS Zapret2 yapılandırması\n"
            "ZAPRET2_ENABLED=1\n"
            f"ZAPRET2_PRESET={shlex.quote(selected['id'])}\n"
            f"ZAPRET2_LABEL={shlex.quote(selected['label'])}\n"
            f"ZAPRET2_ARGS={shlex.quote(selected['args'])}\n"
            "ZAPRET2_QNUM=200\n"
        )
    conf_path.write_text(content, encoding="utf-8")
    os.chmod(conf_path, 0o644)

    wants_dir = resolve_under_root(root, "etc/systemd/system/multi-user.target.wants")
    wants_dir.mkdir(parents=True, exist_ok=True)
    unit_link = wants_dir / "zapret2.service"
    if selected is None:
        unit_link.unlink(missing_ok=True)
    else:
        unit_link.unlink(missing_ok=True)
        os.symlink("/etc/systemd/system/zapret2.service", unit_link)
    return selected


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("/"))
    parser.add_argument("--preset", required=True, help="Preset kimliği veya 'none'")
    parser.add_argument("--presets-file", type=Path)
    args = parser.parse_args(argv)
    try:
        selected = apply_preset(args.root, args.preset, args.presets_file)
    except (OSError, ValueError) as error:
        print(f"[HATA] Zapret2 preseti uygulanamadı: {error}", file=sys.stderr)
        return 1
    if selected is None:
        print("Zapret2 devre dışı bırakıldı.")
    else:
        print(f"Zapret2 preseti uygulandı: {selected['label']} ({selected['id']})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
