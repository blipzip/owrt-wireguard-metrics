# owrt-wireguard-metrics

WireGuard peer metrics for Prometheus from an OpenWrt router: a collector for
[prometheus-node-exporter-lua](https://github.com/openwrt/packages/tree/master/utils/prometheus-node-exporter-lua),
which has none of its own.

| Metric | Type | |
| --- | --- | --- |
| `wireguard_latest_handshake_seconds` | gauge | Unix time of the peer's last handshake, 0 if never |
| `wireguard_received_bytes_total` | counter | Bytes received from the peer |
| `wireguard_sent_bytes_total` | counter | Bytes sent to the peer |

Each has two labels: `interface`, and `peer`, which is the peer's
`description` in `/etc/config/network`, else its section name, else the first
8 characters of its public key. Give each peer on an interface its own
description: Prometheus rejects duplicate series.

```
wireguard_latest_handshake_seconds{interface="wg0",peer="phone"} 1700000000
```

## Requirements

OpenWrt 25.12 or later for the apk; the scripts themselves don't depend on
the version. It needs `wireguard-tools` and `prometheus-node-exporter-lua`:

```sh
apk add wireguard-tools prometheus-node-exporter-lua
```

## Install

### As a package

Build it, which needs Docker:

```sh
packaging/apk/build.sh
```

Copy the `.apk` from `dist/` to the router and install it there. It is signed
with a throwaway key, hence `--allow-untrusted`; to avoid that, serve it from
a feed of your own with a signed index.

```sh
apk add --allow-untrusted ./owrt-wireguard-metrics-*.apk
```

### By hand

From a checkout (`scp -O` if the router has no SFTP server):

```sh
scp wireguard-metrics root@router:/usr/bin/
scp wireguard.lua root@router:/usr/lib/lua/prometheus-collectors/
scp wireguard-metrics.init root@router:/etc/init.d/wireguard-metrics
```

Then on the router:

```sh
chmod +x /usr/bin/wireguard-metrics /etc/init.d/wireguard-metrics
service wireguard-metrics enable
service wireguard-metrics start
service prometheus-node-exporter-lua restart
```

Either way, check it on the router, with the address and port the exporter
listens on:

```sh
wget -qO- http://127.0.0.1:9100/metrics | grep ^wireguard
```

A sysupgrade doesn't keep it: reinstall the package, or list the three files
in `/etc/sysupgrade.conf`.

## Alerting

A peer with a persistent keepalive shakes hands about every two minutes, so
an old handshake means the tunnel is down. A query on age returns nothing if
the metrics stop, so watch for that too:

```yaml
- alert: WireGuardHandshakeStale
  expr: time() - wireguard_latest_handshake_seconds > 300
  for: 5m
- alert: WireGuardMetricsMissing
  expr: absent(wireguard_latest_handshake_seconds)
  for: 15m
```

Peers without a keepalive, such as phones, go quiet whenever they're idle:
leave them out of the first rule.

## How it works

The `wireguard-metrics` service runs `wg show all dump` every minute and
writes `/tmp/wireguard-metrics`. The collector, `wireguard.lua`, only reads
that file, because collectors run inside uhttpd, where starting processes is
unreliable. It ignores a file more than 5 minutes old, so if the service
stops, the metrics disappear rather than freeze.

Private and preshared keys are never written to the file. The metrics do show
peer names and when each was last connected, so don't expose the exporter to
networks that shouldn't know.

## Development

`tests/run.sh` needs `lua5.1`; `SH="busybox sh" tests/run.sh` runs the script
under BusyBox, as on the router. Bumping `VERSION` on `main` publishes a
release.

## License

[MIT](LICENSE)
