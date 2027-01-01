#!/bin/bash

mkdir -p public/assets
cd public/assets

# Remove old firmware files
rm -rf firmware backpack

# Download main ELRS firmware, for each tagged version
mkdir -p firmware
cd firmware
curl -L -o index.json https://artifactory.expresslrs.org/ExpressLRS/index.json
LATEST_RC_TAG=$(jq -r '.tags | keys[] | select(test("-RC[0-9]+$"))' index.json | sort -V | tail -n1)
jq --arg latest_rc "$LATEST_RC_TAG" '.tags |= with_entries(select((.key | test("-RC[0-9]+$") | not) or .key == $latest_rc))' index.json > index.filtered.json
mv index.filtered.json index.json
# Branch builds are left out for now to keep the site under the GitHub Pages 1GB limit
# for HASH in `cat index.json | jq '.tags,.branches | values[]' | sed 's/\"//g' | sort -ru` ; do
jq '.branches = {}' index.json > index.tags.json && mv index.tags.json index.json
for HASH in `cat index.json | jq '.tags | values[]' | sed 's/\"//g' | sort -ru` ; do
    curl -L -o firmware.zip "https://artifactory.expresslrs.org/ExpressLRS/$HASH/firmware.zip"
    mkdir $HASH
    cd $HASH
    unzip -q ../firmware.zip
    mv firmware/* .
    rm -rf firmware
    cd ..
    rm firmware.zip
done

# Replace the ESP32 TX firmware of the 4.x releases with our builds that add raw channels to the BLE Joystick
# (ExpressLRS/ExpressLRS#3950). manifest.json maps the release tag to the commit of our build. That commit is used as
# the folder name, so browsers never mix up cached official firmware with ours.
BLE_RAW_URL=${BLE_RAW_URL:-https://github.com/MakeSomeFakeNews/ExpressLRS/releases/download/ble-raw}
curl -fL -o ble-raw.json "$BLE_RAW_URL/manifest.json" || exit 1
for TAG in `jq -r 'keys[]' ble-raw.json` ; do
    OFFICIAL=`jq -r --arg t "$TAG" '.tags[$t] // empty' index.json`
    PATCHED=`jq -r --arg t "$TAG" '.[$t]' ble-raw.json`
    [ -d "$OFFICIAL" ] || { echo "No official firmware for $TAG"; exit 1; }
    curl -fL -o patched.zip "$BLE_RAW_URL/$TAG.zip" || exit 1
    rm -rf patched && mkdir patched && unzip -q patched.zip -d patched || exit 1
    mv "$OFFICIAL" "$PATCHED"
    for TARGET in "$PATCHED"/{LBT,FCC}/Unified_ESP32*_TX ; do
        NEW="patched/${TARGET#*/}"
        [ -f "$NEW/firmware.bin" ] || { echo "No patched firmware for $TAG $TARGET"; exit 1; }
        rm -rf "$TARGET" && mv "$NEW" "$TARGET"
    done
    jq --arg t "$TAG" --arg h "$PATCHED" '.tags[$t] = $h | .bleRaw += [$h]' index.json > index.patched.json && mv index.patched.json index.json
    rm -rf patched patched.zip
done
rm ble-raw.json

# Download the published hardware targets into the `firmware` directory
mkdir hardware
cd hardware
curl -L -o hardware.zip https://artifactory.expresslrs.org/ExpressLRS/hardware.zip
unzip -q hardware.zip
rm hardware.zip

# Download backpack firmware, for each tagged version
cd ../..
mkdir -p backpack
cd backpack
curl -L -o index.json https://artifactory.expresslrs.org/Backpack/index.json
# Branch builds are left out for now to keep the site under the GitHub Pages 1GB limit
# for HASH in `cat index.json | jq '.tags,.branches | values[]' | sed 's/"//g' | sort -ru` ; do
MASTER=`jq -r '.branches.master' index.json`
jq '.branches = {}' index.json > index.tags.json && mv index.tags.json index.json
for HASH in `cat index.json | jq '.tags | values[]' | sed 's/"//g' | sort -ru` ; do
    curl -L -o firmware.zip "https://artifactory.expresslrs.org/Backpack/$HASH/firmware.zip"
    mkdir $HASH
    cd $HASH
    unzip -q ../firmware.zip
    mv firmware/* .
    rm -rf firmware
    cd ..
    rm firmware.zip
done

# The backpack hardware list comes from master; fetch it without keeping the master build
# MASTER=`grep '"master"' index.json | sed 's/.*: "\([^"]*\)".*/\1/'`
# cp -r $MASTER/hardware .
curl -L -o firmware.zip "https://artifactory.expresslrs.org/Backpack/$MASTER/firmware.zip"
unzip -q firmware.zip 'firmware/hardware/*'
mv firmware/hardware .
rm -rf firmware firmware.zip

# Download the latest ExpressLRS Lua scripts release
cd ..
rm -rf lua
mkdir -p lua
cd lua
LUA_TAG=`curl -sL -o /dev/null -w "%{url_effective}" https://github.com/ExpressLRS/Lua/releases/latest | sed "s|.*/||"`
curl -L -o expresslrs-lua.zip "https://github.com/ExpressLRS/Lua/releases/download/$LUA_TAG/expresslrs-lua-$LUA_TAG.zip"
curl -L -o expresslrs-lua-legacy.zip "https://github.com/ExpressLRS/Lua/releases/download/$LUA_TAG/expresslrs-lua-legacy.zip"
echo "{\"version\": \"$LUA_TAG\"}" > index.json
