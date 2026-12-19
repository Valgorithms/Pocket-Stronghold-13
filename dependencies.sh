#!/bin/sh

#Project dependencies file
#Final authority on what's required to fully build the project

# byond version
export BYOND_MAJOR=516
export BYOND_MINOR=1690
# SHA-256 of the community mirror's zips for that build (tools/ci/install_byond.sh, download_byond.sh)
export BYOND_LINUX_SHA256=b26127cbf8888152bf4c75fc864b499b44c01f8207a1657909a930df56b9f9e6
export BYOND_WINDOWS_SHA256=3cf244cddb7fd2a66277c0f68c202c8af68089ca2ee70931d7ee4c3925db810d

#rust_g git tag
export RUST_G_VERSION=7.1.0
# SHA-256 of that release's librust_g.so
export RUST_G_SHA256=af4bd8796db635c0684976b73f68dfe3252e0b7e2bc336d516cba1e19bf4ce5b

#dflib
export DFLIB_VERSION=0.1
# SHA-256 of that release's libdflib.so
export DFLIB_SHA256=0c2c1cb4909ebedbf2e19ad967b280d50c110f15233067ee6dfcf54ac71c9de7

# Bun version
export BUN_VERSION=1.2.16

#node version
export NODE_VERSION=22
export NODE_VERSION_PRECISE=22.11.0

# byond-devtools commit (storey map converter, tools/build/lib/storeys.js)
export BYOND_DEVTOOLS_VERSION=199215ec20a03bbab47d15ef0d750f2c57c3173d

# SpacemanDMM git tag
export SPACEMAN_DMM_VERSION=suite-1.11

# mdBook for the player wiki (wiki/, tools/pages/build.py)
export MDBOOK_VERSION=0.4.52
# SHA-256 of that release's x86_64 Linux tarball and Windows zip
export MDBOOK_LINUX_SHA256=c0b903f01dd8f4edc644372ad2b80b1fdddd12552d37b6a098657cbd8eddd768
export MDBOOK_WINDOWS_SHA256=33510a5745c593e06f4b8e21f531d9204c6f4444846b4bd57994e82a7bdfec98

# Python version for mapmerge and other tools
export PYTHON_VERSION=3.9.0
