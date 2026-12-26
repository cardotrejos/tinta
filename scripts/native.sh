#!/usr/bin/env bash
# Build the target-aware Blood compiler and the e-paper logic it emits.
# This script never opens a serial device.
set -euo pipefail
case "${1:-engine}" in
  engine|--example) ;;
  *) echo "Usage: $0 [--example]" >&2; exit 2 ;;
esac
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
mkdir -p vendor/ink-lab build/device build/Notices
cache="$(cd vendor/ink-lab && pwd -P)"
export BLOOD_JOBS="${BLOOD_JOBS:-6}"
clang_root="${ESP_CLANG_ROOT:-$cache/esp-clang}"
if [[ ! -x "$clang_root/bin/clang" ]]; then
  if [[ -n "${ESP_CLANG_ROOT:-}" ]]; then echo "Missing clang in $clang_root/bin." >&2; exit 1; fi
  version="esp-22.1.4_20260825"
  archive="clang-$version-aarch64-apple-darwin.tar.xz"
  if [[ ! -f "$cache/$archive" ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 \
      "https://github.com/espressif/llvm-project/releases/download/$version/$archive" -o "$cache/$archive.part"
    mv "$cache/$archive.part" "$cache/$archive"
  fi
  echo "2644010ec3da4a2db653dda99260c2a39d93625452e3bfb9e9b26c035b23e43c  $cache/$archive" | shasum -a 256 -c -
  mkdir -p "$clang_root"
  tar -xJf "$cache/$archive" --strip-components 1 -C "$clang_root"
fi
"$clang_root/bin/clang" --version | grep -q 'Espressif clang version 22.1.4'
if [[ -n "${TINTA_BLOOD:-}" ]]; then
  : "${BLOOD_STD_STORE:?Set BLOOD_STD_STORE for your TINTA_BLOOD compiler}"
  compiler="$TINTA_BLOOD"
  store="$BLOOD_STD_STORE"
else
  commit="$(cat scripts/blood-revision)"
  [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || { echo "Invalid Blood port revision." >&2; exit 1; }
  bootstrap="$(./scripts/blood-seed.sh)/blood"
  repo="${BLOOD_SOURCE:-$cache/blood-esp32}"
  if [[ ! -e "$repo/.git" ]]; then
    if [[ -n "${BLOOD_SOURCE:-}" ]]; then echo "No repository found in $repo." >&2; exit 1; fi
    git clone --no-checkout --depth 1 --branch feat/xtensa-esp32s3 https://github.com/cardotrejos/blood-esp32.git "$repo"
    git -C "$repo" fetch --depth 1 origin "$commit"
    git -C "$repo" checkout -q --detach "$commit"
  fi
  if [[ -z "${BLOOD_SOURCE:-}" && "$(git -C "$repo" rev-parse HEAD)" != "$commit" ]]; then
    if [[ -n "$(git -C "$repo" status --porcelain)" ]]; then
      echo "Local changes in Blood. Set BLOOD_SOURCE or save the changes before updating." >&2
      exit 1
    fi
    git -C "$repo" fetch --depth 1 origin "$commit"
    git -C "$repo" checkout -q --detach "$commit"
  fi
  if [[ -n "$(git -C "$repo" status --porcelain)" ]]; then
    echo "Use a clean Blood checkout or set TINTA_BLOOD and BLOOD_STD_STORE." >&2
    exit 1
  fi
  revision="$(git -C "$repo" rev-parse HEAD)"
  out="$cache/compiler-$revision"
  compiler="$out/blood"
  store="$out/sysroot"
  if [[ ! -f "$out/ready" || ! -x "$compiler" || ! -s "$store/sysroot.k2" ]]; then
    mkdir -p "$out"
    (
      cd "$repo"
      unset BLOOD_CC BLOOD_CPU
      export BLOOD_STD_STORE=0
      # The release knows four OS variants. Compile the strict five-variant
      # validator against its old standard library, then build the full fork.
      step="$(cat "$root/scripts/blood-bootstrap-revision")"
      [[ "$step" =~ ^[0-9a-f]{40}$ ]] || { echo "Invalid bootstrap revision." >&2; exit 1; }
      stage="$cache/bootstrap-$step"
      if [[ ! -x "$stage/blood" ]]; then
        if ! git cat-file -e "$step^{commit}" 2>/dev/null; then
          git fetch --depth 1 origin "$step"
        fi
        mkdir -p "$stage"
        # A source archive has no .git directory. Build it outside the
        # enclosing project so Blood v0.0.23 cannot select the wrong checkout.
        (
          seed_src="$(mktemp -d "${TMPDIR:-/tmp}/tinta-blood.XXXXXXXX")"
          trap 'rm -rf "$seed_src"' EXIT
          git archive "$step" | tar -xf - -C "$seed_src"
          cd "$seed_src"
          "$bootstrap" build --dev blood.drive.main -o "$stage/blood.next"
          mv "$stage/blood.next" "$stage/blood"
        )
      fi
      "$stage/blood" build --dev blood.drive.main -o "$compiler"
      "$compiler" build --std-store "$store"
    )
    touch "$out/ready"
  fi
fi
# Only the cross-build uses Espressif's clang and llvm-ar. First check the
# standalone example with the same compiler on the host, without IDF.
export BLOOD_STD_STORE="$store"
unset BLOOD_CC BLOOD_CPU
if [[ "${1:-engine}" == --example ]]; then
  (cd Examples/Uptime && "$compiler" check . && "$compiler" lint . && "$compiler" test .)
fi
export PATH="$clang_root/bin:$PATH" BLOOD_CC="$clang_root/bin/clang"
cp "$clang_root/LICENSE.txt" build/Notices/Espressif-LLVM.txt
if [[ "${1:-engine}" == --example ]]; then
  out="$root/build/uptime"
  mkdir -p "$out"
  (cd Examples/Uptime && "$compiler" build uptime --target esp32s3 --emit staticlib \
    --emit-header "$out/Uptime.h" -o "$out/libUptime.a")
  symbols="$(llvm-nm -g "$out/libUptime.a")"
  grep -q ' T tinta_uptime$' <<<"$symbols"
  grep -q ' U esp_timer_get_time$' <<<"$symbols"
  echo "build/uptime/libUptime.a · tinta_uptime → esp_timer_get_time"
  exit 0
fi
lib="$root/build/device/libTintaPaper.a"
header="$root/build/device/TintaPaper.h"
(cd Engine && "$compiler" build paper --target esp32s3 --emit staticlib --emit-header "$header" -o "$lib")
llvm-readelf -h "$lib" | awk '
  /Class:/ { if ($2 != "ELF32") bad++ }
  /Machine:/ { n++; if ($0 !~ /Xtensa/) bad++ }
  END { if (!n || bad) exit 1; print n, "ELF32 Xtensa objects" }'
symbols="$(llvm-nm --defined-only --extern-only "$lib")"
for symbol in paper_day paper_plate paper_focus paper_draw paper_code paper_size paper_sample; do
  grep -q " T $symbol$" <<<"$symbols" || { echo "Missing symbol $symbol" >&2; exit 1; }
done
