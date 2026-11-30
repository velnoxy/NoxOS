import contextlib
import importlib.util
import io
import subprocess
from pathlib import Path
import unittest
from unittest.mock import patch


_SPEC = importlib.util.spec_from_file_location("nox_cli", Path(__file__).with_name("nox.py"))
nox = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(nox)


class NoxCliTests(unittest.TestCase):
    def test_install_and_remove_build_dnf5_commands_with_elevation(self):
        with (
            patch.object(nox.shutil, "which", side_effect=lambda t: f"/usr/bin/{t}" if t in ("dnf5", "sudo") else None),
            patch.object(nox.os, "geteuid", return_value=1000, create=True),
        ):
            self.assertEqual(nox.build_dnf_command("install", ["kitty", "firefox"]), ["sudo", "dnf5", "install", "kitty", "firefox"])
            self.assertEqual(nox.build_dnf_command("remove", ["firefox"]), ["sudo", "dnf5", "remove", "firefox"])
            self.assertEqual(
                nox.build_dnf_command("update", [], installroot="/mnt/target"),
                ["sudo", "dnf5", "upgrade", "--refresh", "--installroot=/mnt/target"],
            )

    def test_read_only_commands_do_not_require_sudo(self):
        with (
            patch.object(nox.shutil, "which", side_effect=lambda t: "/usr/bin/dnf5" if t == "dnf5" else None),
            patch.object(nox.os, "geteuid", return_value=1000, create=True),
        ):
            self.assertEqual(nox.build_dnf_command("search", ["hyprland"]), ["dnf5", "search", "hyprland"])
            self.assertEqual(nox.build_dnf_command("info", ["systemd"]), ["dnf5", "info", "systemd"])
            self.assertEqual(nox.build_dnf_command("list", []), ["dnf5", "list", "--installed"])

    def test_missing_dnf5_returns_127(self):
        with patch.object(nox.shutil, "which", return_value=None), contextlib.redirect_stderr(io.StringIO()) as err:
            code = nox.main(["install", "kitty"])
        self.assertEqual(code, 127)
        self.assertIn("dnf5", err.getvalue())

    def test_main_dispatches_to_subprocess(self):
        done = subprocess.CompletedProcess([], 0)
        with (
            patch.object(nox.shutil, "which", side_effect=lambda t: f"/usr/bin/{t}" if t in ("dnf5", "pkexec") else None),
            patch.object(nox.os, "geteuid", return_value=1000, create=True),
            patch.object(nox.subprocess, "run", return_value=done) as run,
        ):
            code = nox.main(["install", "vim"])
        self.assertEqual(code, 0)
        run.assert_called_once_with(["pkexec", "dnf5", "install", "vim"], check=False)


if __name__ == "__main__":
    unittest.main()
