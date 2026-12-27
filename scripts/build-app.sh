#!/bin/zsh
# Builds dist/PocketShelf.app and a zip of it, for Apple silicon Macs on macOS 11 or later.
set -euo pipefail
cd "${0:A:h}/.."
# SwiftPM raises the deployment target to macOS 12 and records an old SDK, which
# would shut out macOS 11 and turn off Liquid Glass. So call the compiler directly.
out=.build/app
rm -rf "$out"
mkdir -p "$out"
flags=(-O -wmo -swift-version 6 -target arm64-apple-macos11.0 -sdk "$(xcrun --sdk macosx --show-sdk-path)"
  -file-prefix-map "$PWD=.")
xcrun swiftc "${flags[@]}" -parse-as-library -emit-library -static -emit-module -module-name PocketShelfCore \
  -emit-module-path "$out/PocketShelfCore.swiftmodule" -o "$out/libPocketShelfCore.a" Sources/PocketShelfCore/*.swift
xcrun swiftc "${flags[@]}" -parse-as-library -module-name PocketShelf -I "$out" -L "$out" -lPocketShelfCore \
  -Xlinker -rpath -Xlinker @executable_path/../Frameworks -o "$out/PocketShelf" Sources/PocketShelf/*.swift
build=$(vtool -show-build "$out/PocketShelf")
[[ $build == *"minos 11.0"* ]] || { echo "error: the app wouldn't open on macOS 11" >&2; exit 1 }
(( $(awk '$1 == "sdk" { print int($2) }' <<< "$build") >= 26 )) || { echo "error: Liquid Glass needs the macOS 26 SDK or later" >&2; exit 1 }
app=dist/PocketShelf.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/PocketShelf.iconset
cp "$out/PocketShelf" "$app/Contents/MacOS/"
strip -Sx "$app/Contents/MacOS/PocketShelf"
# macOS 11 has no Swift concurrency runtime of its own, so bring Apple's copy.
mkdir -p "$app/Contents/Frameworks"
lipo "$(dirname "$(xcrun -f swift)")/../lib/swift-5.5/macosx/libswift_Concurrency.dylib" -thin arm64 \
  -output "$app/Contents/Frameworks/libswift_Concurrency.dylib"
codesign --force --sign - "$app/Contents/Frameworks/libswift_Concurrency.dylib"
[[ -f .build/PocketShelf.icns ]] || {
  swift scripts/make-icon.swift .build/PocketShelf.iconset
  iconutil -c icns .build/PocketShelf.iconset -o .build/PocketShelf.icns
}
cp .build/PocketShelf.icns "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>PocketShelf</string>
  <key>CFBundleIdentifier</key><string>local.pocketshelf.app</string>
  <key>CFBundleName</key><string>PocketShelf</string>
  <key>CFBundleIconFile</key><string>PocketShelf</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.1</string>
  <key>CFBundleVersion</key><string>2</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
ditto -c -k --keepParent "$app" dist/PocketShelf-1.0.1.zip
echo "Built $app"
