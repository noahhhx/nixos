{
  inputs,
  ...
}:
{
  flake.modules.nixos.framework =
    { pkgs, ... }:
    {
      imports = [ inputs.nixos-hardware.nixosModules.framework-amd-ai-300-series ];

      hardware.graphics.enable = true;
      hardware.amdgpu.initrd.enable = true;

      services.power-profiles-daemon.enable = true;

      # The MT7925's throughput and latency degrade badly with powersave on.
      networking.networkmanager = {
        enable = true;
        wifi.powersave = false;
      };
      hardware.bluetooth = {
        enable = true;
        powerOnBoot = true;
      };

      services.fprintd.enable = false;

      services.fwupd.enable = true;

      services.udev.extraRules = ''
        # The Logitech USB receiver in the EPOMAKER keyboard's USB passthrough
        # port wakes the laptop seconds after every suspend. It is not allowed to
        # wake the machine.
        ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="046d", ATTR{idProduct}=="c547", ATTR{power/wakeup}="disabled"

        # The xHCI controller 1022:151e serves only the unused Goodix fingerprint
        # reader; its ports have no physical connector. On 6.18 it can fail to
        # resume ("xHC restore state timeout", "HC died"), which wedges a
        # hub_event worker and makes every later suspend fail in a loop. Keep it
        # driverless so no resume path runs; it stays runtime-suspended in D3cold.
        ACTION=="add", SUBSYSTEM=="pci", ATTR{vendor}=="0x1022", ATTR{device}=="0x151e", ATTR{driver_override}="none"
        ACTION=="add|bind", SUBSYSTEM=="pci", ATTR{vendor}=="0x1022", ATTR{device}=="0x151e", DRIVER=="xhci_hcd", RUN+="${pkgs.runtimeShell} -c 'echo %k > /sys/bus/pci/drivers/xhci_hcd/unbind'"
      '';

      zramSwap = {
        enable = true;
        algorithm = "zstd";
        memoryPercent = 100;
      };
    };
}
