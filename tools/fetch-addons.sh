#!/bin/sh
# Downloads the two addons that the headset app needs into quest/addons/, and checks their
# SHA-256: the OpenXR Vendors plugin (3.1.2, the last for Godot 4.3) and Jolt, which works
# out how things fall and bump into each other. Run from the repo root.
set -eu
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p quest/addons

# fetch <name in quest/addons> <url> <sha256>
fetch() {
  echo "Downloading $1…"
  curl -fsSL -o "$tmp/$1.zip" "$2"
  echo "$3  $tmp/$1.zip" | shasum -a 256 -c -
  unzip -q "$tmp/$1.zip" -d "$tmp/$1"
  rm -rf "quest/addons/$1"
  cp -R "$(find "$tmp/$1" -type d -path "*addons/$1" | head -1)" quest/addons/
  echo "Installed to quest/addons/$1"
}

fetch godotopenxrvendors "https://github.com/GodotVR/godot_openxr_vendors/releases/download/3.1.2-stable/godotopenxrvendorsaddon.zip" 30713327d3343cb31f5da4d8c6f25d7e8511e662f720bcff6b1460cb148f3f43
fetch godot-jolt "https://github.com/godot-jolt/godot-jolt/releases/download/v0.15.0-stable/godot-jolt_v0.15.0-stable.zip" 08da76a0aa33cad63ffc58fa446148ebfbc791f2104ab0888ffade98a34b32a5

# Godot 4.3 hangs when its first import finds a new extension, so it's told beforehand.
mkdir -p quest/.godot
(cd quest && find addons -name '*.gdextension' | sort | sed 's|^|res://|' > .godot/extension_list.cfg)
