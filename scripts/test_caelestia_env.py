import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


SH = shutil.which("sh")
SCRIPT = str(Path(__file__).resolve().parents[1] / "configs/caelestia/caelestia-env.sh")


@unittest.skipUnless(SH, "POSIX sh is required for caelestia-env tests")
class CaelestiaEnvTests(unittest.TestCase):
    def make_executable(self, directory: Path, name: str, body: str):
        target = directory / name
        target.write_text("#!/bin/sh\n" + body + "\n", encoding="utf-8")
        target.chmod(0o755)
        return target

    def test_init_copies_default_wallpaper_and_persists_selection(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            home = root / "home"
            home.mkdir()
            bins = root / "bin"
            bins.mkdir()
            log = root / "calls.log"
            default_wp = root / "default.png"
            default_wp.write_bytes(b"PNGDATA")

            self.make_executable(bins, "swww", f'printf "swww:%s\\n" "$*" >> "{log}"')
            self.make_executable(bins, "matugen", f'printf "matugen:%s\\n" "$*" >> "{log}"')

            env = {
                **os.environ,
                "HOME": str(home),
                "XDG_STATE_HOME": str(root / "state"),
                "NOXOS_DEFAULT_WALLPAPER": str(default_wp),
                "PATH": f"{bins}:/usr/bin:/bin",
            }
            result = subprocess.run([SH, SCRIPT, "init"], env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

            copied = home / "Pictures/Wallpapers/default.png"
            self.assertTrue(copied.is_file())
            state_file = root / "state/noxos/current-wallpaper"
            self.assertEqual(state_file.read_text(encoding="utf-8").strip(), str(copied))
            calls = log.read_text(encoding="utf-8")
            self.assertIn("swww:query", calls)
            self.assertIn(f"swww:img {copied}", calls)
            self.assertIn(f"matugen:image {copied} -m dark", calls)

    def test_missing_tools_fail_with_nonzero_exit(self):
        with tempfile.TemporaryDirectory() as tmp:
            env = {
                "HOME": tmp,
                "XDG_STATE_HOME": tmp,
                "PATH": "/nonexistent",
            }
            clip = subprocess.run([SH, SCRIPT, "clipboard"], env=env, capture_output=True, text=True)
            self.assertEqual(clip.returncode, 127)
            power = subprocess.run([SH, SCRIPT, "power"], env=env, capture_output=True, text=True)
            self.assertEqual(power.returncode, 127)
            missing_arg = subprocess.run([SH, SCRIPT, "set-wallpaper"], env=env, capture_output=True, text=True)
            self.assertEqual(missing_arg.returncode, 1)


if __name__ == "__main__":
    unittest.main()
