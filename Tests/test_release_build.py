import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class ReleaseBuildTests(unittest.TestCase):
    def test_hosted_build_uses_history_instead_of_workflow_counter(self):
        # Stop at the first test command, before packaging or signing.
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "Scripts").mkdir()
            (root / "Scripts/release.sh").write_bytes(Path("Scripts/release.sh").read_bytes())
            (root / "VERSION").write_text("1.0.3\n")
            env = dict(PATH="/usr/bin:/bin", GITHUB_ACTIONS="true", GITHUB_RUN_NUMBER="1",
                       RELEASE_TAG="v1.0.3", APPLE_TEAM_ID="FIXTURE123", NOTARY_PROFILE="fixture",
                       SPARKLE_PRIVATE_KEY_FILE="unused", CODE_SIGN_IDENTITY="Developer ID Application: fixture")
            fixture = """
git() {
    case "$1 $2" in
        "rev-parse --is-shallow-repository") echo "$SHALLOW";;
        "rev-list --count") echo 38;;
        "rev-parse "*) echo commit;;
        "status "*) ;;
        *) exit 99;;
    esac
}
zsh() { /usr/bin/printenv BUILD_NUMBER; exit 0; }
source Scripts/release.sh submit
"""
            def run(shallow):
                return subprocess.run(["/bin/bash", "-c", fixture, "Scripts/release.sh"], cwd=root, text=True,
                                      env=dict(env, SHALLOW=shallow), capture_output=True)
            full = run("false")
            self.assertEqual(full.returncode, 0, full.stderr)
            self.assertEqual(full.stdout.strip(), "38")
            shallow = run("true")
            self.assertNotEqual(shallow.returncode, 0)
            self.assertIn("Full history required", shallow.stderr)
