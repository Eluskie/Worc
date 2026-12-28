import json
import os
from pathlib import Path, PurePosixPath
import subprocess
import sys
import tempfile
import unittest
from zipfile import ZipFile


SCRIPT = Path(__file__).with_name("curseforge.py").resolve()
RUN_RELEASE = """
import importlib.util
import os
import sys

spec = importlib.util.spec_from_file_location('curseforge', os.environ['TEST_SCRIPT'])
release = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = release
spec.loader.exec_module(release)
release.BASELINE_REVISION = os.environ['TEST_BASELINE']

def upload(archive, metadata_path, token):
    assert archive.is_file()
    assert metadata_path.is_file()
    assert token == 'test-token'
    print('mock upload:', archive.name, metadata_path.name)

release.upload = upload
raise SystemExit(release.main())
"""


class CurseForgeReleaseTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name)
        self.repo = root / "repo"
        self.repo.mkdir()
        self.output = root / "dist"
        excludes = root / "empty-excludes"
        excludes.touch()
        self.git("init", "-q", "-b", "main")
        for key, value in {
            "user.name": "Release Test",
            "user.email": "release@example.invalid",
            "commit.gpgsign": "false",
            "tag.gpgSign": "false",
            "core.autocrlf": "false",
            "core.excludesFile": excludes.as_posix(),
        }.items():
            self.git("config", "--local", key, value)

        self.write("Wurk/Wurk.toc", (
            "## Interface: 16001\n"
            "## Title: Worc\n"
            "## Version: 1.3.0\n"
            "## IconTexture: Interface\\AddOns\\Wurk\\Media\\Mark\n"
            "\nCore.lua\n"
        ).encode())
        self.write("Wurk/Core.lua", b"return 'original'\n")
        self.write("Wurk/Media/Mark.tga", b"\x00\x01\xff\x0d\x0a")
        self.write("README.md", b"outside the addon\n")
        self.git("add", ".")
        self.git("commit", "-qm", "Baseline")
        self.baseline = self.git("rev-parse", "HEAD").strip()
        self.assets = ["Wurk/Wurk.toc", "Wurk/Core.lua", "Wurk/Media/Mark.tga"]

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.repo, text=True)

    def write(self, name, data):
        path = self.repo / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)

    def tag(self, name="v1.4.0", addon_change=True, on_main=True):
        if addon_change:
            self.write("Wurk/Core.lua", b"return 'updated'\n")
        else:
            self.write("README.md", b"documentation only\n")
        self.git("add", ".")
        self.git("commit", "-qm", "Improve order sorting")
        self.git("update-ref", "refs/remotes/origin/main", "HEAD" if on_main else self.baseline)
        self.git("tag", "-am", f"Fixture release {name}", name)

    def run_release(self, action, ref, event="push", repository="Eluskie/Worc"):
        env = os.environ.copy()
        env.pop("GITHUB_STEP_SUMMARY", None)
        env.update(
            TEST_SCRIPT=str(SCRIPT),
            TEST_BASELINE=self.baseline,
            GITHUB_REF=ref,
            GITHUB_EVENT_NAME=event,
            GITHUB_REPOSITORY=repository,
            CF_API_TOKEN="test-token",
            PYTHONDONTWRITEBYTECODE="1",
        )
        return subprocess.run(
            [sys.executable, "-c", RUN_RELEASE, action, "--output", str(self.output)],
            cwd=self.repo, env=env, text=True, capture_output=True, check=False,
        )

    def assert_rejected(self, result, reason):
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(reason, result.stderr)
        self.assertNotIn("mock upload:", result.stdout)

    def assert_zip(self, version, tag_version=None):
        with ZipFile(self.output / f"Worc-{version}.zip") as archive:
            files = [item.filename for item in archive.infolist() if not item.is_dir()]
            self.assertCountEqual(files, self.assets)
            for name in archive.namelist():
                path = PurePosixPath(name)
                self.assertEqual(path.parts[0], "Wurk")
                self.assertNotIn("..", path.parts)
                self.assertNotIn("\\", name)
            for name in self.assets:
                expected = (self.repo / name).read_bytes()
                if name.endswith(".toc") and tag_version:
                    expected = expected.replace(b"## Version: 1.3.0", f"## Version: {tag_version}".encode())
                self.assertEqual(archive.read(name), expected, name)
            self.assertIn(b"## Version: 1.3.0\n", (self.repo / "Wurk/Wurk.toc").read_bytes())

    def test_preview_keeps_source_version_and_bytes(self):
        result = self.run_release("build", "refs/heads/main", event="workflow_dispatch")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assert_zip("1.3.0-preview")

    def test_release_changes_only_packaged_version_and_passes_metadata_to_upload(self):
        self.tag()
        result = self.run_release("build", "refs/tags/v1.4.0")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        result = self.run_release("publish", "refs/tags/v1.4.0")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("mock upload: Worc-1.4.0.zip metadata.json", result.stdout)
        self.assert_zip("1.4.0", tag_version="1.4.0")
        metadata = json.loads((self.output / "metadata.json").read_text(encoding="utf-8"))
        self.assertEqual(metadata["gameVersionNames"], ["1.60.1"])
        self.assertEqual(metadata["displayName"], "Worc 1.4.0")
        self.assertEqual(metadata["releaseType"], "release")
        self.assertEqual(metadata["changelogType"], "text")
        self.assertIn("Improve order sorting", metadata["changelog"])
        self.assertNotIn("Baseline", metadata["changelog"])

    def test_publish_requires_a_tag_push_to_the_expected_repository(self):
        self.tag()
        result = self.run_release("build", "refs/tags/v1.4.0")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        cases = [
            ("refs/heads/main", "push", "Eluskie/Worc", "Publishing requires a pushed vX.Y.Z tag"),
            ("refs/tags/v1.4.0", "workflow_dispatch", "Eluskie/Worc", "Expected main preview"),
            ("refs/tags/v1.4.0", "push", "Elsewhere/Worc", "Expected repository Eluskie/Worc"),
        ]
        for ref, event, repository, reason in cases:
            with self.subTest(ref=ref, event=event, repository=repository):
                self.assert_rejected(self.run_release("publish", ref, event, repository), reason)

    def test_documentation_only_release_is_rejected(self):
        self.tag(addon_change=False)
        self.assert_rejected(self.run_release("build", "refs/tags/v1.4.0"), "No committed Wurk/ changes")

    def test_tag_outside_main_is_rejected(self):
        self.tag(on_main=False)
        self.assert_rejected(self.run_release("build", "refs/tags/v1.4.0"), "commit on origin/main")

    def test_malformed_release_tag_is_rejected(self):
        self.tag(name="v1.4.0-beta")
        self.assert_rejected(self.run_release("build", "refs/tags/v1.4.0-beta"), "Expected main preview")

    def test_release_tag_must_match_the_checkout(self):
        self.tag()
        self.git("checkout", "-q", "--detach", self.baseline)
        self.assert_rejected(self.run_release("build", "refs/tags/v1.4.0"), "does not match the release tag")


if __name__ == "__main__":
    unittest.main()
