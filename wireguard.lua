-- WireGuard collector for prometheus-node-exporter-lua, which loads every
-- file in /usr/lib/lua/prometheus-collectors/.
--
-- It runs inside uhttpd, so it starts no processes: it reads the file the
-- wireguard-metrics service writes. A file older than MAX_AGE seconds is
-- ignored, so a stopped service shows as missing metrics, not frozen ones.

local FILE = os.getenv("WIREGUARD_METRICS_FILE") or "/tmp/wireguard-metrics"
local MAX_AGE = 300

-- The exporter prints label values as they are.
local function escape(value)
  return (value:gsub("\\", "\\\\"):gsub('"', '\\"'))
end

local function scrape()
  local file = io.open(FILE, "r")
  if not file then
    return
  end
  local written = tonumber(file:read("*l") or "")
  if not written or os.time() - written > MAX_AGE then
    file:close()
    return
  end

  local peers = {}
  for line in file:lines() do
    local interface, peer, handshake, received, sent =
      line:match("^([^\t]+)\t([^\t]+)\t(%d+)\t(%d+)\t(%d+)$")
    if interface then
      peers[#peers + 1] = {
        labels = { interface = escape(interface), peer = escape(peer) },
        handshake = tonumber(handshake),
        received = tonumber(received),
        sent = tonumber(sent),
      }
    end
  end
  file:close()

  -- One metric at a time: its samples have to follow its TYPE line.
  local function output(name, kind, field)
    local sample = metric(name, kind)
    for _, peer in ipairs(peers) do
      sample(peer.labels, peer[field])
    end
  end
  output("wireguard_latest_handshake_seconds", "gauge", "handshake")
  output("wireguard_received_bytes_total", "counter", "received")
  output("wireguard_sent_bytes_total", "counter", "sent")
end

return { scrape = scrape }
