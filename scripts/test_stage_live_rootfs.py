import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path


BASH = shutil.which("bash")
ROOT_UID = os.geteuid() == 0 if hasattr(os, "geteuid") else False
STAGE_SCRIPT = str(Path(__file__).with_name("07-stage-live-rootfs.sh").resolve())
CONFIG_SCRIPT = str(Path(__file__).with_name("08-install-configs.sh").resolve())


@unittest.skipUnless(BASH and ROOT_UID, "Linux root and Bash are required for rootfs staging tests")
class StageLiveRootfsTests(unittest.TestCase):
    def write_file(self, base: Path, rel: str, content: str = "", mode: int | None = None):
        target = base / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content, encoding="utf-8")
        if mode is not None:
            target.chmod(mode)
        return target

    def test_stage_excludes_build_artifacts_and_applies_live_configs(self):
        with tempfile.TemporaryDirectory(prefix="noxos-stage-test-") as tmp:
            base = Path(tmp)
            build_root = base / "build"
            live_root = base / "live"
            for directory in ("dev", "proc", "sys", "run", "usr/sbin", "var/lib/dbus", "etc/systemd/system"):
                (build_root / directory).mkdir(parents=True, exist_ok=True)

            self.write_file(build_root, ".noxos-build-root", "1000\n")
            self.write_file(build_root, "usr/lib/systemd/systemd", "#!/bin/sh\n", 0o755)
            self.write_file(
                build_root,
                "etc/passwd",
                "root:x:0:0:root:/root:/bin/bash\ntester:x:101:101::/home/tester:/bin/bash\n",
            )
            self.write_file(build_root, "etc/group", "root:x:0:\ntester:x:101:\n")
            self.write_file(build_root, "etc/shadow", "root:secret:1::::::\ntester:!:1::::::\n", 0o600)
            self.write_file(build_root, "etc/gshadow", "root:::\ntester:!::\n", 0o600)

            for excluded in (
                "sources/.toolchain/lock",
                "sources/.temporary-tools/lock",
                "sources/.final-system/verified",
                "tools/cross-gcc",
                "root/.bash_history",
                "home/tester/.bashrc",
                "var/log/build.log",
                "etc/ssh/ssh_host_ed25519_key",
                "etc/machine-id",
                "var/lib/dbus/machine-id",
            ):
                self.write_file(build_root, excluded, "sentinel\n")

            staged = subprocess.run([BASH, STAGE_SCRIPT, str(build_root), str(live_root)], capture_output=True, text=True)
            self.assertEqual(staged.returncode, 0, staged.stdout + staged.stderr)

            configured = subprocess.run(
                [BASH, CONFIG_SCRIPT, str(live_root), "--profile", "caelestia", "--live"],
                capture_output=True,
                text=True,
            )
            self.assertEqual(configured.returncode, 0, configured.stdout + configured.stderr)

            for absent in (
                "sources",
                "tools",
                ".noxos-build-root",
                "root/.bash_history",
                "home/tester",
                "var/log/build.log",
                "etc/ssh/ssh_host_ed25519_key",
                "var/lib/dbus/machine-id",
            ):
                self.assertFalse((live_root / absent).exists(), absent)

            self.assertEqual((live_root / "etc/machine-id").read_bytes(), b"")
            self.assertEqual((live_root / "etc/shadow").read_text(encoding="utf-8"), "root:!:1::::::\n")
            self.assertNotIn("tester:", (live_root / "etc/passwd").read_text(encoding="utf-8"))
            self.assertEqual(os.readlink(live_root / "usr/sbin/init"), "../lib/systemd/systemd")
            self.assertEqual(os.readlink(live_root / "etc/os-release"), "../usr/lib/os-release")
            self.assertIn("LANG=tr_TR.UTF-8", (live_root / "etc/locale.conf").read_text(encoding="utf-8"))
            self.assertIn("mode=live", (live_root / "etc/noxos/session-mode").read_text(encoding="utf-8"))
            self.assertTrue((live_root / "etc/skel/.config/hypr/hyprland.conf").is_file())


if __name__ == "__main__":
    unittest.main()
