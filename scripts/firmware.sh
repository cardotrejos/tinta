#!/usr/bin/env bash
# Builds only. The deployment tool verifies an individual device before writing.
set -eo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
model="${1:-}"
case "$model" in note4|note4c|qemu) ;; *) echo "Usage: $0 note4|note4c|qemu" >&2; exit 2 ;; esac
mkdir -p "$root/vendor/ink-lab"
cache="$(cd "$root/vendor/ink-lab" && pwd -P)"
idf="${IDF_PATH:-$HOME/esp/esp-idf-v5.5.5}"
if [[ ! -e "$idf/export.sh" ]]; then echo "ESP-IDF v5.5.5 missing. Set IDF_PATH." >&2; exit 1; fi
if [[ ! -x "$cache/idf-venv/bin/python" ]]; then
  uv venv --python 3.12 --seed "$cache/idf-venv"
  uv pip install --python "$cache/idf-venv/bin/python" -r "$idf/tools/requirements/requirements.core.txt" \
    -c "$HOME/.espressif/espidf.constraints.v5.5.txt" "esptool==4.14.0"
fi
if [[ "${SKIP_ASSETS:-0}" != "1" ]]; then
  "$root/scripts/prepare.sh"
  "$root/scripts/native.sh"
  if [[ "$model" != qemu ]]; then
    (cd "$root/Kit" && swift run tinta assets "$root/build/assets")
  fi
fi
export IDF_PYTHON_ENV_PATH="$cache/idf-venv"
source "$IDF_PYTHON_ENV_PATH/bin/activate"
source "$idf/export.sh" >/dev/null
local_time="$(python -c 'import datetime as d; print(int((d.datetime.now()-d.datetime(1970,1,1)).total_seconds()))')"
build="$root/build/$model"
mkdir -p "$build"
if [[ "$model" == qemu ]]; then
  # Prefer the IDF tool on PATH, then an optional project-local install.
  export PATH="$PATH:$cache/qemu-xtensa/bin"
  command -v qemu-system-xtensa >/dev/null || {
    echo "Install Espressif QEMU for Xtensa. See docs/blood.md." >&2
    exit 1
  }
  cd "$root/Firmware/tests/qemu"
  idf.py -B "$build" -D SDKCONFIG="$build/sdkconfig" build
  cd "$build"
  python -m esptool --chip=esp32s3 merge_bin --output=flash.bin --fill-flash-size=4MB @flash_args
  python "$root/scripts/compare_qemu.py"
  exit 0
fi
cd "$root/Firmware"
idf.py -B "$build" -D SDKCONFIG="$build/sdkconfig" \
  -D SDKCONFIG_DEFAULTS="sdkconfig.defaults;sdkconfig.$model" \
  -D TINTA_PANEL="$model" -D TINTA_BUILD_TIME="$local_time" build
