# Keeping the ESP32-S3 port current

Tinta follows [published Blood releases](https://github.com/anomalyco/blood/releases). A new version is a candidate until it passes the compiler and device checks. A checkout builds the exact source revisions recorded in Git.

## December 26, 2026 verification

The [ESP32-S3 port at `1a706857`](https://github.com/cardotrejos/blood-esp32/commit/1a7068578750c743be972df563cf20e0a4785d06) incorporates [Blood v0.0.24](https://github.com/anomalyco/blood/releases/tag/v0.0.24). Upstream removed the old constant folding pass. The interpreter tests now cover all five OS tags, including WebAssembly (3) and bare metal (4).

| Check | Result |
| --- | --- |
| Compiler | The verification command passed 234 tests and type-checked all 130 changed Blood files. A separate run passed 17 targeted tests from the other nine changed test files. Coverage includes the bare-metal OS tag, the Xtensa jump buffer layout, volatile accesses, linking and OS services. |
| Upstream examples | All 16 official examples passed their checks and 52 tests with the port. |
| Lint | Blood's `ratchet-diff` reported zero new findings across those 130 files. The release reported 20 warnings and 1,454 suggestions. The port reported 19 warnings and 1,451 suggestions. Both raw lint runs exit with status 1. |
| Register access | Three separate local tests checked the compiler's handling of volatile operations. With Espressif Clang at `-O3`, each 8-, 16- or 32-bit read and write produced one access of the requested width. The compiler rejected both 64-bit operations before generating split accesses. |
| ESP Timer example | Both host tests passed. In a separate ESP32-S3 QEMU image the Blood export returned elapsed seconds from ESP-IDF and advanced after a delay. The WebAssembly build returned all nine preview values and had no imports. |
| Display engine | The C headers match the previous release. The engine has 15 little-endian ELF32 Xtensa objects. Both firmware images use 516 bytes of thread-local storage per task before alignment. |
| Firmware size | The NOTE4 image is 586,720 bytes and the NOTE4C image is 1,537,472 bytes. Compared with v0.0.23, each saves 6,880 bytes in the read-only data section. Each board retained the same set of linked Blood exports. |
| Emulated displays | The 100 timer, edition and frame checksum samples matched the Mac and both earlier ports. All six installer tests passed in memory. |
| Kit and protocol | All 12 Blood tests, eight Swift tests and 15 offline review and emulator tests passed. The C protocol adapter passed its tests under AddressSanitizer and UndefinedBehaviorSanitizer. The focus, gallery and pairing buffers matched the previous release byte for byte. |
| Apple builds | The macOS, unsigned iOS and simulator Release builds succeeded. Four interface tests passed on each of the iPhone and iPad simulators running 26.5, including light and dark appearance. We checked both modes in the captured frames. The resulting binaries require macOS 15 or iOS 17.4. |

The display checks above use QEMU. The latest [physical NOTE4 and NOTE4C tests](hardware.md#december-26-2026-hardware-update) used the [Blood v0.0.23 port](https://github.com/cardotrejos/tinta/blob/1d6b792402acd18d4112c58ee2c56db0483ce917/docs/blood.md#december-26-2026-verification).

## Weekly review

From a current Tinta checkout, run the read-only check with Python 3, Git and curl.

```sh
./scripts/blood_review.py
```

It reads public GitHub metadata and Git refs. It checks the fork's parent and default branch, the official release tag and Apple Silicon download digest, the port commit and the two base branches. It runs on demand. There is no schedule, automatic merge or device update.

To see which files would conflict, give the command a full clone of the fork containing the pinned port. Use Git 2.38 or newer. The preview fetches missing commit objects and computes a merge tree for any new release and for upstream development. It leaves branches, the index and working files untouched. It also flags tests that would move or disappear from the verification suite, even when Git reports a clean merge. Blood v0.0.24 retired `compiler/comptime/fold_index_tests.blood` this way.

```sh
./scripts/blood_review.py --preview ../blood-esp32
```

| Exit | Meaning | Next step |
| --- | --- | --- |
| 0 | The release and port match Tinta's pins | Review any separate change on `dev`. A clean merge still needs build tests. |
| 1 | The check could not verify the release, checkout or fork | Read the error. Keep the current pins until the discrepancy is explained. |
| 2 | A newer release is available, even if the preview also found conflicts | Inspect the release and prepare a candidate. |
| 3 | The release matches and the development preview found a conflict or a missing test | Review each listed file before trying a development build. |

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

The verification command stops before compilation if the checkout has local changes, the commit is unexpected or a required compiler test is missing. It checks the source history, builds the ESP Timer example and the display engine, runs compiler tests and type-checks each changed Blood source. It then runs Tinta's Blood and Swift tests, checks the protocol adapter with sanitizers, builds both ESP-IDF images and tests the installer in RAM. It stops on a failed command. Allow time for a full compiler build and native tests on the first run.

### Check the upstream examples

After verification, run Blood's examples with the same compiler and standard library. Start in Tinta and keep the fork at the pinned revision.

```sh
seed="$(./scripts/blood-seed.sh)"
port="$PWD/vendor/ink-lab/compiler-$(cat scripts/blood-revision)"
(
  cd ../blood-esp32 || exit 1
  unset BLOOD_CC BLOOD_CPU BLOOD_DB
  BLOOD_JOBS=3 BLOOD_STD_STORE="$port/sysroot" \
    "$seed/blood-dev" check-examples --blood "$port/blood"
)
```

This runs the examples in a temporary copy. A failure here can reveal a host regression even if both display builds succeed.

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
4. In a Tinta candidate branch, update [the release pin](../scripts/blood-release) with the version, source commit and macOS arm64 archive SHA-256. Set [the bootstrap](../scripts/blood-bootstrap-revision) and [the port](../scripts/blood-revision) to their full commit IDs. Refresh attribution and compare the generated headers. Check the minimum OS in Blood's Apple targets against [the app](../project.yml), [the Swift package](../Kit/Package.swift) and [the native build](../scripts/prepare.sh).
5. Run the verification command against the committed candidate, preferably with `--qemu`. Compare compiler checks and lint findings with the unmodified release. Review any changes in code size, task stacks, exported symbols and sample results. Record physical testing separately.
6. After review, fast-forward `upstream-release` and `feat/xtensa-esp32s3` together in the fork, then publish the matching Tinta pins. Refresh `dev` separately by fast-forward only. Repeat the read-only check from the published checkout.

If a check fails, leave the published branches and pins in place. To recover an earlier known build, use its Tinta commit in a separate checkout and follow the same build instructions. The [installation and recovery guide](installation.md) covers physical devices.

### Check Apple deployment targets

After `./scripts/prepare.sh`, inspect the minimum OS recorded in the actual object files. Run this from Tinta on a Mac.

```sh
for platform in ios-arm64 ios-sim-arm64; do
  for library in TintaPixels TintaPaper; do
    echo "$platform $library"
    xcrun otool -l "build/native/$library/$platform/lib$library.a" |
      awk '$1 == "minos" {print $2}' | sort -u
  done
done
```

Blood v0.0.24 emits iOS 17.4 for both device and simulator. An app linking these libraries needs a deployment target of at least 17.4. Check the linker output even when the build succeeds.
