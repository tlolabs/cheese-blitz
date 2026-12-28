"""Check release packaging with only the Python standard library."""

import hashlib
import os
from pathlib import Path
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "web"))
from package import archive, write_checksums


class ReleaseTest(unittest.TestCase):
    def test_source_zip_is_portable_and_reproducible(self):
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp) / "project"
            (base / "scripts").mkdir(parents=True)
            script = base / "scripts" / "game.gd"
            script.write_bytes(b"extends Node\n")
            for name in ["project.godot", "scripts/.DS_Store", ".godot/cache", "scratch.txt"]:
                path = base / name
                path.parent.mkdir(exist_ok=True)
                path.touch()
            first, second = Path(tmp) / "a.zip", Path(tmp) / "b.zip"
            archive(base, first, "Cheese Blitz 2/", source=True)
            os.utime(script, (946684800, 946684800))
            archive(base, second, "Cheese Blitz 2/", source=True)
            self.assertEqual(first.read_bytes(), second.read_bytes())
            with zipfile.ZipFile(first) as bundle:
                self.assertEqual(bundle.namelist(), ["Cheese Blitz 2/project.godot", "Cheese Blitz 2/scripts/game.gd"])
                self.assertEqual(bundle.read("Cheese Blitz 2/scripts/game.gd"), script.read_bytes())

    def test_checksums_cover_all_downloads(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            files = ("Cheese-Blitz-v2.html", "Cheese-Blitz-v2-DreamHost.zip", "Cheese-Blitz-v2-Godot.zip")
            for name in files:
                (root / name).write_bytes(name.encode())
            write_checksums(root)
            sums = (root / "SHA256SUMS.txt").read_text().splitlines()
            self.assertEqual(sums, [hashlib.sha256(name.encode()).hexdigest() + "  " + name for name in files])


if __name__ == "__main__":
    unittest.main()
