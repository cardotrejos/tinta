#!/usr/bin/env bash
set -euo pipefail
mode="${1:-run}"
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
app="$root/build/Apple/Build/Products/Debug/Tinta.app"
binary="$app/Contents/MacOS/Tinta"
case "$mode" in
  run|--debug|debug|--logs|logs|--telemetry|telemetry|--verify|verify) ;;
  *) echo "Uso: $0 [run|--debug|--logs|--telemetry|--verify]" >&2; exit 2 ;;
esac
# Limit shutdown to a build from this checkout.
if [[ -e "$binary" ]]; then
  while IFS= read -r pid; do
    if [[ "$(ps -p "$pid" -o comm=)" == "$binary" ]]; then kill -TERM "$pid"; fi
  done < <(pgrep -x Tinta || true)
fi
./scripts/prepare.sh
xcodebuild -quiet -project Tinta.xcodeproj -scheme TintaStudio \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build/Apple build
case "$mode" in
  --debug|debug) exec lldb -- "$binary" ;;
esac
/usr/bin/open -n "$app"
case "$mode" in
  --logs|logs) exec /usr/bin/log stream --info --style compact --predicate 'process == "Tinta"' ;;
  --telemetry|telemetry) exec /usr/bin/log stream --info --style compact --predicate 'subsystem == "studio.tinta.paper"' ;;
  --verify|verify)
    sleep 1
    for pid in $(pgrep -x Tinta || true); do
      if [[ "$(ps -p "$pid" -o comm=)" == "$binary" ]]; then
        echo "Tinta se está ejecutando."
        exit 0
      fi
    done
    echo "No se pudo confirmar el arranque de $app." >&2; exit 1 ;;
esac
