#!/bin/sh
# Runs the writer against stub `uci` and `wg` commands, then the collector
# against what it wrote. Needs lua5.1. SH picks the shell (default: sh).
set -eu
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
mkdir "$dir/bin"

cat >"$dir/bin/uci" <<'STUB'
#!/bin/sh
cat <<'OUT'
network.lan=interface
network.lan.description='not a peer'
network.wg0=interface
network.wg0.private_key='PRIVATE='
network.@wireguard_wg0[0]=wireguard_wg0
network.@wireguard_wg0[0].public_key='AAAAAAAAAAAAkey1='
network.@wireguard_wg0[0].description='Bob'\''s "old" \ phone'
network.peer_two=wireguard_wg0
network.peer_two.public_key='BBBBBBBBBBBBkey2='
network.@wireguard_wg0[2]=wireguard_wg0
network.@wireguard_wg0[2].public_key='CCCCCCCCCCCCkey3='
OUT
STUB
cat >"$dir/bin/wg" <<'STUB'
#!/bin/sh
printf 'wg0\tPRIVATE=\tPUB=\t51820\toff\n'
printf 'wg0\tAAAAAAAAAAAAkey1=\tPSK=\t192.0.2.1:51820\t10.0.0.2/32\t1700000000\t111\t222\t25\n'
printf 'wg0\tBBBBBBBBBBBBkey2=\t(none)\t(none)\t10.0.0.3/32\t0\t0\t0\toff\n'
printf 'wg0\tCCCCCCCCCCCCkey3=\t(none)\t192.0.2.3:1\t10.0.0.4/32\t1700000001\t5\t6\toff\n'
STUB
chmod +x "$dir/bin/uci" "$dir/bin/wg"

export WIREGUARD_METRICS_FILE="$dir/out"
PATH="$dir/bin:$PATH" ${SH:-sh} ./wireguard-metrics

fail() { echo "FAIL: $1" >&2; exit 1; }
grep -qE 'PRIVATE|PSK' "$dir/out" && fail "a secret reached the file"
[ "$(find "$dir" -name 'out.*' | wc -l)" -eq 0 ] || fail "temporary files left behind"

lua5.1 tests/scrape.lua >"$dir/got"
cat >"$dir/want" <<'WANT'
# TYPE wireguard_latest_handshake_seconds gauge
wireguard_latest_handshake_seconds{interface="wg0",peer="Bob's \"old\" \\ phone"} 1700000000
wireguard_latest_handshake_seconds{interface="wg0",peer="peer_two"} 0
wireguard_latest_handshake_seconds{interface="wg0",peer="CCCCCCCC"} 1700000001
# TYPE wireguard_received_bytes_total counter
wireguard_received_bytes_total{interface="wg0",peer="Bob's \"old\" \\ phone"} 111
wireguard_received_bytes_total{interface="wg0",peer="peer_two"} 0
wireguard_received_bytes_total{interface="wg0",peer="CCCCCCCC"} 5
# TYPE wireguard_sent_bytes_total counter
wireguard_sent_bytes_total{interface="wg0",peer="Bob's \"old\" \\ phone"} 222
wireguard_sent_bytes_total{interface="wg0",peer="peer_two"} 0
wireguard_sent_bytes_total{interface="wg0",peer="CCCCCCCC"} 6
WANT
diff -u "$dir/want" "$dir/got" || fail "unexpected metrics"

sed -i "1s/.*/$(($(date +%s) - 301))/" "$dir/out"
[ -z "$(lua5.1 tests/scrape.lua)" ] || fail "a stale file was reported"
: >"$dir/out"
[ -z "$(lua5.1 tests/scrape.lua)" ] || fail "an empty file was reported"
rm "$dir/out"
[ -z "$(lua5.1 tests/scrape.lua)" ] || fail "a missing file was reported"
echo "ok"
