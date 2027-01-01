#!/bin/sh
# Builds the package in a throwaway Alpine container, into dist/. It is signed
# with a key made for that one build, so `apk add` needs --allow-untrusted
# unless a feed signs an index over it.
set -eu
cd "$(dirname "$0")/../.."
mkdir -p dist
docker run --rm -i -v "$PWD:/repo:ro" -v "$PWD/dist:/dist" alpine:3.20 sh -eu <<'BUILD'
apk update >/dev/null
apk add alpine-sdk sudo >/dev/null
adduser -D builder
addgroup builder abuild
echo 'builder ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/builder
mkdir /src
cp -a /repo/VERSION /repo/wireguard* /repo/packaging /src/
chown -R builder:builder /src
su builder -c '
	set -eu
	cd /src/packaging/apk
	abuild-keygen -a -i -n
	REPODEST=/tmp/packages abuild -r
'
find /tmp/packages -name '*.apk' -exec cp {} /dist/ \;
BUILD
ls -l dist/*.apk
