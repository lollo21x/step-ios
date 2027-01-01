#!/bin/sh
# Richiede Xcode 26.2 o successivo e XcodeGen (brew install xcodegen)
set -e
xcodegen generate
xcodebuild -project Step.xcodeproj -scheme Step -configuration Release -sdk iphoneos -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
rm -rf Payload Step.ipa
mkdir Payload
cp -R build/Build/Products/Release-iphoneos/Step.app Payload/
zip -qr Step.ipa Payload
echo "Creato Step.ipa"
