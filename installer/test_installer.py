"""NoxOS kurucu önizleme ve karşılama sihirbazı birim testleri."""

import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch


def load_module(name: str, filename: str):
    path = Path(__file__).resolve().parent / filename
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


installer = load_module("noxos_installer", "noxos-installer.py")
welcome = load_module("noxos_welcome", "noxos-welcome.py")


class InstallerPreviewTests(unittest.TestCase):
    def sample_payload(self, target_serial="SN-TARGET-01"):
        return {
            "blockdevices": [
                {
                    "name": "/dev/vda",
                    "type": "disk",
                    "size": "20G",
                    "model": "LIVE",
                    "serial": "SN-LIVE-00",
                    "ro": False,
                    "mountpoints": [None],
                    "children": [{"type": "part", "mountpoints": ["/run/noxos/live/media"]}],
                },
                {
                    "name": "/dev/vdb",
                    "type": "disk",
                    "size": "40G",
                    "model": "TARGET",
                    "serial": target_serial,
                    "ro": False,
                    "mountpoints": [None],
                    "children": [],
                },
                {
                    "name": "/dev/vdc",
                    "type": "disk",
                    "size": "16G",
                    "model": "READONLY",
                    "serial": "SN-RO-02",
                    "ro": True,
                    "mountpoints": [None],
                    "children": [],
                },
            ]
        }

    def test_preview_filters_mounted_and_readonly_disks(self):
        lsblk = subprocess.CompletedProcess([], 0, stdout=json.dumps(self.sample_payload()))
        with (
            patch.object(installer.subprocess, "run", return_value=lsblk),
            patch("builtins.input", side_effect=["1", "/dev/vdb", "nox", "h", "e", "1", "/dev/vdb"]),
            contextlib.redirect_stdout(io.StringIO()) as stdout,
        ):
            code = installer.run_preview(json_plan=True)
        output = stdout.getvalue()
        self.assertEqual(code, 0)
        self.assertIn("/dev/vdb", output)
        self.assertIn("SN-TARGET-01", output)
        self.assertIn("Turk Telekom", output)
        self.assertIn('"preset": "turk-telekom"', output)
        self.assertNotIn("/dev/vda", output)
        self.assertNotIn("/dev/vdc", output)
        self.assertIn("Önizleme planı doğrulandı", output)

    def test_preview_rejects_changed_hardware_identity(self):
        first = subprocess.CompletedProcess([], 0, stdout=json.dumps(self.sample_payload("SN-TARGET-01")))
        second = subprocess.CompletedProcess([], 0, stdout=json.dumps(self.sample_payload("SN-CHANGED-99")))
        with (
            patch.object(installer.subprocess, "run", side_effect=[first, second]),
            patch("builtins.input", side_effect=["1", "/dev/vdb", "nox", "h", "e", "0", "/dev/vdb"]),
            contextlib.redirect_stdout(io.StringIO()),
            contextlib.redirect_stderr(io.StringIO()) as stderr,
        ):
            code = installer.run_preview()
        self.assertEqual(code, 1)
        self.assertIn("donanım kimliği değişti", stderr.getvalue())

    def test_zapret2_presets_cover_all_profiles_and_reject_invalid(self):
        presets = installer.load_zapret2_presets()
        self.assertEqual(len(presets), 16)
        self.assertEqual(presets[0]["label"], "Turk Telekom")
        self.assertEqual(presets[-1]["label"], "Alternatif 8")
        with patch("builtins.input", return_value="99"), contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(ValueError):
                installer.choose_zapret2_preset(presets)

    def test_mounted_disk_and_invalid_username_are_rejected(self):
        lsblk = subprocess.CompletedProcess([], 0, stdout=json.dumps(self.sample_payload()))
        with (
            patch.object(installer.subprocess, "run", return_value=lsblk),
            patch("builtins.input", return_value="/dev/vda"),
            contextlib.redirect_stdout(io.StringIO()),
        ):
            with self.assertRaises(ValueError):
                installer.get_disk_target()
        for invalid in ("root", "Bad User", "1abc"):
            with patch("builtins.input", return_value=invalid), contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(ValueError):
                    installer.get_username()


class WelcomeWizardTests(unittest.TestCase):
    def test_missing_tools_do_not_raise(self):
        with patch.object(welcome.shutil, "which", return_value=None), contextlib.redirect_stderr(io.StringIO()) as err:
            self.assertEqual(welcome.run_system_upgrade(), 127)
            self.assertFalse(welcome.check_flathub_ready())
            self.assertEqual(welcome.launch_discover(), 127)
        self.assertIn("dnf5", err.getvalue())
        self.assertIn("flatpak", err.getvalue())
        self.assertIn("plasma-discover", err.getvalue())

    def test_offline_or_failed_flatpak_install_returns_nonzero(self):
        remotes = subprocess.CompletedProcess([], 0, stdout="flathub\n")
        install_fail = subprocess.CompletedProcess([], 1)
        with (
            patch.object(welcome.shutil, "which", return_value="/usr/bin/flatpak"),
            patch.object(welcome.subprocess, "run", side_effect=[remotes, install_fail]),
            patch("builtins.input", return_value="1"),
            contextlib.redirect_stdout(io.StringIO()),
            contextlib.redirect_stderr(io.StringIO()) as err,
        ):
            code = welcome.install_popular_apps()
        self.assertEqual(code, 1)
        self.assertIn("com.valvesoftware.Steam", err.getvalue())

    def test_autostart_respects_dismissed_marker(self):
        with tempfile.TemporaryDirectory() as tmp:
            state_dir = Path(tmp)
            marker = welcome.get_welcome_marker(state_dir)
            self.assertTrue(welcome.mark_welcome_done(marker))
            self.assertTrue(marker.is_file())
            self.assertEqual(welcome.main(["--autostart", "--state-dir", tmp]), 0)

    def test_profile_detection_and_caelestia_missing_script(self):
        with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": "KDE", "XDG_SESSION_DESKTOP": "plasma"}):
            self.assertEqual(welcome.detect_profile(), "plasma")
        with contextlib.redirect_stderr(io.StringIO()) as err:
            code = welcome.change_wallpaper("caelestia", Path("/nonexistent/caelestia-env.sh"))
        self.assertEqual(code, 1)
        self.assertIn("bulunamadı", err.getvalue())


if __name__ == "__main__":
    unittest.main()
