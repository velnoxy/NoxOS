from pathlib import Path
import importlib.util
import json
import tempfile
import unittest

_SPEC = importlib.util.spec_from_file_location(
    "generate_base_specs", Path(__file__).with_name("generate_base_specs.py")
)
_MODULE = importlib.util.module_from_spec(_SPEC)
_SPEC.loader.exec_module(_MODULE)
generate_specs = _MODULE.generate_specs
parse_version = _MODULE.parse_version
should_track = _MODULE.should_track


class GenerateBaseSpecsTests(unittest.TestCase):
    def test_parse_version_normalizes_dashes_and_suffixes(self):
        self.assertEqual(parse_version("zlib-1.3.1.tar.gz"), "1.3.1")
        self.assertEqual(parse_version("ncurses-6.5-20250809.tgz"), "6.5.20250809")
        self.assertEqual(parse_version("tcl8.6.16-src.tar.gz"), "8.6.16")
        self.assertEqual(parse_version("XML-Parser-2.47.tar.gz"), "2.47")

    def test_transient_paths_are_excluded(self):
        self.assertFalse(should_track("/sources/foo"))
        self.assertFalse(should_track("/etc/ld.so.cache"))
        self.assertFalse(should_track("/etc/machine-id"))
        self.assertTrue(should_track("/usr/lib/libz.so.1.3.1"))

    def test_last_owner_wins_and_manifest_records_missing_stages(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            order = root / "order.txt"
            order.write_text(
                "zlib zlib-1.3.1.tar.gz\n"
                "openssl openssl-3.5.2.tar.gz\n"
                "systemd systemd-257.8.tar.gz\n",
                encoding="utf-8",
            )
            state = root / "state"
            state.mkdir()
            (state / "zlib.files").write_text(
                "/usr/lib/libz.so.1\n/usr/share/doc/shared\n/etc/ld.so.cache\n",
                encoding="utf-8",
            )
            (state / "openssl.files").write_text(
                "/usr/bin/openssl\n/usr/share/doc/shared\n",
                encoding="utf-8",
            )
            out = root / "specs"
            manifest = generate_specs(order, state, out)

            self.assertEqual(manifest["generated_specs"], 2)
            self.assertEqual(manifest["missing_stages"], ["systemd"])
            self.assertEqual(manifest["tracked_files"], 3)

            zlib_spec = (out / "noxos-base-zlib.spec").read_text(encoding="utf-8")
            openssl_spec = (out / "noxos-base-openssl.spec").read_text(encoding="utf-8")
            self.assertIn('"/usr/lib/libz.so.1"', zlib_spec)
            self.assertNotIn('"/usr/share/doc/shared"', zlib_spec)
            self.assertIn('"/usr/share/doc/shared"', openssl_spec)
            self.assertEqual(json.loads((out / "manifest.json").read_text(encoding="utf-8"))["tracked_files"], 3)


if __name__ == "__main__":
    unittest.main()
