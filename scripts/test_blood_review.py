"""Offline checks for release detection and local verification boundaries."""
from contextlib import redirect_stdout
from functools import partial
from io import StringIO
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import blood_review as review
import compare_qemu as emulator


def local_git(repo, *args):
    return review.output("git", "-c", "user.name=Test", "-c", "user.email=test@example.org",
                         "-c", "commit.gpgSign=false", "-c", "core.hooksPath=/dev/null",
                         *args, cwd=repo)


class ReleaseReview(unittest.TestCase):
    pin = review.Release("0.0.23", "1" * 40, "2" * 64)
    port = "3" * 40

    def status(self, release, *, port=None, source=None, parent=review.OFFICIAL,
               branch=review.BRANCH, preview=None):
        info = {"fork": True, "parent": {"full_name": parent}, "default_branch": branch}
        heads = {"refs/heads/upstream-release": source or self.pin.source,
                 f"refs/heads/{review.BRANCH}": port or self.port}
        with patch.object(review, "api", return_value=info), \
             patch.object(review, "latest", return_value=release), \
             patch.object(review, "refs", return_value=heads) as refs, redirect_stdout(StringIO()):
            result = review.status(self.pin, self.port, preview)
            refs.assert_called_once_with(review.FORK, "refs/heads/upstream-release",
                                         f"refs/heads/{review.BRANCH}")
            return result

    def test_current_release_never_opens_preview_checkout(self):
        with patch.object(review, "preview_merge") as merge:
            self.assertEqual(self.status(self.pin), 0)
            self.assertEqual(self.status(self.pin, preview=Path.cwd()), 0)
            merge.assert_not_called()

    def test_new_release_is_distinct_from_failure(self):
        self.assertEqual(self.status(review.Release("0.0.100", "6" * 40, "7" * 64)), 2)

    def test_replaced_or_older_release_is_refused(self):
        for field in ({"digest": "8" * 64}, {"source": "9" * 40}, {"version": "0.0.9"}):
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.status(self.pin._replace(**field))

    def test_fork_drift_is_refused(self):
        for field in ({"parent": "another/project"}, {"branch": "dev"},
                      {"port": "a" * 40}, {"source": "b" * 40}):
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.status(self.pin, **field)

    def test_preview_only_targets_the_new_official_release(self):
        new = review.Release("0.0.24", "6" * 40, "7" * 64)
        for conflicts in (False, True):
            with self.subTest(conflicts=conflicts), \
                 patch.object(review, "preview_merge", return_value=conflicts) as merge:
                self.assertEqual(self.status(new, preview=Path.cwd()), 2)
                merge.assert_called_once_with(Path.cwd(), self.port, new.source, "v0.0.24")

    def test_preview_preserves_checkout_and_local_edits(self):
        with tempfile.TemporaryDirectory() as directory, redirect_stdout(StringIO()) as report:
            repo = Path(directory)
            git = partial(local_git, repo)

            def change(text):
                (repo / "feature").write_text(text + "\n")
                git("add", "feature")
                git("commit", "-qm", text)
                return git("rev-parse", "HEAD")

            git("init", "-q", "-b", "port")
            base = change("base")
            port = change("port")
            git("switch", "-q", "-c", "release", base)
            release = change("release")
            (repo / "feature").write_text("unsaved\n")
            before = git("show-ref"), git("status", "--porcelain")
            self.assertFalse(review.preview_merge(repo, port, base, "Release"))
            self.assertTrue(review.preview_merge(repo, port, release, "New release"))
            self.assertIn("0 conflicting paths with the port", report.getvalue())
            self.assertIn("1 conflicting path with the port", report.getvalue())
            self.assertIn("feature", report.getvalue())
            self.assertEqual(before, (git("show-ref"), git("status", "--porcelain")))
            self.assertEqual(git("branch", "--show-current"), "release")
            self.assertEqual((repo / "feature").read_text(), "unsaved\n")

    def test_clean_preview_detects_moved_compiler_test(self):
        with tempfile.TemporaryDirectory() as directory, redirect_stdout(StringIO()) as report:
            repo = Path(directory)
            name = "compiler/eval/interp_tests.blood"
            git = partial(local_git, repo)

            git("init", "-q", "-b", "port")
            (repo / name).parent.mkdir(parents=True)
            (repo / name).write_text("namespace compiler\n")
            git("add", name)
            git("commit", "-qm", "Add a compiler test")
            port = git("rev-parse", "HEAD")
            git("mv", name, "compiler/eval/new_tests.blood")
            git("commit", "-qm", "Move the test")
            moved = git("rev-parse", "HEAD")
            self.assertTrue(review.preview_merge(repo, port, moved, "New release"))
            self.assertIn("0 conflicting paths", report.getvalue())
            self.assertIn(name, report.getvalue())
            self.assertFalse(review.preview_merge(repo, moved, port, "Previous release"))

    def test_lightweight_and_annotated_tags_resolve_to_the_release_commit(self):
        release = {"tag_name": "v0.0.23", "draft": False, "prerelease": False,
                   "assets": [{"name": "blood-0.0.23-macos-arm64.tar.gz",
                               "digest": "sha256:" + self.pin.digest}]}
        ref = "refs/tags/v0.0.23"
        for data in ({ref: self.pin.source}, {ref: "a" * 40, ref + "^{}": self.pin.source}):
            with self.subTest(data=data), patch.object(review, "api", return_value=release) as api, \
                 patch.object(review, "refs", return_value=data) as refs:
                self.assertEqual(review.latest(), self.pin)
                api.assert_called_once_with(f"{review.OFFICIAL}/releases/latest")
                refs.assert_called_once_with(review.OFFICIAL, ref, ref + "^{}")
        with patch.object(review, "api", return_value={**release, "assets": []}):
            with self.assertRaisesRegex(ValueError, "macos-arm64"):
                review.latest()

    def test_unpublished_releases_are_rejected_before_reading_refs(self):
        for field in ("draft", "prerelease"):
            release = {"draft": False, "prerelease": False}
            release[field] = True
            with self.subTest(field=field), patch.object(review, "api", return_value=release), \
                 patch.object(review, "refs") as refs:
                with self.assertRaisesRegex(ValueError, "published"):
                    review.latest()
                refs.assert_not_called()

    def test_wrong_commit_or_local_changes_stop_before_build(self):
        for answers in (["6" * 40], [self.port, " M compiler/def.blood"]):
            with self.subTest(answers=answers), patch.object(review, "output", side_effect=answers), \
                 patch.object(subprocess, "run") as run, self.assertRaises(ValueError):
                review.verify(Path.cwd(), self.pin, self.port)
            run.assert_not_called()

    def test_missing_compiler_test_stops_before_bootstrap(self):
        with tempfile.TemporaryDirectory() as directory, \
             patch.object(review, "output", side_effect=[self.port, ""]), \
             patch.object(subprocess, "run") as run, self.assertRaisesRegex(ValueError, "interp_tests.blood"):
            review.verify(Path(directory), self.pin, self.port)
        run.assert_not_called()

    def test_failed_compiler_check_stops_before_firmware(self):
        failed = subprocess.CalledProcessError(1, "blood test")
        with patch.object(review, "output", side_effect=[self.port, ""]), \
             patch.object(Path, "is_file", return_value=True), \
             patch.object(subprocess, "run", side_effect=[None] * 4 + [failed]) as run, \
             redirect_stdout(StringIO()), self.assertRaises(subprocess.CalledProcessError):
            review.verify(Path.cwd(), self.pin, self.port)
        self.assertEqual(run.call_args.args[0][1], "test")
        self.assertIn("compiler/eval/interp_tests.blood", run.call_args.args[0])
        self.assertIn("compiler/eval/interp_rt_cells_tests.blood", run.call_args.args[0])
        self.assertIn("compiler/llvm/volatile_tests.blood", run.call_args.args[0])
        self.assertIn("compiler/llvm/llvm_rt_sigs_tests.blood", run.call_args.args[0])
        self.assertNotIn("firmware.sh", str([call.args[0] for call in run.call_args_list]))

    def test_verification_checks_all_changed_sources_and_never_flashes(self):
        responses = [self.port, "", "compiler/codegen/a.blood\0std/b.blood\0"]
        with patch.object(review, "output", side_effect=responses), \
             patch.object(Path, "is_file", return_value=True), \
             patch.object(subprocess, "run") as run, redirect_stdout(StringIO()):
            self.assertEqual(review.verify(Path.cwd(), self.pin, self.port, qemu=True), 0)
        commands = [list(map(str, call.args[0])) for call in run.call_args_list]
        checks = [cmd[1:] for cmd in commands if cmd[1:2] == ["check"]]
        self.assertEqual(checks, [["check", "compiler/codegen/a.blood", "std/b.blood"]])
        self.assertEqual([cmd[1] for cmd in commands if cmd[0] == "./scripts/firmware.sh"],
                         ["qemu", "note4", "note4c"])
        self.assertFalse(any(arg in ("--usb", "install", "restore", "flash", "scripts/device.py")
                             for cmd in commands for arg in cmd))


class EmulatedFrames(unittest.TestCase):
    expected = [f"SAMPLE {i}" for i in range(100)] + [emulator.DONE]

    def test_ignores_boot_messages(self):
        lines = ["ESP-ROM", *[line + "\r\n" for line in self.expected]]
        self.assertEqual(emulator.compare(self.expected, lines), 100)

    def test_rejects_missing_reordered_or_truncated_results(self):
        ok = self.expected
        for invalid in (ok[:-1], ok[1:], [ok[1], ok[0], *ok[2:]], [*ok[:-2], emulator.DONE]):
            with self.assertRaises(RuntimeError):
                emulator.compare(ok, invalid)

    def test_rejects_failed_host(self):
        with self.assertRaises(RuntimeError):
            emulator.compare([], [])


if __name__ == "__main__":
    unittest.main()
