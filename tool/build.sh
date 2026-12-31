#!/bin/sh
# Usage: tool/build.sh apk|appbundle|ipa|ios [more options for flutter build]
# "brand" only writes the name and bundle id for Xcode.
set -e
cd "$(dirname "$0")/.."
[ -f config/app.json ] || { echo "First: cp config/app.example.json config/app.json"; exit 1; }
value() { sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" config/app.json; }
{
  echo "BRAND_BUNDLE_ID=$(value APPLICATION_ID)"
  echo "BRAND_NAME=$(value APP_NAME)"
  # An app without Firebase needs no push permission from Apple, and signing fails when it asks for one it does not have.
  if [ -n "$(value FIREBASE_IOS_APP_ID)" ]; then echo "BRAND_ENTITLEMENTS=Runner/Runner.entitlements"; fi
} > ios/Flutter/Brand.xcconfig
what=$1
[ $# -gt 0 ] && shift
case "$what" in
  brand) ;;
  apk) flutter build apk --release --target-platform android-arm,android-arm64 --dart-define-from-file=config/app.json "$@" ;;
  appbundle|ipa|ios) flutter build "$what" --release --dart-define-from-file=config/app.json "$@" ;;
  *) echo "Usage: tool/build.sh apk|appbundle|ipa|ios"; exit 1 ;;
esac
