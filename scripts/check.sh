#!/usr/bin/env bash
# The default suite never opens a USB port or a Bluetooth session.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-local}" in
  local|--usb) ;;
  *) echo "Usage: $0 [--usb]" >&2; exit 2 ;;
esac
./scripts/prepare.sh
tools="$(cd vendor/ink-lab && pwd -P)"
export BLOOD_JOBS="${BLOOD_JOBS:-4}"
unset BLOOD_CC BLOOD_STD_STORE BLOOD_CPU
for package in Core Engine; do
  (
    cd "$package"
    "$tools/blood-dist/blood" check .
    "$tools/blood-dist/blood" lint .
    "$tools/blood-dist/blood" test .
  )
done
engine=build/native/TintaPaper/macos-arm64
xcrun clang -fsanitize=address,undefined -std=c11 -Wall -Wextra -Werror \
  -IFirmware/main -I"$engine/headers/TintaPaper" \
  Firmware/tests/protocol_test.c Firmware/main/protocol.c "$engine/libTintaPaper.a" -o build/protocol_test
build/protocol_test
(
  cd Kit
  swift test --jobs 4
  if [[ "${1:-local}" == --usb ]]; then
    swift run tinta usb status
    swift run tinta usb verify
  fi
)
