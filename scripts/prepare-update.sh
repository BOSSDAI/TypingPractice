#!/bin/zsh
# Build a universal DMG and its signed Sparkle feed without publishing either file.
set -euo pipefail
cd "${0:A:h:h}"
tag=${1:?Usage: scripts/prepare-update.sh V2beta2}
[[ "$tag" =~ ^[A-Za-z0-9._-]+$ ]] || { echo 'Invalid release tag' >&2; exit 1; }

xcodebuild -quiet -scheme TypingPractice -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath DerivedData ONLY_ACTIVE_ARCH=NO ARCHS='arm64 x86_64' build

app="DerivedData/Build/Products/Release/打着玩儿跟打器.app"
tools="DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin"
account=BOSSDAI.TypingPractice
publicKey=$(plutil -extract SUPublicEDKey raw "$app/Contents/Info.plist")
if [[ "$("$tools/generate_keys" --account "$account" -p)" != "$publicKey" ]]; then
    echo 'The release signing key in Keychain must match SUPublicEDKey.' >&2
    exit 1
fi
codesign --verify --strict --deep "$app"
for arch in arm64 x86_64; do
    lipo "$app/Contents/MacOS/打着玩儿跟打器" -verify_arch "$arch"
done

output=$(mktemp -d "$PWD/DerivedData/$tag.XXXXXXXX")
mkdir "$output/disk"
ditto "$app" "$output/disk/${app:t}"
ln -s /Applications "$output/disk/Applications"
name="TypingPractice-$tag"
hdiutil create -quiet -format UDZO -volname "打着玩儿跟打器" -srcfolder "$output/disk" "$output/$name.dmg"
echo '<p>安装更新会自动重启跟打器。请先完成练习并保存正在编辑的文章。</p>' > "$output/$name.html"
"$tools/generate_appcast" --account "$account" --maximum-deltas 0 --embed-release-notes \
    --download-url-prefix "https://github.com/BOSSDAI/TypingPractice/releases/download/$tag/" "$output"
echo "DMG: $output/$name.dmg"
echo "Feed: $output/v2.xml"
