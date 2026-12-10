import tempfile
import unittest
from pathlib import Path

import export_bootstrap_repo as ex


class ExportBootstrapRepoTests(unittest.TestCase):
    def test_classify_and_export(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            (tmp / "p7").mkdir()
            (tmp / "p7" / "mesa.done").write_text("")
            (tmp / "p7" / "libdrm-update.done").write_text("")
            rpms = tmp / "rpms"
            rpms.mkdir()
            for n in ("mesa-26.3.1-0.noxos.bootstrap.x86_64.rpm", "glibc-2.42-0.noxos.bootstrap.x86_64.rpm",
                      "libdrm-2.4.134-0.noxos.bootstrap.x86_64.rpm"):
                (rpms / n).write_bytes(b"x")
            counts = ex.export(rpms, tmp / "p7", tmp / "out")
            self.assertEqual(counts, {"core": 1, "desktop": 2, "apps": 0})


if __name__ == "__main__":
    unittest.main()
