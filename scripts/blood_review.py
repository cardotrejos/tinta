#!/usr/bin/env python3
"""Review a Blood release on demand. Never push, change branches or open a device."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from typing import NamedTuple

ROOT = Path(__file__).resolve().parents[1]
OFFICIAL = "anomalyco/blood"
FORK = "cardotrejos/blood-esp32"
BRANCH = "feat/xtensa-esp32s3"
COMPILER_TESTS = (
    "compiler/codegen/target_profile_tests.blood", "compiler/codegen/target_spec_tests.blood",
    "compiler/drive/build/targets_tests.blood", "compiler/eval/interp_rt_cells_tests.blood",
    "compiler/eval/interp_tests.blood", "compiler/llvm/volatile_tests.blood",
    "compiler/llvm/llvm_rt_sigs_tests.blood",
    "compiler/llvm/target_profile_tests.blood", "compiler/llvm/llvm_unit_rt_tests.blood",
    "compiler/llvm/llvm_unit_rt_primitives_tests.blood", "compiler/drive/skill_drift_tests.blood",
)


def checked(value, pattern, label):
    if not isinstance(value, str) or not re.fullmatch(pattern, value):
        raise ValueError(f"Invalid {label}")
    return value


def commit(value):
    return checked(value, r"[a-f0-9]{40}", "commit ID")


class Release(NamedTuple):
    version: str
    source: str
    digest: str

    @classmethod
    def parse(cls, version, source, digest):
        return cls(checked(version, r"[0-9]+\.[0-9]+\.[0-9]+", "release version"),
                   commit(source), checked(digest, r"[a-f0-9]{64}", "archive digest"))


def output(*args, cwd=ROOT):
    return subprocess.check_output(args, cwd=cwd, text=True, timeout=60).strip()


def api(path):
    return json.loads(output("curl", "-fsSL", "--retry", "2", "--max-time", "20",
                             "--proto", "=https", "--proto-redir", "=https",
                             f"https://api.github.com/repos/{path}"))


def refs(repo, *names):
    lines = output("git", "ls-remote", f"https://github.com/{repo}.git", *names)
    return {name: commit(sha) for sha, name in (line.split() for line in lines.splitlines())}


def latest():
    release = api(f"{OFFICIAL}/releases/latest")
    if release["draft"] or release["prerelease"]:
        raise ValueError("Expected a published Blood release")
    tag = checked(release["tag_name"], r"v[0-9]+\.[0-9]+\.[0-9]+", "release tag")
    name = f"blood-{tag[1:]}-macos-arm64.tar.gz"
    assets = [a for a in release["assets"] if a["name"] == name]
    if len(assets) != 1:
        raise ValueError(f"Expected one {name} asset")
    digest = checked(assets[0]["digest"], r"sha256:[0-9a-f]{64}", "GitHub asset digest")
    ref = f"refs/tags/{tag}"
    upstream = refs(OFFICIAL, ref, ref + "^{}", "refs/heads/dev")
    source = upstream.get(ref + "^{}", upstream[ref])
    return Release.parse(tag[1:], source, digest[7:]), upstream["refs/heads/dev"]


def preview_merge(repo, port, candidate, label):
    """Download missing Git objects only. Leave refs, index and files untouched."""
    if output("git", "rev-parse", "--is-shallow-repository", cwd=repo) != "false":
        raise ValueError("The merge preview requires a full Blood clone")
    output("git", "cat-file", "-e", f"{port}^{{commit}}", cwd=repo)
    if subprocess.run(["git", "cat-file", "-e", f"{candidate}^{{commit}}"], cwd=repo,
                      stderr=subprocess.DEVNULL).returncode:
        subprocess.run(["git", "fetch", "--no-tags", "--no-write-fetch-head",
                        "--no-recurse-submodules", f"https://github.com/{OFFICIAL}.git", candidate],
                       cwd=repo, check=True, timeout=180)
    result = subprocess.run(["git", "merge-tree", "--write-tree", "--name-only", "--no-messages",
                             "-z", port, candidate], cwd=repo, stdout=subprocess.PIPE, timeout=90)
    if result.returncode not in (0, 1):
        result.check_returncode()
    tree, *paths = result.stdout.rstrip(b"\0").split(b"\0")
    merged = commit(tree.decode("ascii"))
    if bool(paths) != bool(result.returncode):
        raise ValueError("Unexpected Git merge preview result")
    noun = "path" if len(paths) == 1 else "paths"
    print(f"{label} ({candidate[:12]}) has {len(paths)} conflicting {noun} with the port")
    for path in paths:
        print("  ", os.fsdecode(path))
    # A clean merge can retire a test that the release check still runs.
    removed = output("git", "diff", "--no-renames", "--name-only", "--diff-filter=D",
                     "-z", port, merged, "--", *COMPILER_TESTS, cwd=repo)
    if removed:
        print("Review moved or removed compiler tests before building:")
        for name in removed.rstrip("\0").split("\0"):
            print("  ", name)
    return bool(paths or removed)


def status(pin, port, preview=None):
    info = api(FORK)
    if not info["fork"] or info["parent"]["full_name"] != OFFICIAL:
        raise ValueError(f"{FORK} is not a fork of {OFFICIAL}")
    if info["default_branch"] != BRANCH:
        raise ValueError(f"Expected {BRANCH} as the default branch of {FORK}")
    release, tip = latest()
    heads = refs(FORK, "refs/heads/dev", "refs/heads/upstream-release", f"refs/heads/{BRANCH}")
    dev = heads["refs/heads/dev"]
    print(f"Tinta uses Blood v{pin.version} ({pin.source[:12]}) and port {port[:12]}")
    print(f"Latest official release is v{release.version} ({release.source[:12]})")
    print(f"Development snapshots   upstream {tip[:12]}   fork {dev[:12]}")
    if dev != tip:
        print("Development has moved. Review it separately from the release.")
    if release.version == pin.version and release != pin:
        raise ValueError("The official tag or archive digest changed for the pinned version")
    if heads["refs/heads/upstream-release"] != pin.source or heads[f"refs/heads/{BRANCH}"] != port:
        raise ValueError("The fork branches differ from the pins in this Tinta checkout")
    if tuple(map(int, release.version.split("."))) < tuple(map(int, pin.version.split("."))):
        raise ValueError("GitHub's latest release is older than the local pin")
    review_needed = False
    if preview:
        if release != pin:
            review_needed = preview_merge(preview, port, release.source, f"v{release.version}")
        if tip != release.source:
            review_needed |= preview_merge(preview, port, tip, "Upstream dev")
    if release != pin:
        print("New release available. Review the changes before updating scripts/blood-release.")
        print(*release)
        return 2
    print("The fork and Tinta match the latest release pins.")
    return 3 if review_needed else 0


def verify(repo, pin, port, qemu=False):
    """Test an exact, committed candidate before either repository is pushed."""
    repo = repo.resolve()
    bridge = commit((ROOT / "scripts/blood-bootstrap-revision").read_text().strip())
    if output("git", "rev-parse", "HEAD", cwd=repo) != port:
        raise ValueError("Check out the port commit in scripts/blood-revision first")
    if output("git", "status", "--porcelain", cwd=repo):
        raise ValueError("Save local Blood edits before checking a release")
    missing = [name for name in COMPILER_TESTS if not (repo / name).is_file()]
    if missing:
        raise ValueError("Review missing compiler tests before building: " + ", ".join(missing))
    for base, head in ((pin.source, bridge), (bridge, port)):
        subprocess.run(["git", "merge-base", "--is-ancestor", base, head], cwd=repo, check=True)
    env = os.environ.copy()
    for key in ("BLOOD_CC", "BLOOD_CPU", "BLOOD_DB", "BLOOD_STD_STORE", "TINTA_BLOOD", "SKIP_ASSETS"):
        env.pop(key, None)
    env["BLOOD_SOURCE"] = str(repo)
    env.setdefault("BLOOD_JOBS", "4")

    def run(*args, cwd=ROOT, **overrides):
        if len(args) > 12 and args[1] == "check":
            print("+", *args[:2], f"({len(args) - 2} files)", flush=True)
        else:
            print("+", *args, flush=True)
        subprocess.run(args, cwd=cwd, check=True, env={**env, **overrides})

    run("./scripts/native.sh", "--example")
    run("./scripts/native.sh")
    tools = ROOT / "vendor/ink-lab"
    compiler = tools / f"compiler-{port}/blood"
    # These two host cases compile additional projects, including a release link.
    # Give only those cases extra time on a cold Mac.
    run(compiler, "test", *COMPILER_TESTS,
        "--timeout=blood.drive.--export-rt host loads and executes a --dylib under --dev and --release=180",
        "--timeout=blood.drive.security: needs {} callers of std.os.{list_dir,exists,self_path} are rejected with service_wiring=180",
        cwd=repo, BLOOD_STD_STORE="0")
    changed = output("git", "diff", "--diff-filter=AMRT", "--name-only", "-z", pin.source, port,
                     "--", "*.blood", cwd=repo)
    if not changed:
        raise ValueError("No Blood sources changed since the official release")
    run(compiler, "check", *changed.rstrip("\0").split("\0"), cwd=repo, BLOOD_STD_STORE="0")
    run("./scripts/check.sh")
    run("swift", "run", "tinta", "assets", ROOT / "build/assets", cwd=ROOT / "Kit")
    if qemu:
        run("./scripts/firmware.sh", "qemu", SKIP_ASSETS="1")
    for board in ("note4", "note4c"):
        run("./scripts/firmware.sh", board, SKIP_ASSETS="1")
    run(tools / "idf-venv/bin/python", "scripts/test_device.py", "-v")
    print(f"Verified Blood v{pin.version} with port {port}. No devices were accessed.")
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--preview", type=Path, metavar="CHECKOUT",
                      help="preview merge conflicts and removed compiler tests in a full Blood clone")
    mode.add_argument("--verify", type=Path, metavar="CHECKOUT",
                      help="build the pinned candidate and test both firmware images locally")
    parser.add_argument("--qemu", action="store_true", help="also execute the ESP32-S3 tests in Espressif QEMU")
    args = parser.parse_args()
    if args.qemu and not args.verify:
        parser.error("--qemu requires --verify CHECKOUT")
    try:
        fields = (ROOT / "scripts/blood-release").read_text().split()
        if len(fields) != 3:
            raise ValueError("Expected a version, source commit and archive SHA-256 in scripts/blood-release")
        pin = Release.parse(*fields)
        port = commit((ROOT / "scripts/blood-revision").read_text().strip())
        if args.verify:
            return verify(args.verify, pin, port, args.qemu)
        return status(pin, port, args.preview)
    except (ValueError, TypeError, KeyError, OSError, subprocess.SubprocessError) as error:
        print(f"Blood review failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
