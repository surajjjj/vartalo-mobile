#!/bin/sh
# Makes every icon size from tool/icon/icon.png (1024 x 1024). Needs ImageMagick.
set -e
cd "$(dirname "$0")/.."
for f in android/app/src/main/res/mipmap-*dpi/ic_launcher.png ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png; do
  size=$(identify -format %wx%h "$f")
  convert tool/icon/icon.png -resize "$size!" -alpha off "$f"
done
