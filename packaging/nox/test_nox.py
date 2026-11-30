import contextlib
import importlib.util
import io
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch


_SPEC = importlib.util.spec_from_file_location("nox_cli", Path(__file__).with_name("nox.py"))
nox = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(nox)
universal = nox.universal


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

    def test_parse_deb_control_normalizes_version_and_escapes_macros(self):
        raw = (
            "Package: visual-code+\n"
            "Version: 1:1.95.0~rc1-2ubuntu1\n"
            "Architecture: amd64\n"
            "Description: Fast 100% editor\n"
            " Extra line with %macro risk\n"
        )
        meta = universal.parse_deb_control(raw)
        self.assertEqual(meta.name, "visual-codeplus")
        self.assertEqual(meta.version, "1.95.0~rc1")
        self.assertEqual(meta.release, "2ubuntu1.noxdeb")
        self.assertEqual(meta.arch, "x86_64")
        self.assertIn("100%%", meta.summary)
        self.assertIn("%%macro", meta.description)

    def test_deb_install_converts_and_runs_dnf5(self):
        with tempfile.TemporaryDirectory() as tmp:
            deb = Path(tmp) / "sample.deb"
            deb.write_bytes(b"deb")
            fake_rpm = Path(tmp) / "sample-1.0-1.noxdeb.x86_64.rpm"
            done = subprocess.CompletedProcess([], 0)
            with (
                patch.object(universal, "convert_deb_to_rpm", return_value=fake_rpm) as convert,
                patch.object(nox.shutil, "which", side_effect=lambda t: f"/usr/bin/{t}" if t in ("dnf5", "sudo") else None),
                patch.object(nox.os, "geteuid", return_value=1000, create=True),
                patch.object(nox.subprocess, "run", return_value=done) as run,
            ):
                code = nox.main(["install", str(deb)])
            self.assertEqual(code, 0)
            convert.assert_called_once()
            run.assert_called_once_with(["sudo", "dnf5", "install", str(fake_rpm)], check=False)

    def test_deb_sandbox_install_uses_debian_distrobox(self):
        with tempfile.TemporaryDirectory() as tmp:
            deb = Path(tmp) / "legacy.deb"
            deb.write_bytes(b"deb")
            calls = []

            def fake_run(cmd, check=False, capture_output=False, text=False):
                calls.append(cmd)
                if cmd[:2] == ["distrobox", "list"]:
                    return subprocess.CompletedProcess(cmd, 0, stdout="ID | NAME | STATUS | IMAGE\nabc | noxos-debian | Up | debian:stable\n")
                return subprocess.CompletedProcess(cmd, 0)

            with (
                patch.object(universal.shutil, "which", side_effect=lambda t: f"/usr/bin/{t}" if t in ("podman", "distrobox") else None),
                patch.object(universal.subprocess, "run", side_effect=fake_run),
            ):
                code = nox.main(["install", "--sandbox", str(deb)])
            self.assertEqual(code, 0)
            self.assertEqual(calls[-1][:4], ["distrobox", "enter", "noxos-debian", "--"])
            self.assertIn(str(deb.resolve()), calls[-1])

    def test_aur_install_creates_arch_container_and_rejects_bad_name(self):
        calls = []

        def fake_run(cmd, check=False, capture_output=False, text=False):
            calls.append(cmd)
            if cmd[:2] == ["distrobox", "list"]:
                return subprocess.CompletedProcess(cmd, 0, stdout="ID | NAME | STATUS | IMAGE\n")
            return subprocess.CompletedProcess(cmd, 0)

        with (
            patch.object(universal.shutil, "which", side_effect=lambda t: f"/usr/bin/{t}" if t in ("podman", "distrobox") else None),
            patch.object(universal.subprocess, "run", side_effect=fake_run),
        ):
            code = nox.main(["install", "aur:visual-studio-code-bin"])
            self.assertEqual(code, 0)
            self.assertTrue(any(c[:4] == ["distrobox", "create", "--name", "noxos-arch"] for c in calls))
            self.assertEqual(calls[-1][:4], ["distrobox", "enter", "noxos-arch", "--"])
            self.assertEqual(calls[-1][-1], "visual-studio-code-bin")

            with contextlib.redirect_stderr(io.StringIO()):
                bad_code = nox.main(["install", "aur:--bad;pkg"])
            self.assertEqual(bad_code, 1)

    def test_flatpak_and_appimage_lifecycle(self):
        done = subprocess.CompletedProcess([], 0)
        with (
            patch.object(universal.shutil, "which", side_effect=lambda t: "/usr/bin/flatpak" if t == "flatpak" else None),
            patch.object(universal.subprocess, "run", return_value=done) as run,
        ):
            code = nox.main(["install", "flatpak:com.valvesoftware.Steam"])
        self.assertEqual(code, 0)
        run.assert_called_once_with(["flatpak", "install", "-y", "flathub", "com.valvesoftware.Steam"], check=False)

        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "home"
            src = Path(tmp) / "Obsidian-1.7.AppImage"
            src.write_bytes(b"#!/bin/sh\necho ok\n")
            with patch.object(Path, "home", return_value=home):
                self.assertEqual(nox.main(["install", str(src)]), 0)
                out = io.StringIO()
                with contextlib.redirect_stdout(out):
                    self.assertEqual(nox.main(["list", "--appimage"]), 0)
                self.assertIn("obsidian-1.7", out.getvalue())
                self.assertTrue((home / ".local/bin/obsidian-1.7").is_symlink())
                self.assertTrue((home / ".local/share/applications/noxos-appimage-obsidian-1.7.desktop").is_file())
                self.assertEqual(nox.main(["remove", "appimage:obsidian-1.7"]), 0)
                self.assertFalse((home / ".local/bin/obsidian-1.7").exists())

    def test_convert_deb_to_rpm_builds_payload_and_rejects_traversal(self):
        with tempfile.TemporaryDirectory() as tmp:
            deb = Path(tmp) / "demo.deb"
            deb.write_bytes(b"fake")
            out_dir = Path(tmp) / "out"

            def fake_run(cmd, cwd=None, check=False, capture_output=False, text=False):
                if cmd[:2] == ["ar", "-t"]:
                    return subprocess.CompletedProcess(cmd, 0, stdout="debian-binary\ncontrol.tar.gz\ndata.tar.zst\n")
                if cmd[:2] == ["ar", "x"]:
                    Path(cwd, "control.tar.gz").write_bytes(b"c")
                    Path(cwd, "data.tar.zst").write_bytes(b"d")
                    return subprocess.CompletedProcess(cmd, 0)
                if cmd[:2] == ["tar", "-tf"]:
                    if str(cmd[2]).endswith("control.tar.gz"):
                        return subprocess.CompletedProcess(cmd, 0, stdout="./control\n")
                    return subprocess.CompletedProcess(cmd, 0, stdout="./\n./usr/\n./usr/bin/\n./usr/bin/demo\n")
                if cmd[:2] == ["tar", "-xf"]:
                    dest = Path(cmd[4])
                    if str(cmd[2]).endswith("control.tar.gz"):
                        (dest / "control").write_text("Package: demo\nVersion: 1.2-3\nArchitecture: amd64\nDescription: Demo\n", encoding="utf-8")
                    else:
                        (dest / "usr/bin").mkdir(parents=True, exist_ok=True)
                        (dest / "usr/bin/demo").write_text("ok", encoding="utf-8")
                    return subprocess.CompletedProcess(cmd, 0)
                if cmd[0] == "rpmbuild":
                    topdir = Path(cmd[3].removeprefix("_topdir "))
                    rpm_out = topdir / "RPMS/x86_64/demo-1.2-3.noxdeb.x86_64.rpm"
                    rpm_out.parent.mkdir(parents=True, exist_ok=True)
                    rpm_out.write_bytes(b"rpm")
                    return subprocess.CompletedProcess(cmd, 0)
                raise AssertionError(f"Unexpected cmd: {cmd}")

            with (
                patch.object(universal.shutil, "which", side_effect=lambda t: f"/usr/bin/{t}" if t in ("ar", "tar", "rpmbuild") else None),
                patch.object(universal.subprocess, "run", side_effect=fake_run),
            ):
                rpm = universal.convert_deb_to_rpm(deb, out_dir)
            self.assertTrue(rpm.is_file())
            self.assertEqual(rpm.name, "demo-1.2-3.noxdeb.x86_64.rpm")

            bad_tar = subprocess.CompletedProcess([], 0, stdout="./../etc/shadow\n")
            with patch.object(universal.subprocess, "run", return_value=bad_tar):
                with self.assertRaises(ValueError):
                    universal._safe_tar_members(Path(tmp) / "evil.tar")


if __name__ == "__main__":
    unittest.main()
