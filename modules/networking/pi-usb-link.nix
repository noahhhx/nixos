# Static IPv4 link to Raspberry Pi clients plugged in over USB (g_ether gadget).
# The Pi side is fixed at 10.12.0.2 with gadget MACs dev=02:b0:00:00:00:02 and
# host=02:b0:00:00:00:01; this host takes 10.12.0.1 on the interface carrying
# the host MAC. No DHCP runs on the link, so without this profile
# NetworkManager's default wired connection fails and tears the link down
# every 45 seconds.
# The interface is renamed to a fixed name so the firewall can trust it; its
# kernel name otherwise follows the USB port it is plugged into. Trusting it
# lets the Pi reach bounce-server (7700, 7701) and mDNS on this host.
let
  hostMac = "02:b0:00:00:00:01";
  iface = "piusb0";
in
{
  flake.modules.nixos.pi-usb-link = {
    systemd.network.links."10-pi-usb-link" = {
      matchConfig.MACAddress = hostMac;
      linkConfig.Name = iface;
    };
    networking.firewall.trustedInterfaces = [ iface ];

    networking.networkmanager = {
      # Don't create "Wired connection N" for the gadget; the profile below owns it.
      settings.main.no-auto-default = hostMac;

      ensureProfiles.profiles.pi-usb-link = {
        connection = {
          id = "pi-usb-link";
          type = "ethernet";
          autoconnect = true;
          autoconnect-priority = 100;
        };
        ethernet.mac-address = hostMac;
        ipv4 = {
          method = "manual";
          address1 = "10.12.0.1/24";
          # Never route internet traffic or DNS through the Pi.
          never-default = true;
          ignore-auto-dns = true;
        };
        ipv6.method = "link-local";
      };
    };
  };
}
