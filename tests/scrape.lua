-- Stands in for prometheus-node-exporter-lua: prints what the collector
-- reports, with the labels in a fixed order.
function metric(name, kind)
  print("# TYPE " .. name .. " " .. kind)
  return function(labels, value)
    print(('%s{interface="%s",peer="%s"} %s'):format(name, labels.interface, labels.peer, value))
  end
end

dofile("wireguard.lua").scrape()
