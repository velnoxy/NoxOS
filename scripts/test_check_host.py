import shutil
import subprocess
import unittest
from pathlib import Path


BASH = shutil.which("bash")
SCRIPT = Path(__file__).with_name("00-check-host.sh").resolve().as_posix()


@unittest.skipUnless(BASH, "Bash is required for host-check tests")
class HostCheckTests(unittest.TestCase):
    def run_shell(self, commands):
        return subprocess.run(
            [BASH, "-c", 'source "$1"; ' + commands, "host-test", SCRIPT],
            capture_output=True,
            text=True,
            encoding="utf-8",
        )

    def version_result(self, output, minimum, exit_code=0):
        return self.run_shell(
            f"fixture_tool() {{ printf '%s\\n' '{output}'; return {exit_code}; }}; "
            f"check_version Fixture '{minimum}' fixture_tool --version; "
            'result=$?; printf "FAIL=%s\\n" "$FAIL"; exit "$result"'
        )

    def test_equal_version_passes(self):
        result = self.version_result("GNU tool 2.13.1", "2.13.1")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("FAIL=0", result.stdout)

    def test_newer_version_passes_numerically(self):
        result = self.version_result("GNU tool 5.10", "5.9")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_old_version_fails(self):
        result = self.version_result("GNU tool 5.9", "5.10")
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL=1", result.stdout)

    def test_letter_suffix_is_compared(self):
        self.assertEqual(self.version_result("grep 2.5.1a", "2.5.1a").returncode, 0)
        self.assertEqual(self.version_result("grep 2.5.1", "2.5.1a").returncode, 1)

    def test_missing_command_fails(self):
        result = self.run_shell(
            'check_version Missing 1.0 noxos_nonexistent_host_fixture; '
            'result=$?; printf "FAIL=%s\\n" "$FAIL"; exit "$result"'
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL=1", result.stdout)

    def test_failed_command_is_not_a_version(self):
        result = self.version_result("error 99.0: command failed", "1.0", 127)
        self.assertEqual(result.returncode, 1)
        self.assertIn("FAIL=1", result.stdout)

    def test_digits_in_command_name_are_not_the_version(self):
        self.assertEqual(self.version_result("python3 3.12.10", "3.4").returncode, 0)
        self.assertEqual(self.version_result("m4 1.4.9", "1.4.10").returncode, 1)

    def test_unparseable_version_fails(self):
        result = self.version_result("not a version", "1.0")
        self.assertEqual(result.returncode, 1)

    def test_comparator_failure_fails(self):
        result = self.run_shell(
            "fixture_tool() { printf 'tool 9.0\\n'; }; sort() { return 1; }; "
            'check_version Fixture 1.0 fixture_tool; exit $?'
        )
        self.assertEqual(result.returncode, 1)

    def test_non_linux_host_is_rejected(self):
        result = self.run_shell("uname() { printf 'MINGW64_NT\\n'; }; main")
        self.assertEqual(result.returncode, 1)
        self.assertIn("Git Bash", result.stdout)

    def linux_fixture(self, extra="", options=""):
        tools = (
            "bash", "ld", "bison", "diff", "find", "gawk", "gcc", "g++",
            "ldd", "grep", "gzip", "m4", "make", "patch", "perl", "python3",
            "sed", "tar", "makeinfo", "xz",
        )
        commands = "uname() { [[ $1 == -s ]] && printf 'Linux\\n' || printf '6.18.0-fixture\\n'; }; "
        commands += 'readlink() { printf "%s\\n" "$BASH"; }; '
        commands += "sort() { if [[ $1 == --version ]]; then printf 'sort (GNU coreutils) 99.0.0\\n'; "
        commands += 'else command sort "$@"; fi; }; check_runtime() { :; }; '
        commands += "; ".join(
            f"{tool}() {{ printf '{tool} 99.0.0\\n'; }}" for tool in tools
        ) + "; "
        return self.run_shell(commands + extra + "main " + options)

    def test_full_fixture_passes(self):
        result = self.linux_fixture()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("host kontrolleri geçti", result.stdout)

    def test_main_propagates_old_tool_failure(self):
        result = self.linux_fixture("gcc() { printf 'gcc 1.0\\n'; }; ")
        self.assertEqual(result.returncode, 1)
        self.assertIn("GCC: 1.0", result.stdout)

    def test_wrong_sh_is_rejected(self):
        result = self.linux_fixture(
            'readlink() { if [[ $2 == /bin/sh ]]; then printf "/dev/null\\n"; '
            'else printf "%s\\n" "$BASH"; fi; }; '
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("/bin/sh", result.stdout)

    def test_old_kernel_fails(self):
        result = self.linux_fixture(
            "uname() { [[ $1 == -s ]] && printf 'Linux\\n' || printf '5.3.0-fixture\\n'; }; "
        )
        self.assertEqual(result.returncode, 1)
        self.assertIn("Linux çekirdeği: 5.3.0", result.stdout)

    def test_failed_runtime_check_fails_host_verification(self):
        result = self.linux_fixture("check_runtime() { FAIL=1; }; ")
        self.assertEqual(result.returncode, 1)

    def test_newer_binutils_warns_without_failing_host_verification(self):
        result = self.linux_fixture()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("[UYARI] Binutils", result.stdout)

    def test_strict_toolchain_rejects_newer_binutils(self):
        result = self.linux_fixture(options="--require-tested-toolchain")
        self.assertEqual(result.returncode, 1)
        self.assertIn("[UYARI] Binutils", result.stdout)


if __name__ == "__main__":
    unittest.main()
