#!/usr/bin/env bash
# The compiler-only path needs no Swift project, Rust bridge or board SDK.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p vendor/ink-lab
cd vendor/ink-lab
if [[ ! -x blood-dist/blood ]]; then
  archive="blood-0.0.22-macos-arm64.tar.gz"
  digest="c25990eff1787df0a1be04a66173f5f46c32d0c9c90766ec3b28a70d6f17d5c4"
  if [[ ! -f "$archive" ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 \
      "https://github.com/anomalyco/blood/releases/download/v0.0.22/$archive" -o "$archive.part"
    echo "$digest  $archive.part" | shasum -a 256 -c -
    mv "$archive.part" "$archive"
  else
    echo "$digest  $archive" | shasum -a 256 -c -
  fi
  mkdir -p blood-dist
  tar -xzf "$archive" -C blood-dist
fi
./blood-dist/blood --version | grep -q '^blood 0\.0\.22 '
