from pathlib import Path
import importlib.util
import os
import tempfile
import time
import unittest

_SPEC = importlib.util.spec_from_file_location(
    "generate_bootstrap_specs", Path(__file__).with_name("generate_bootstrap_specs.py")
)
_MODULE = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(_MODULE)
generate = _MODULE.generate
rpm_files_entry = _MODULE.rpm_files_entry
parse_version = _MODULE.parse_version


def _write(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _done(path: Path, when: float) -> None:
    _write(path, "")
    os.utime(path, (when, when))


class GenerateBootstrapSpecsTests(unittest.TestCase):
    def test_files_entry_escapes_globs_macros_and_marks_config(self):
        self.assertEqual(rpm_files_entry("/usr/bin/["), '"/usr/bin/["')
        self.assertEqual(rpm_files_entry("/usr/share/x%y"), '"/usr/share/x%%y"')
        self.assertEqual(rpm_files_entry("/etc/pam.d/su"), '%config(noreplace) "/etc/pam.d/su"')

    def test_parse_version_handles_tag_archives(self):
        self.assertEqual(parse_version("rpm-4.19.1.1.tar.gz"), "4.19.1.1")
        self.assertEqual(parse_version("libostree-2026.7.tar.xz"), "2026.7")
        self.assertEqual(parse_version("upower-v1.90.9.tar.gz"), "1.90.9")
        self.assertEqual(parse_version("dnf5-5.4.9.0.tar.gz"), "5.4.9.0")
        self.assertEqual(parse_version("Linux-PAM-1.7.1.tar.xz"), "1.7.1")
        self.assertEqual(parse_version("XML-Parser-2.47.tar.gz"), "2.47")
        self.assertEqual(parse_version("ncurses-6.5-20250809.tgz"), "6.5.20250809")
        self.assertEqual(parse_version("LVM2.2.03.32.tgz"), "2.2.03.32")

    def test_rebuild_stage_merges_into_base_package_and_last_writer_owns(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / "root"
            for rel in ("usr/bin/[", "usr/lib/systemd/systemd", "usr/lib/libpam.so.0",
                        "etc/pam.d/su", "etc/passwd", "usr/share/doc/shared"):
                _write(root / rel, "x")
            now = time.time()
            lfs = root / "sources/.final-system"
            _write(lfs / "coreutils.files", "/usr/bin/[\n/usr/share/doc/shared\n")
            _done(lfs / "coreutils.done", now - 300)
            _write(lfs / "systemd.files", "/usr/lib/systemd/systemd\n/etc/passwd\n")
            _done(lfs / "systemd.done", now - 200)
            p5 = root / "sources/.phase5"
            _write(p5 / "files/linux-pam.files", "/usr/lib/libpam.so.0\n/usr/share/doc/shared\n")
            _done(p5 / "linux-pam.done", now - 100)
            _write(p5 / "files/systemd-pam.files", "/usr/lib/systemd/systemd\n/usr/lib/missing-now\n")
            _done(p5 / "systemd-pam.done", now - 50)
            _write(p5 / "files/pam-config.files", "/etc/pam.d/su\n")
            _done(p5 / "pam-config.done", now - 10)

            out = Path(tmp) / "specs"
            result = generate(root, out)

            names = {item["name"] for item in result["items"]}
            self.assertEqual(names, {"coreutils", "systemd", "linux-pam", "noxos-pam-config"})
            systemd = (out / "systemd.spec").read_text(encoding="utf-8")
            self.assertIn('"/usr/lib/systemd/systemd"', systemd)
            self.assertNotIn("missing-now", systemd)  # diskte olmayan dosya alınmaz
            self.assertNotIn("/etc/passwd", systemd)  # hesap dosyaları hariç
            self.assertIn("systemd-pam", systemd)  # açıklamada kaynak aşama
            self.assertIn("AutoProv:       yes", systemd)
            coreutils = (out / "coreutils.spec").read_text(encoding="utf-8")
            self.assertIn('"/usr/bin/["', coreutils)
            self.assertNotIn("/usr/share/doc/shared", coreutils)  # son yazan linux-pam
            self.assertIn("usr/share/doc/shared", (out / "linux-pam.list").read_text(encoding="utf-8"))
            self.assertIn('%config(noreplace) "/etc/pam.d/su"',
                          (out / "noxos-pam-config.spec").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
