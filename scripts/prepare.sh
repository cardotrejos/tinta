#!/usr/bin/env bash
# Apple Silicon host. All fetched toolchains stay in the ignored vendor directory.
set -euo pipefail
base="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$base"
cache="$base/vendor/ink-lab"
mkdir -p "$cache" build/native Kit/Native
cache="$(cd "$cache" && pwd -P)"
export PATH="$HOME/.cargo/bin:$PATH"
for cmd in git curl xcodebuild xcodegen rustup cargo cmake; do
  command -v "$cmd" >/dev/null || { echo "Falta $cmd" >&2; exit 1; }
done
checkout() {
  local dir="$cache/${1##*/}" id="$2"
  if [[ ! -d "$dir/.git" ]]; then
    git clone --no-checkout --depth 1 "https://github.com/$1.git" "$dir"
    git -C "$dir" fetch --depth 1 origin "$id"
    git -C "$dir" checkout -q --detach "$id"
  fi
  [[ "$(git -C "$dir" rev-parse HEAD)" == "$id" ]] || {
    echo "Revisión inesperada en $dir. Se conserva tu copia." >&2; exit 1;
  }
}
checkout OskarGroth/ZeroKit 0214052b68086297b876bdde1e4df96e17275bcb
checkout itopinion/zectrix-local-push-sdk 0dc44c31ba70ec0c2a558ec53de902663e45d3d3
checkout itopinion/zectrix-note4-epd-demo ca285c98ed0641f86780edb1f5ec77b0335fe649
blood="$cache/blood-dist/blood"
if [[ ! -x "$blood" ]]; then
  archive="blood-0.0.22-macos-arm64.tar.gz"
  curl -fsSL --proto '=https' --proto-redir '=https' --retry 3 \
    "https://github.com/anomalyco/blood/releases/download/v0.0.22/$archive" -o "$cache/$archive"
  echo "c25990eff1787df0a1be04a66173f5f46c32d0c9c90766ec3b28a70d6f17d5c4  $cache/$archive" | shasum -a 256 -c -
  mkdir -p "$cache/blood-dist"
  tar -xzf "$cache/$archive" -C "$cache/blood-dist"
fi
"$blood" --version | grep -q '^blood 0\.0\.22 '
export RUSTUP_HOME="$cache/rustup" RUSTUP_TOOLCHAIN=1.99.1
if [[ ! -d "$RUSTUP_HOME/toolchains/1.99.1-aarch64-apple-darwin/lib/rustlib/aarch64-apple-ios-sim" ]]; then
  rustup toolchain install 1.99.1 --profile minimal --target aarch64-apple-ios,aarch64-apple-ios-sim --no-self-update
fi
export CMAKE_POLICY_VERSION_MINIMUM=3.5 OPUS_STATIC=1 OPUS_NO_PKG=1
export IPHONEOS_DEPLOYMENT_TARGET=17.0 MACOSX_DEPLOYMENT_TARGET=15.0

native="$base/build/native"
make_bundle() {
  local product="$1" input="$2" stamp="$native/$1.sha"
  local hash
  hash="$(find "$input" -type f \( -name '*.rs' -o -name '*.blood' -o -name '*.h' -o -name 'Cargo.*' \) \
      -not -path '*/.blood/*' -not -path '*/target/*' | LC_ALL=C sort | xargs shasum -a 256 | \
      cat - scripts/prepare.sh | shasum -a 256 | cut -d' ' -f1)"
  if [[ -d "Kit/Native/$product.xcframework" && -f "$stamp" && "$(<"$stamp")" == "$hash" ]]; then return; fi
  local args=() sdk folder lib
  for sdk in macos-arm64 ios-arm64 ios-sim-arm64; do
    folder="$native/$product/$sdk"
    lib="$folder/lib$product.a"
    mkdir -p "$folder/headers/$product"
    echo "module $product { header \"$product.h\" export * }" > "$folder/headers/$product/module.modulemap"
    if [[ "$input" == Core || "$input" == Engine ]]; then
      local module=(tinta)
      if [[ "$input" == Engine ]]; then module=(paper --rt-prefix engine); fi
      (cd "$input" && "$blood" build "${module[@]}" --target "$sdk" --emit staticlib \
        --emit-header "$folder/headers/$product/$product.h" -o "$lib")
    else
      local triple
      case "$sdk" in
        macos-arm64) triple=aarch64-apple-darwin ;;
        ios-arm64) triple=aarch64-apple-ios ;;
        ios-sim-arm64) triple=aarch64-apple-ios-sim ;;
      esac
      cargo build --manifest-path Bridge/Cargo.toml --locked --release --target "$triple"
      cp "Bridge/target/$triple/release/libtinta_note4.a" "$lib"
      cp Bridge/TintaNote4.h "$folder/headers/$product/$product.h"
    fi
    args+=(-library "$lib" -headers "$folder/headers")
  done
  rm -rf "$native/$product.xcframework"
  xcodebuild -create-xcframework "${args[@]}" -output "$native/$product.xcframework"
  rm -rf "Kit/Native/$product.xcframework"
  mv "$native/$product.xcframework" Kit/Native/
  echo "$hash" > "$stamp"
}
make_bundle TintaPixels Core
make_bundle TintaPaper Engine
make_bundle TintaLAN Bridge
mkdir -p build/Notices
cp "$cache"/blood-dist/{LICENSE,THIRD-PARTY-NOTICES.md,UNICODE-LICENSE.txt} build/Notices/
cp "$cache/ZeroKit/LICENSE" build/Notices/ZeroKit.txt
cp "$cache/zectrix-local-push-sdk/LICENSE" build/Notices/Zectrix.txt
if [[ -f project.yml ]]; then xcodegen generate --spec project.yml; fi
