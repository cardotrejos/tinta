#!/usr/bin/env bash
# Print the verified Apple Silicon seed's directory. Keep the binary and
# bundled std-store together so older checkouts can reuse their own seed.
set -euo pipefail
cd "$(dirname "$0")/.."
read -r version source_commit digest < scripts/blood-release
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$source_commit" =~ ^[0-9a-f]{40}$ && "$digest" =~ ^[0-9a-f]{64}$ ]] || {
  echo "Invalid Blood release pin." >&2
  exit 1
}
mkdir -p vendor/ink-lab
cd vendor/ink-lab
dist="$(pwd -P)/blood-dist-$version"
if [[ ! -x "$dist/blood" || ! -s "$dist/std-store/sysroot.k2" ]]; then
  archive="blood-$version-macos-arm64.tar.gz"
  if [[ ! -f "$archive" ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 \
      "https://github.com/anomalyco/blood/releases/download/v$version/$archive" -o "$archive.part"
    echo "$digest  $archive.part" | shasum -a 256 -c - >&2
    mv "$archive.part" "$archive"
  else
    echo "$digest  $archive" | shasum -a 256 -c - >&2
  fi
  mkdir -p "$dist"
  tar -xzf "$archive" -C "$dist"
fi
if [[ "$("$dist/blood" --version)" != "blood $version "* || ! -s "$dist/std-store/sysroot.k2" ]]; then
  echo "Incomplete or mismatched Blood seed in $dist." >&2
  exit 1
fi
printf '%s\n' "$dist"
