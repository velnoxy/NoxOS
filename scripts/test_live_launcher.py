import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


SH = shutil.which("sh")
SCRIPT = str(Path(__file__).resolve().parents[1] / "configs/live/noxos-launch-installer.sh")


@unittest.skipUnless(SH, "POSIX sh is required for live launcher tests")
class LiveLauncherTests(unittest.TestCase):
    def make_executable(self, directory: Path, name: str, body: str):
        target = directory / name
        target.write_text("#!/bin/sh\n" + body + "\n", encoding="utf-8")
        target.chmod(0o755)
        return target

    def test_refuses_non_live_session(self):
        with tempfile.TemporaryDirectory() as tmp:
            mode_file = Path(tmp) / "session-mode"
            mode_file.write_text("mode=installed\n", encoding="utf-8")
            env = {
                **os.environ,
                "NOXOS_SESSION_MODE_FILE": str(mode_file),
                "XDG_RUNTIME_DIR": tmp,
            }
            res = subprocess.run([SH, SCRIPT], env=env, capture_output=True, text=True)
            self.assertEqual(res.returncode, 1)
            self.assertIn("yalnızca canlı oturumda", res.stderr)

    def test_autostart_runs_once_and_manual_click_focuses_or_relaunches(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            mode_file = root / "session-mode"
            mode_file.write_text("mode=live\n", encoding="utf-8")
            bins = root / "bin"
            bins.mkdir()
            log = root / "launch.log"

            self.make_executable(bins, "calamares", f'printf "calamares\\n" >> "{log}"')
            self.make_executable(bins, "pkexec", 'shift 0; exec "$@"')
            self.make_executable(bins, "pgrep", "exit 1")
            self.make_executable(bins, "hyprctl", f'printf "hyprctl:%s\\n" "$*" >> "{log}"')

            env = {
                **os.environ,
                "NOXOS_SESSION_MODE_FILE": str(mode_file),
                "NOXOS_INSTALLER_BIN": "calamares",
                "XDG_RUNTIME_DIR": str(root / "run"),
                "PATH": f"{bins}:/usr/bin:/bin",
            }
            first = subprocess.run([SH, SCRIPT, "--autostart"], env=env, capture_output=True, text=True)
            self.assertEqual(first.returncode, 0, first.stderr)
            second = subprocess.run([SH, SCRIPT, "--autostart"], env=env, capture_output=True, text=True)
            self.assertEqual(second.returncode, 0)
            self.assertEqual(log.read_text(encoding="utf-8").splitlines(), ["calamares"])

            # Kullanıcı pencereyi kapattıktan sonra masaüstü kısayoluyla elle açma çalışır
            manual = subprocess.run([SH, SCRIPT], env=env, capture_output=True, text=True)
            self.assertEqual(manual.returncode, 0)
            self.assertEqual(log.read_text(encoding="utf-8").splitlines(), ["calamares", "calamares"])

            # Kurucu hâlâ açıksa yeniden başlatmak yerine pencereye odaklanır
            self.make_executable(bins, "pgrep", "exit 0")
            focus = subprocess.run([SH, SCRIPT], env=env, capture_output=True, text=True)
            self.assertEqual(focus.returncode, 0)
            self.assertIn("hyprctl:dispatch focuswindow class:io.calamares.calamares", log.read_text(encoding="utf-8"))

    def test_autostart_skips_in_rescue_mode(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            mode_file = root / "session-mode"
            mode_file.write_text("mode=live\n", encoding="utf-8")
            boot_mode = root / "boot-mode"
            boot_mode.write_text("rescue\n", encoding="utf-8")
            bins = root / "bin"
            bins.mkdir()
            log = root / "launch.log"
            self.make_executable(bins, "calamares", f'printf "calamares\\n" >> "{log}"')
            env = {
                **os.environ,
                "NOXOS_SESSION_MODE_FILE": str(mode_file),
                "NOXOS_BOOT_MODE_FILE": str(boot_mode),
                "NOXOS_INSTALLER_BIN": "calamares",
                "XDG_RUNTIME_DIR": str(root / "run"),
                "PATH": f"{bins}:/usr/bin:/bin",
            }
            res = subprocess.run([SH, SCRIPT, "--autostart"], env=env, capture_output=True, text=True)
            self.assertEqual(res.returncode, 0, res.stderr)
            self.assertFalse(log.exists())


if __name__ == "__main__":
    unittest.main()
