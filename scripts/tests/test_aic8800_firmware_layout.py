"""Verify the AIC8800 SDIO per-chip firmware structure in a real ext4 fixture."""
import importlib.util
from pathlib import Path
import tempfile
import subprocess
import unittest

CHECK = Path(__file__).resolve().parents[1] / "check-official-aic8800.py"
spec = importlib.util.spec_from_file_location("aic_check", CHECK)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)

FILES = {
    "aic8800": "fmacfw.bin",
    "aic8800D80": "fmacfw_8800d80_u02.bin",
    "aic8800D80N": "fmacfw_patch_8800d80n_u02.bin",
    "aic8800D80X2": "fmacfw_8800d80x2.bin",
    "aic8800DC": "fmacfw_patch_8800dc_u02.bin",
}


class SDIOFirmwareFixture(unittest.TestCase):
    def setUp(self):
        self.work = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.source = self.work / "root"
        self.root = self.source / "lib/firmware/aic8800/sdio"
        for chip, fname in FILES.items():
            dest = self.root / chip / fname
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(b"test firmware " + chip.encode())
        self.image = self.work / "root.ext4"

    def check(self):
        with self.image.open("wb") as fd:
            fd.truncate(8 * 1024 * 1024)
        subprocess.run(["mkfs.ext4", "-F", "-q", "-d", self.source, self.image], check=True)
        mod.verify_aic_firmware(self.image)

    def test_per_chip_firmware(self):
        self.check()

    def test_missing_d80_firmware_fails(self):
        (self.root / "aic8800D80" / FILES["aic8800D80"]).unlink()
        with self.assertRaisesRegex(SystemExit, "aic8800D80"):
            self.check()

    def test_flat_legacy_file_fails(self):
        (self.root / FILES["aic8800D80"]).write_bytes(b"obsolete")
        with self.assertRaisesRegex(SystemExit, "obsolete flat"):
            self.check()


if __name__ == "__main__":
    unittest.main()
