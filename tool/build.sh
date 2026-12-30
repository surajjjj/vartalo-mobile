#!/bin/sh
# Usage: tool/build.sh apk|appbundle|ipa
set -e
cd "$(dirname "$0")/.."
[ -f config/app.json ] || { echo "First: cp config/app.example.json config/app.json"; exit 1; }
value() { sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" config/app.json; }
printf 'BRAND_BUNDLE_ID=%s\nBRAND_NAME=%s\n' "$(value APPLICATION_ID)" "$(value APP_NAME)" > ios/Flutter/Brand.xcconfig
case "$1" in
  apk) flutter build apk --release --target-platform android-arm,android-arm64 --dart-define-from-file=config/app.json ;;
  appbundle|ipa) flutter build "$1" --release --dart-define-from-file=config/app.json ;;
  *) echo "Usage: tool/build.sh apk|appbundle|ipa"; exit 1 ;;
esac
