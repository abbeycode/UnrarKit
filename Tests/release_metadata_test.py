"""Exercise the maintainer's tag commands against a disposable release remote."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

RELEASE = [sys.executable, Path(__file__).resolve().parents[1] / "Scripts/release.py"]


class ReleaseMetadataTests(unittest.TestCase):
    def test_release_lifecycle(self):
        with tempfile.TemporaryDirectory() as directory:
            self.repo = Path(directory) / "checkout"
            origin = Path(directory) / "origin.git"
            self.run_command("git", "init", "--bare", origin, cwd=directory)
            self.run_command("git", "clone", origin, self.repo, cwd=directory)
            self.git("config", "user.name", "Release Test")
            self.git("config", "user.email", "test@example.invalid")
            self.commit()
            for tag in ["2.0-beta", "2.0-beta2", "2.0-beta3", "2.0.0-beta4",
                        "2.0.0-RC1", "2.0.1-beta", "2.0-snapshot", "12.0", "unrelated"]:
                self.git("tag", tag)
            self.git("push", "origin", "--tags")
            # The remote is authoritative even when the local tags are incomplete.
            self.git("tag", "-d", "2.0-beta2")
            notes = Path(directory) / "notes.md"
            notes.write_text("Fix extraction.\n\n* Preserve empty files.\n")
            tag = "2.0.0-beta5"
            self.assertFails(*RELEASE, "tag", tag, notes)
            self.commit()
            self.git("tag", "ci-verified")
            self.git("push", "origin", "refs/tags/ci-verified")
            commit = self.git("rev-parse", "HEAD")
            self.run_command(*RELEASE, "tag", tag, notes)
            self.assertEqual(self.git("rev-parse", "HEAD"), commit)
            self.assertEqual(self.git("status", "--porcelain"), "")
            self.assertEqual(self.run_command(*RELEASE, "notes", tag), notes.read_text())
            expected = ("MARKETING_VERSION = 2.0.0\nCURRENT_PROJECT_VERSION = 6\n"
                        f"URK_RELEASE_VERSION = {tag}\n")
            self.assertEqual(self.run_command(*RELEASE, "xcconfig", tag), expected)
            self.git("push", "--no-follow-tags", "origin", f"refs/tags/{tag}")
            self.assertFails(*RELEASE, "tag", tag, notes)
            self.commit()
            self.assertFails(*RELEASE, "xcconfig", tag)
            self.run_command(*RELEASE, "tag", "2.0", notes)
            self.assertIn("CURRENT_PROJECT_VERSION = 7\n", self.run_command(*RELEASE, "xcconfig", "2.0"))
            self.git("push", "--no-follow-tags", "origin", "refs/tags/2.0")
            shallow = Path(directory) / "shallow"
            self.git("clone", "--depth=1", "--branch", tag, origin.as_uri(), shallow)
            self.assertEqual(self.run_command(*RELEASE, "xcconfig", tag, cwd=shallow), expected)
            self.git("tag", "2.0.1")
            self.assertFails(*RELEASE, "xcconfig", "2.0.1")
            self.git("tag", "-a", "2.1", "-m", "Missing trailer")
            self.assertFails(*RELEASE, "notes", "2.1")
            self.assertFails(*RELEASE, "tag", "invalid", notes)
            self.assertIn("URK_RELEASE_VERSION = development", self.run_command(*RELEASE, "xcconfig"))

    def commit(self):
        self.git("commit", "--allow-empty", "-m", "Test revision")

    def git(self, *args):
        return self.run_command("git", *args)

    def run_command(self, *args, cwd=None):
        # Isolate signing, tag and transport defaults from the maintainer's config.
        return subprocess.run(args, cwd=cwd or self.repo, check=True, capture_output=True,
                              text=True, env={**os.environ, "GIT_CONFIG_GLOBAL": os.devnull}).stdout

    def assertFails(self, *args):
        with self.assertRaises(subprocess.CalledProcessError):
            self.run_command(*args)


if __name__ == "__main__":
    unittest.main()
