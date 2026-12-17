#!/bin/bash
# BYOND comes from the community mirror (byond-builds.dm-lang.org); byond.com refuses automated downloads.
set -euo pipefail
source dependencies.sh
echo "Downloading BYOND version $BYOND_MAJOR.$BYOND_MINOR"
curl -fsSL "https://byond-builds.dm-lang.org/$BYOND_MAJOR/$BYOND_MAJOR.${BYOND_MINOR}_byond.zip" -o C:/byond.zip
echo "${BYOND_WINDOWS_SHA256}  C:/byond.zip" | sha256sum -c -
