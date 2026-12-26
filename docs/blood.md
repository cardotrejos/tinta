# Keeping the ESP32-S3 port current

Tinta follows [published Blood releases](https://github.com/anomalyco/blood/releases). A new version is a candidate until it passes the compiler and device checks. A checkout builds the exact source revisions recorded in Git.

## December 26, 2026 verification

The [ESP32-S3 port at `15bddef4`](https://github.com/cardotrejos/blood-esp32/commit/15bddef48d2e9f5f7596e13acb2956d9a7990e70) incorporates [Blood v0.0.23](https://github.com/anomalyco/blood/releases/tag/v0.0.23). The engine kept the C header from Tinta 0.2.1. Its static library contains 15 ELF32 Xtensa objects.

| Check | Result |
| --- | --- |
| Compiler tests | All 175 selected tests passed, including 62 interpreter tests. The compiler type-checked all 128 changed Blood source files. |
| Lint against v0.0.23 | No new findings across those 128 files. Both trees reported the same 26 warnings. The port removed three unnecessary copies, bringing suggestions down from 1,458 to 1,455. |
| Blood test VM | The guest pointer width matched all 19 target profiles, including 32-bit Xtensa. |
| ESP32-S3 in Espressif QEMU | All 100 samples matched the Mac and the [previous port](https://github.com/cardotrejos/blood-esp32/commit/75f5766efc13b8b7d2ca47d2f467fc79c5d0e284). |
| ESP-IDF 5.5.5 | Both firmware images linked. Each reserves 516 bytes of thread-local storage per task before alignment. |
| Apple builds | The macOS and unsigned iOS Release builds compiled. The focus, gallery and pairing buffers matched Tinta 0.2.1 byte for byte. |
| NOTE4 and NOTE4C | Both boards booted the new binaries and each passed 100 USB comparisons. Their complete frames matched the pre-update frames. |
| Repeat build | Both rebuilt images differed from the installed images only in the embedded clock value, ELF digest, image checksum and image digest. |

The [hardware report](hardware.md#december-26-2026-hardware-update) details both installations. The December 24 results use the earlier compiler.

## Weekly review

From a current Tinta checkout, run the read-only check with Python 3, Git and curl.

```sh
./scripts/blood_review.py
```

It reads public GitHub metadata and Git refs. It checks the fork's parent and default branch, the official release tag and Apple Silicon download digest, the port commit and the two base branches. It runs on demand. There is no schedule, automatic merge or device update.

To see which files would conflict, give the command a full clone of the fork containing the pinned port. Use Git 2.38 or newer. The preview fetches missing commit objects and computes a merge tree for any new release and for upstream development. It leaves branches, the index and working files untouched.

```sh
./scripts/blood_review.py --preview ../blood-esp32
```

| Exit | Meaning | Next step |
| --- | --- | --- |
| 0 | The release and port match Tinta's pins | Review any separate change on `dev`. A clean merge still needs build tests. |
| 1 | The check could not verify the release, checkout or fork | Read the error. Keep the current pins until the discrepancy is explained. |
| 2 | A newer release is available, even if the preview also found conflicts | Inspect the release and prepare a candidate. |
| 3 | The pinned release matches, but `--preview` found conflicts with `dev` | Review each listed file before trying a development build. |

### Three branches in [the fork](https://github.com/cardotrejos/blood-esp32)

| Branch | Role |
| --- | --- |
| [`dev`](https://github.com/cardotrejos/blood-esp32/tree/dev) | An unmodified snapshot of [Blood development](https://github.com/anomalyco/blood/tree/dev). It can move ahead of a release. |
| [`upstream-release`](https://github.com/cardotrejos/blood-esp32/tree/upstream-release) | The exact commit of the official release tested with this port. This is the base of [the draft PR](https://github.com/cardotrejos/blood-esp32/pull/1). |
| [`feat/xtensa-esp32s3`](https://github.com/cardotrejos/blood-esp32/tree/feat/xtensa-esp32s3) | The default branch. Contains the ESP32-S3 compiler and its bootstrap history. |

## Test the pinned port

Use a full fork clone alongside Tinta. Install the [Mac and ESP-IDF prerequisites](installation.md) first. On an Apple Silicon Mac, run these commands from Tinta.

```sh
git clone https://github.com/cardotrejos/blood-esp32.git ../blood-esp32
git -C ../blood-esp32 switch --detach "$(cat scripts/blood-revision)"
./scripts/blood_review.py --verify ../blood-esp32
```

The verification command refuses a dirty compiler checkout or an unexpected commit. It checks the source history, builds the ESP Timer example and the display engine, runs compiler tests and type-checks each changed Blood source. It then runs Tinta's Blood and Swift tests, checks the protocol adapter with sanitizers, builds both ESP-IDF images and tests the installer in RAM. It stops on a failed command. Allow time for a full compiler build and native tests on the first run.

### Execute Xtensa code without a board

For a stronger check, install [Espressif's Xtensa QEMU](https://docs.espressif.com/projects/esp-idf/en/stable/esp32s3/api-guides/tools/qemu.html) with the ESP32-S3 machine. With ESP-IDF activated, `python "$IDF_PATH/tools/idf_tools.py" install qemu-xtensa` installs the emulator. Restart the IDF environment after installation.

```sh
./scripts/blood_review.py --verify ../blood-esp32 --qemu
```

The emulator boots a small ESP-IDF test image linked with the same Xtensa library as the two firmware builds. For each of 100 inputs it compares the timer state, daily edition and CRC32 of both a monochrome and a four-ink buffer against the Apple build. Cases include every timer duration, the 6 a.m. boundary, the 32-print cycle and the largest 32-bit timestamp. The test uses synthetic frames. Serial output stays in `build/qemu/serial.log`.

To repeat only this test with the normal pinned compiler, run `./scripts/firmware.sh qemu`. The emulator does not measure panel quality, physical button behavior, Bluetooth or battery life. See [hardware validation](hardware.md) for the separate board tests.

## Prepare a new release

1. In a full fork checkout, set the `upstream` remote to `https://github.com/anomalyco/blood.git`. Fetch its `dev` branch and the specific official tag. Confirm that the tag resolves to the source commit shown by the review command. Inspect upstream changes before building.
2. Run the merge preview from Tinta. Inspect each listed file in the fork. Check for upstream code that moved to another package or was retired.
3. Start a candidate branch from the existing port. Merge the release tag, preserve the upstream workflow files and resolve changes in the live compiler paths. Keep the bootstrap source reachable in Git. The [target guide](https://github.com/cardotrejos/blood-esp32/blob/feat/xtensa-esp32s3/docs/esp32s3.md#build-the-compiler) explains the two compiler stages. For a new seed, adapt the intermediate validator to the release before building the final five-variant compiler. Keep bootstrap-only behavior out of the final tree.
4. In a Tinta candidate branch, update [the release pin](../scripts/blood-release) with the version, source commit and macOS arm64 archive SHA-256. Set [the bootstrap](../scripts/blood-bootstrap-revision) and [the port](../scripts/blood-revision) to their full commit IDs. Refresh attribution and verify the library headers.
5. Run the verification command against the committed candidate, preferably with `--qemu`. Compare compiler checks and lint findings with the unmodified release. Review any changes in code size, task stacks, exported symbols and sample results. Record physical testing separately.
6. After review, fast-forward `upstream-release` and `feat/xtensa-esp32s3` together in the fork, then publish the matching Tinta pins. Refresh `dev` separately by fast-forward only. Repeat the read-only check from the published checkout.

If a check fails, leave the published branches and pins in place. To recover an earlier known build, use its Tinta commit in a separate checkout and follow the same build instructions. The [installation and recovery guide](installation.md) covers physical devices.
