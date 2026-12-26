import importlib.util
import json
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import call, patch


def load_check(name):
    path = Path(__file__).resolve().parents[1] / "Scripts" / f"check-{name}.py"
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


class DiagnosticTests(unittest.TestCase):
    def test_failed_snapshot_still_resumes(self):
        playback = load_check("playback")
        def playing(seconds):
            return {"state": "Playing", "displays": [{"time_seconds": seconds, "rate": 1,
                    "ready": True, "queue_items": 2, "error": ""}]}
        with patch("sys.argv", ["check"]), patch.object(playback, "command") as command, \
                patch.object(playback.time, "monotonic", side_effect=[0, 1, 2, 91]), \
                patch.object(playback.time, "sleep"), \
                patch.object(playback, "snapshot", side_effect=[playing(5), playing(1), RuntimeError("lost")]):
            with self.assertRaisesRegex(RuntimeError, "lost"):
                playback.main()
            self.assertEqual(command.call_args_list, [call("--pause"), call("--resume")])

    def test_reenabled_slot_is_probed(self):
        check = load_check("lock-screen")
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            state = root / "lock-screen.json"
            def select(slot):
                state.write_text(json.dumps({"slotID": slot, "mediaPath": "video"}))
                (root / "settings.json").write_text(json.dumps({"lockScreenSlotID": slot, "mediaPath": "video"}))
            select("old")
            (root / "Store").mkdir()
            choice = {"Provider": "com.apple.wallpaper.choice.aerials",
                      "Configuration": plistlib.dumps({"assetID": "new"})}
            (root / "Store/Index.plist").write_bytes(plistlib.dumps(
                {"SystemDefault": {"Linked": {"Content": {"Choices": [choice]}}}}))
            with patch("sys.argv", ["check", "--restore-cycle"]), patch.object(check, "SUPPORT", root), \
                    patch.object(check, "WALLPAPER", root), patch.object(check, "command"), \
                    patch.object(check, "await_enabled", side_effect=lambda enabled: select("new") if enabled else None), \
                    patch.object(check, "digest", return_value="same"), \
                    patch.object(check.subprocess, "check_output", side_effect=RuntimeError("probe")) as probe:
                with self.assertRaisesRegex(RuntimeError, "probe"):
                    check.main()
                self.assertEqual(probe.call_args.args[0][-1], str(root / "aerials/videos/new.mov"))
