import os
import shutil
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path


BASH = shutil.which("bash")
SCRIPT = str(Path(__file__).with_name("08-install-configs.sh").resolve())
# Git Bash on Windows cannot create the dangling absolute symlinks the script uses
# (for example /etc/resolv.conf); those tests run on Linux, WSL and CI.
NO_POSIX_SYMLINKS = os.name == "nt"


@unittest.skipUnless(BASH, "Bash is required for config deployment tests")
class InstallConfigsTests(unittest.TestCase):
    def run_script(self, *args):
        return subprocess.run(
            [BASH, SCRIPT, *args],
            capture_output=True,
            text=True,
            encoding="utf-8",
        )

    def test_rejects_root_and_unknown_profile(self):
        self.assertNotEqual(self.run_script("/").returncode, 0)
        with tempfile.TemporaryDirectory() as tmp:
            bad = self.run_script(tmp, "--profile", "gnome")
            self.assertNotEqual(bad.returncode, 0)
            self.assertIn("Bilinmeyen", bad.stderr)

    @unittest.skipIf(NO_POSIX_SYMLINKS, "needs POSIX symlinks (Linux, WSL or CI)")
    def test_caelestia_installs_hyprland_and_skips_nvidia_by_default(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            result = self.run_script(tmp, "--profile", "caelestia")
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

            self.assertTrue((root / "usr/lib/os-release").is_file())
            self.assertEqual(os.readlink(root / "etc/os-release"), "../usr/lib/os-release")
            self.assertTrue((root / "etc/dnf/dnf.conf").is_file())
            self.assertTrue((root / "etc/pki/rpm-gpg/RPM-GPG-KEY-noxos").is_file())
            self.assertTrue((root / "etc/rpm/macros.noxos").is_file())
            self.assertTrue((root / "etc/locale.conf").is_file())
            self.assertTrue((root / "etc/vconsole.conf").is_file())
            self.assertTrue((root / "etc/xdg/mimeapps.list").is_file())
            self.assertTrue((root / "etc/xdg/fastfetch/noxos.ascii").is_file())
            self.assertTrue((root / "usr/bin/noxos-fastfetch").is_file())
            self.assertTrue((root / "usr/share/noxos/fastfetch/logo-shine.frames").is_file())
            self.assertTrue((root / "etc/skel/.config/starship.toml").is_file())
            self.assertTrue((root / "etc/skel/.config/kitty/kitty.conf").is_file())
            self.assertTrue((root / "etc/skel/.config/kitty/colors.conf").is_file())
            self.assertTrue((root / "etc/skel/.config/hypr/hyprland.lua").is_file())
            self.assertTrue((root / "etc/skel/.config/matugen/config.toml").is_file())
            self.assertTrue((root / "etc/NetworkManager/conf.d/wifi-backend.conf").is_file())

            caelestia_env = root / "etc/caelestia/caelestia-env.sh"
            self.assertTrue(caelestia_env.is_file())
            self.assertEqual(stat.S_IMODE(caelestia_env.stat().st_mode), 0o755)

            flathub_setup = root / "etc/flatpak/flathub.setup.sh"
            self.assertEqual(stat.S_IMODE(flathub_setup.stat().st_mode), 0o755)
            sudoers_rule = root / "etc/sudoers.d/10-wheel"
            self.assertEqual(stat.S_IMODE(sudoers_rule.stat().st_mode), 0o440)
            self.assertTrue((root / "etc/sysctl.d/99-noxos.conf").is_file())
            self.assertTrue((root / "etc/plymouth/plymouthd.conf").is_file())
            self.assertTrue((root / "usr/share/plymouth/themes/noxos/noxos.plymouth").is_file())
            self.assertTrue((root / "usr/share/plymouth/themes/noxos/noxos.script").is_file())
            self.assertTrue((root / "usr/share/plymouth/themes/noxos/logo.png").is_file())
            for name in ("orbit", "needles", "star", "wordmark", "bar-000", "bar-124"):
                self.assertTrue((root / f"usr/share/plymouth/themes/noxos/{name}.png").is_file(), name)
            self.assertTrue((root / "etc/sddm.conf.d/10-noxos-wayland.conf").is_file())
            self.assertTrue((root / "etc/security/limits.d/99-noxos-pipewire.conf").is_file())
            self.assertTrue((root / "etc/systemd/system-preset/80-noxos.preset").is_file())
            self.assertTrue((root / "etc/systemd/resolved.conf.d/dns.conf").is_file())
            self.assertTrue((root / "etc/systemd/system.conf.d/10-timeouts.conf").is_file())
            self.assertTrue((root / "etc/xdg/xdg-desktop-portal/hyprland-portals.conf").is_file())
            self.assertTrue((root / "usr/share/backgrounds/noxos/default.png").is_file())
            self.assertTrue((root / "usr/bin/noxos-welcome").is_file())
            self.assertEqual(stat.S_IMODE((root / "usr/bin/noxos-welcome").stat().st_mode), 0o755)
            self.assertTrue((root / "usr/bin/nox").is_file())
            self.assertEqual(stat.S_IMODE((root / "usr/bin/nox").stat().st_mode), 0o755)
            self.assertTrue((root / "usr/libexec/noxos/universal.py").is_file())
            self.assertTrue((root / "etc/containers/registries.conf").is_file())
            self.assertTrue((root / "etc/containers/policy.json").is_file())
            self.assertEqual((root / "etc/hostname").read_text(encoding="utf-8").strip(), "noxos")
            self.assertIn("127.0.0.1 localhost noxos", (root / "etc/hosts").read_text(encoding="utf-8"))
            self.assertEqual(os.readlink(root / "etc/resolv.conf"), "/run/systemd/resolve/stub-resolv.conf")
            self.assertTrue((root / "etc/systemd/network/20-wired.network").is_file())
            self.assertTrue((root / "usr/libexec/noxos-zram-setup").is_file())
            self.assertTrue((root / "etc/systemd/system/noxos-zram.service").is_file())
            self.assertTrue((root / "usr/share/applications/noxos-welcome.desktop").is_file())
            self.assertTrue((root / "etc/xdg/autostart/noxos-welcome.desktop").is_file())

            self.assertFalse((root / "etc/modprobe.d/nvidia.conf").exists())
            self.assertFalse((root / "etc/modules-load.d/nvidia.conf").exists())
            self.assertFalse((root / "etc/environment.d/nvidia-wayland.conf").exists())
            self.assertFalse((root / "etc/systemd/system-preset/85-noxos-nvidia.preset").exists())
            self.assertFalse((root / "etc/noxos/session-mode").exists())
            self.assertFalse((root / "etc/sddm.conf.d/20-live-autologin.conf").exists())
            self.assertFalse((root / "etc/xdg/autostart/noxos-live-installer.desktop").exists())
            self.assertFalse((root / "usr/share/applications/noxos-install.desktop").exists())
            self.assertTrue((root / "etc/zapret2/presets.json").is_file())
            self.assertIn("ZAPRET2_ENABLED=0", (root / "etc/zapret2/noxos.conf").read_text(encoding="utf-8"))
            self.assertFalse((root / "etc/systemd/system/multi-user.target.wants/zapret2.service").exists())

    @unittest.skipIf(NO_POSIX_SYMLINKS, "needs POSIX symlinks (Linux, WSL or CI)")
    def test_zapret2_preset_enables_service_and_writes_args(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            result = self.run_script(tmp, "--profile", "common", "--zapret2-preset", "vodafone")
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            conf = (root / "etc/zapret2/noxos.conf").read_text(encoding="utf-8")
            self.assertIn("ZAPRET2_ENABLED=1", conf)
            self.assertIn("ZAPRET2_PRESET=vodafone", conf)
            self.assertIn("blob=fake_default_tls:ip_ttl=5:pos=2:nodrop:repeats=1", conf)
            self.assertEqual(
                os.readlink(root / "etc/systemd/system/multi-user.target.wants/zapret2.service"),
                "/etc/systemd/system/zapret2.service",
            )

    @unittest.skipIf(NO_POSIX_SYMLINKS, "needs POSIX symlinks (Linux, WSL or CI)")
    def test_plasma_with_nvidia_and_live_mode(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            result = self.run_script(tmp, "--profile", "plasma", "--nvidia", "--live")
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

            self.assertFalse((root / "etc/skel/.config/hypr/hyprland.lua").exists())
            self.assertFalse((root / "etc/caelestia/caelestia-env.sh").exists())
            self.assertFalse((root / "etc/xdg/autostart/noxos-welcome.desktop").exists())
            self.assertTrue((root / "etc/xdg/xdg-desktop-portal/kde-portals.conf").is_file())
            self.assertTrue((root / "etc/modprobe.d/nvidia.conf").is_file())
            self.assertTrue((root / "etc/modules-load.d/nvidia.conf").is_file())
            self.assertTrue((root / "etc/environment.d/nvidia-wayland.conf").is_file())
            self.assertTrue((root / "etc/systemd/system-preset/85-noxos-nvidia.preset").is_file())
            session_mode = (root / "etc/noxos/session-mode").read_text(encoding="utf-8")
            self.assertIn("mode=live", session_mode)
            self.assertIn("profile=plasma", session_mode)
            launcher = root / "usr/libexec/noxos-launch-installer"
            self.assertTrue(launcher.is_file())
            self.assertEqual(stat.S_IMODE(launcher.stat().st_mode), 0o755)
            self.assertTrue((root / "etc/sddm.conf.d/20-live-autologin.conf").is_file())
            self.assertTrue((root / "usr/share/applications/noxos-install.desktop").is_file())
            self.assertTrue((root / "etc/xdg/autostart/noxos-live-installer.desktop").is_file())
            self.assertTrue((root / "etc/calamares/settings.conf").is_file())
            self.assertTrue((root / "etc/calamares/branding/noxos/branding.desc").is_file())
            self.assertTrue((root / "etc/calamares/modules/unpackfs.conf").is_file())
            self.assertTrue((root / "etc/calamares/modules/bootloader.conf").is_file())
            self.assertTrue((root / "etc/calamares/modules/services-systemd.conf").is_file())
            self.assertTrue((root / "etc/calamares/modules/shellprocess-zapret2.conf").is_file())
            partition_conf = (root / "etc/calamares/modules/partition.conf").read_text(encoding="utf-8")
            self.assertIn("enableLuksAutomatedPartitioning: true", partition_conf)

    def test_rejects_symlink_escape(self):
        with tempfile.TemporaryDirectory() as outside, tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "etc").mkdir()
            (root / "etc/dnf").symlink_to(outside)
            result = self.run_script(tmp, "--profile", "common")
            self.assertNotEqual(result.returncode, 0)
            self.assertFalse((Path(outside) / "dnf.conf").exists())


if __name__ == "__main__":
    unittest.main()
