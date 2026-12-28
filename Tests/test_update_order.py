import io
from pathlib import Path
import runpy
import unittest


check_order = runpy.run_path(str(Path(__file__).parents[1] / "Scripts/check-update-order.py"))["check_order"]


def feed(version, build):
    return io.StringIO(f"""<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
        <channel><item>
        <sparkle:version>{build}</sparkle:version>
        <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
        </item></channel></rss>""")


class UpdateOrderTests(unittest.TestCase):
    def test_shipped_transition_and_numeric_order(self):
        check_order(feed("1.0.1", "3"), feed("1.0.2", "4"))
        check_order(feed("1.0.9", "9"), feed("1.0.10", "10"))

    def test_fresh_workflow_counter_cannot_reuse_or_lower_build(self):
        for build in ("1", "4"):
            with self.subTest(build=build), self.assertRaisesRegex(ValueError, "Sparkle build"):
                check_order(feed("1.0.2", "4"), feed("1.0.3", build))

    def test_resumed_older_version_even_if_rebuilt(self):
        for build in ("5", "7"):
            with self.subTest(build=build), self.assertRaisesRegex(ValueError, "Marketing version"):
                check_order(feed("1.0.4", "6"), feed("1.0.3", build))

    def test_missing_or_malformed_build_fails_closed(self):
        for build in ("", "1.2", "-1"):
            with self.subTest(build=build), self.assertRaisesRegex(ValueError, "Invalid"):
                check_order(feed("1.0.2", "4"), feed("1.0.3", build))
