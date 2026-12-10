#!/usr/bin/env python3
"""Bootstrap RPM'lerinden imzasız yerel depo düzeni üretir (core / desktop).

Faz 7 aşamalarından gelen paketler `desktop`, diğerleri `core` olur. İmzalama ve R2 yüklemesi
yayın hattında (publish-repo.yml / yönetici anahtarı) yapılır; bu betik yalnızca düzeni ve
`repodata` dizinlerini hazırlar.

Kullanım: export_bootstrap_repo.py RPM_DİZİNİ AŞAMA7_DİZİNİ ÇIKTI_DİZİNİ
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from generate_bootstrap_specs import RENAMES  # noqa: E402

NAME_RE = re.compile(r"^(?P<name>.+)-[^-]+-[^-]+\.noxos\.bootstrap\.[^.]+\.rpm$")


def phase7_names(phase7_dir: Path) -> set[str]:
    return {RENAMES.get(p.stem, p.stem) for p in phase7_dir.glob("*.done")}


def classify(rpm_name: str, desktop: set[str]) -> str:
    match = NAME_RE.match(rpm_name)
    name = match["name"] if match else rpm_name
    return "desktop" if name in desktop else "core"


def export(rpm_dir: Path, phase7_dir: Path, out: Path, channel: str = "rolling/x86_64") -> dict[str, int]:
    desktop = phase7_names(phase7_dir)
    counts = {"core": 0, "desktop": 0, "apps": 0}
    for section in counts:
        (out / channel / section / "Packages").mkdir(parents=True, exist_ok=True)
    for rpm in sorted(rpm_dir.glob("*.rpm")):
        section = classify(rpm.name, desktop)
        shutil.copy2(rpm, out / channel / section / "Packages" / rpm.name)
        counts[section] += 1
    for section in counts:
        if shutil.which("createrepo_c"):
            subprocess.run(["createrepo_c", "--quiet", str(out / channel / section)], check=True)
    return counts


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    print(export(Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])))
