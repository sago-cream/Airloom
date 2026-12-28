import pathlib
import plistlib
import runpy
import sys
import tempfile
import unittest
from unittest.mock import patch


class BundleTests(unittest.TestCase):
    def test_each_nested_executable_requires_both_slices(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp) / "Contents"
            resources = root / "Resources"
            (resources / "Airloom.saver").mkdir(parents=True)
            for name in ("Airloom.icns", "Sparkle-LICENSE"):
                (resources / name).touch()
            (root / "Info.plist").write_bytes(plistlib.dumps({
                "CFBundleIdentifier": "com.hsi.Torii", "CFBundleExecutable": "Airloom",
                "CFBundleShortVersionString": pathlib.Path("VERSION").read_text().strip(),
                "SUPublicEDKey": pathlib.Path("Resources/SparklePublicKey.txt").read_text().strip(),
                "SUFeedURL": "https://github.com/sago-cream/Airloom/releases/latest/download/appcast.xml",
            }))

            def output(command, **kwargs):
                if command[0] == "otool":
                    return "@executable_path/../Frameworks"
                return "arm64" if pathlib.Path(command[-1]).name == thin else "x86_64 arm64"

            with patch.object(sys, "argv", ["check-bundle.py", tmp]), \
                    patch("subprocess.check_output", side_effect=output), patch("subprocess.run"):
                for thin in ("Sparkle", "Autoupdate", "Updater", "Downloader", "Installer"):
                    with self.subTest(executable=thin), self.assertRaisesRegex(AssertionError, thin):
                        runpy.run_path("Scripts/check-bundle.py")
                thin = None
                runpy.run_path("Scripts/check-bundle.py")
