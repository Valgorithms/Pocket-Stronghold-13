#!/bin/bash

#Run this in the repo root after compiling
#First arg is path to where you want to deploy
#creates a work tree free of everything except what's necessary to run the game

#second arg is working directory if necessary
if [[ $# -eq 2 ]] ; then
  cd $2
fi

mkdir -p \
    $1/_maps \
    $1/icons/runtime \
    $1/sound/runtime \
	$1/icons \
    $1/strings \
    $1/tgui/public \
    $1/tgui/packages/tgfont/dist \
    $1/tgui/packages/tgfont/static \
    $1/html/font-awesome

if [ -d ".git" ]; then
  mkdir -p $1/.git/logs
  cp -r .git/logs/* $1/.git/logs/
fi

cp tgstation.dmb tgstation.rsc $1/
cp -r _maps/* $1/_maps/
cp -r icons/runtime/* $1/icons/runtime/
cp -r sound/runtime/* $1/sound/runtime/
cp -r strings/* $1/strings/
cp -r icons/* $1/icons/
cp -r tgui/public/* $1/tgui/public/
cp -r tgui/packages/tgfont/dist/* $1/tgui/packages/tgfont/dist/
cp -r tgui/packages/tgfont/static/* $1/tgui/packages/tgfont/static/
cp -r html/font-awesome/* $1/html/font-awesome/
# The panel with the commands is read from disk while the game runs
cp html/statbrowser.html html/statbrowser.js html/statbrowser.css $1/html/

#remove .dm files from _maps

#this regrettably doesn't work with windows find
#find $1/_maps -name "*.dm" -type f -delete

#dlls on windows
if [ "$(uname -o)" = "Msys" ]; then
	cp ./*.dll $1/
fi

# Optional content-hashed asset packing & manifest sync (opt-in via ASSET_PACK_OUT).
# Serve packs/* and ui/* with: Cache-Control: public, max-age=31536000, immutable
# Serve manifest.json with:   Cache-Control: no-cache
# BYOND 516 TLS note: verify Dream Seeker preload_rsc .zip downloads on https:// endpoints (TLS 1.2+).
if [ -n "${ASSET_PACK_OUT:-}" ]; then
	if [ ! -f "core/tools/assets/build_packs.py" ] || [ ! -f "config/assets.json" ]; then
		echo "ERROR: ASSET_PACK_OUT is set, but core/tools/assets/build_packs.py or config/assets.json is missing (run: git submodule update --init core)." >&2
		exit 1
	fi
	PY_BIN="${PYTHON_BIN:-python3}"
	PACK_ARGS=(--config config/assets.json --root . --out-dir "$ASSET_PACK_OUT" --clean)
	if [ -n "${ASSET_PACK_BASE_URL:-}" ]; then
		PACK_ARGS+=(--base-url "$ASSET_PACK_BASE_URL")
		case "$ASSET_PACK_BASE_URL" in
			https://*)
				echo "WARNING: BYOND 516 preload_rsc .zip URLs over HTTPS require TLS 1.2 compatibility; verify Dream Seeker downloads." >&2
				;;
		esac
	fi
	if ! "$PY_BIN" core/tools/assets/build_packs.py "${PACK_ARGS[@]}"; then
		echo "ERROR: asset pack build failed; keeping existing deployed manifest unchanged." >&2
		exit 1
	fi
	if [ ! -s "$ASSET_PACK_OUT/manifest.json" ]; then
		echo "ERROR: asset pack build produced no manifest at $ASSET_PACK_OUT/manifest.json." >&2
		exit 1
	fi
	MANIFEST_DEST="${ASSET_MANIFEST_DEST:-$1/data/assets/manifest.json}"
	MANIFEST_TMP="${MANIFEST_DEST}.$$.tmp"
	if ! mkdir -p "$(dirname "$MANIFEST_DEST")"; then
		echo "ERROR: could not create manifest directory for $MANIFEST_DEST." >&2
		exit 1
	fi
	if ! cp "$ASSET_PACK_OUT/manifest.json" "$MANIFEST_TMP" || [ ! -s "$MANIFEST_TMP" ]; then
		rm -f "$MANIFEST_TMP"
		echo "ERROR: failed to stage manifest copy to $MANIFEST_TMP." >&2
		exit 1
	fi
	if ! mv -f "$MANIFEST_TMP" "$MANIFEST_DEST"; then
		rm -f "$MANIFEST_TMP"
		echo "ERROR: failed to publish manifest to $MANIFEST_DEST." >&2
		exit 1
	fi
fi
