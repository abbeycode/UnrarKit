"""Exercise the maintainer's tag commands against a disposable release remote."""
import json
import os
import plistlib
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
                        "v2.0-beta8", "2.0.0-beta9+ci.1", "2.0-beta10@swift-6.2",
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
            # SwiftPM treats the omitted patch as zero, including on other commits.
            for duplicate in ("2.0-beta4", "2.0.0-beta2", "2.0.0-beta8", "2.0-beta9", "2.0.0-beta10"):
                with self.subTest(duplicate=duplicate):
                    self.assertFails(*RELEASE, "tag", duplicate, notes)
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
            self.commit()
            self.assertFails(*RELEASE, "tag", "2.0.0", notes)
            shallow = Path(directory) / "shallow"
            self.git("clone", "--depth=1", "--branch", tag, origin.as_uri(), shallow)
            self.assertEqual(self.run_command(*RELEASE, "xcconfig", tag, cwd=shallow), expected)
            self.git("tag", "2.0.1")
            self.assertFails(*RELEASE, "xcconfig", "2.0.1")
            self.git("tag", "-a", "2.1", "-m", "Missing trailer")
            self.assertFails(*RELEASE, "notes", "2.1")
            self.assertFails(*RELEASE, "tag", "invalid", notes)
            self.assertIn("URK_RELEASE_VERSION = development", self.run_command(*RELEASE, "xcconfig"))

    def test_swiftpm_build_trailer_ignores_git_separator(self):
        manifest = Path(__file__).resolve().parents[1] / "Package.swift"
        with tempfile.TemporaryDirectory() as directory:
            self.repo = Path(directory)
            self.git("init")
            self.git("config", "user.name", "Release Test")
            self.git("config", "user.email", "test@example.invalid")
            self.git("config", "trailer.separators", "=")
            (self.repo / manifest.name).write_bytes(manifest.read_bytes())
            self.git("add", manifest.name)
            self.commit()
            self.git("tag", "-a", "2.11.0-beta6", "-m", "Notes", "-m", "UnrarKit-Build: 6")
            package = json.loads(self.run_command("swift", "package", "--manifest-cache", "none", "dump-package"))
            target = next(t for t in package["targets"] if t["name"] == "UnrarKit")
            defines = [s["kind"]["define"]["_0"] for s in target["settings"] if "define" in s["kind"]]
            self.assertIn("URK_RELEASE=2.11.0-beta6", defines)
            self.assertIn("URK_BUILD=6", defines)

    def test_carthage_source_version(self):
        project = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as directory:
            consumer = Path(directory)
            checkout = consumer / "Carthage/Checkouts/UnrarKit"
            checkout.mkdir(parents=True)
            # Ordinary Carthage checkouts have no .git. Only its cache has the annotation.
            self.repo = consumer / "Library/Caches/org.carthage.CarthageKit/dependencies/UnrarKit"
            self.run_command("git", "init", self.repo, cwd=consumer)
            self.git("config", "user.name", "Release Test")
            self.git("config", "user.email", "test@example.invalid")
            self.commit()
            self.git("tag", "-a", "2.11.0-beta2", "-m", "Notes", "-m", "UnrarKit-Build: 2")
            resolved = consumer / "Cartfile.resolved"
            plist, header = consumer / "Info.plist", consumer / "version.h"
            env = {**os.environ, "HOME": directory, "SRCROOT": str(checkout),
                   "SCRIPT_INPUT_FILE_2": str(project / "Resources/UnrarKit-Info.plist"),
                   "SCRIPT_OUTPUT_FILE_0": str(plist), "SCRIPT_OUTPUT_FILE_1": str(header),
                   "URK_RELEASE_VERSION": "development", "CURRENT_PROJECT_VERSION": "0"}
            for pin, release, build in [("2.11.0-beta2", "2.11.0-beta2", "2"),
                                        (self.git("rev-parse", "HEAD").strip(), "development", "0")]:
                resolved.write_text(f'github "abbeycode/UnrarKit" "{pin}"\n')
                subprocess.run([sys.executable, "-B", project / "Scripts/xcode-version.py"], check=True, env=env)
                self.assertEqual(header.read_text(), f"#define URK_BUILD {build}\n#define URK_RELEASE {release}\n")
                info = plistlib.loads(plist.read_bytes())
                expected = (["$(URK_RELEASE_VERSION)", "$(MARKETING_VERSION)", "$(CURRENT_PROJECT_VERSION)"]
                            if release == "development" else [release, "2.11.0", build])
                self.assertEqual([info[key] for key in ["AbbeyCodeReleaseVersion", "CFBundleShortVersionString",
                                                        "CFBundleVersion"]], expected)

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
