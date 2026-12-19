#!/bin/bash
# Run after `make package` in the ClickPod folder. Builds ClickPod.ipa from the staged .app
set -e
APP=$(find .theos/_ -type d -name ClickPod.app | head -1)
[ -z "$APP" ] && { echo "ClickPod.app not found - run 'make package' first"; exit 1; }
rm -rf ipa_tmp ClickPod.ipa
mkdir -p ipa_tmp/Payload
cp -R "$APP" ipa_tmp/Payload/
(cd ipa_tmp && zip -qr ../ClickPod.ipa Payload)
rm -rf ipa_tmp
echo "Created ClickPod.ipa"
