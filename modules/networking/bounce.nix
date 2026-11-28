# Lets bounce speakers on the LAN find and join a bounce-server run on this
# host: mDNS queries (UDP 5353) and the session port (TCP 7700). The HTTP
# API (TCP 7701) stays closed, since it controls the whole system and has
# no authentication. Open on every interface because the LAN arrives over
# Wi-Fi or a USB Ethernet adapter whose kernel name is not stable. The Pi
# USB link is trusted separately in pi-usb-link.nix.
{
  flake.modules.nixos.bounce = {
    networking.firewall = {
      allowedUDPPorts = [ 5353 ];
      allowedTCPPorts = [ 7700 ];
    };
  };
}
