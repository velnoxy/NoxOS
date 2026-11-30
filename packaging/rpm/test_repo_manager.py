import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch


_SPEC = importlib.util.spec_from_file_location("repo_manager", Path(__file__).with_name("repo_manager.py"))
repo_manager = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(repo_manager)


class RepoManagerTests(unittest.TestCase):
    def test_write_local_repo_file_sets_file_uris_and_gpgcheck(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            repo_dir = root / "repo"
            key_file = root / "RPM-GPG-KEY-noxos"
            repo_file = root / "etc/yum.repos.d/noxos-local.repo"
            written = repo_manager.write_local_repo_file(repo_dir, repo_file, key_file, gpgcheck=True)
            text = written.read_text(encoding="utf-8")
            self.assertIn("[noxos-local]", text)
            self.assertIn(repo_dir.resolve().as_uri(), text)
            self.assertIn(key_file.resolve().as_uri(), text)
            self.assertIn("gpgcheck=1", text)
            self.assertIn("repo_gpgcheck=1", text)

    def test_missing_createrepo_fails_cleanly(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(repo_manager.shutil, "which", return_value=None):
            with self.assertRaises(FileNotFoundError):
                repo_manager.build_local_repo(Path(tmp))

    def test_generate_gpg_key_invokes_isolated_gnupghome(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp) / "gnupg"
            key_out = Path(tmp) / "RPM-GPG-KEY-noxos"
            results = [
                subprocess.CompletedProcess([], 0, stdout=""),
                subprocess.CompletedProcess([], 0, stdout=b"-----BEGIN PGP PUBLIC KEY BLOCK-----\n"),
            ]
            with (
                patch.object(repo_manager.shutil, "which", return_value="/usr/bin/gpg"),
                patch.object(repo_manager.subprocess, "run", side_effect=results) as run,
            ):
                repo_manager.generate_gpg_key(home, key_out)
            self.assertEqual(run.call_count, 2)
            self.assertEqual(run.call_args_list[0].kwargs["env"]["GNUPGHOME"], str(home))
            self.assertTrue(key_out.read_bytes().startswith(b"-----BEGIN PGP PUBLIC KEY BLOCK-----"))


if __name__ == "__main__":
    unittest.main()
