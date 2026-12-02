{
  inputs,
  ...
}:
{
  flake.modules.nixos.framework =
    { pkgs, ... }:
    {
      imports = [ inputs.nixos-hardware.nixosModules.framework-amd-ai-300-series ];

      # Newer kernels carry later Strix Point xHCI, IOMMU, and s2idle fixes.
      boot.kernelPackages = pkgs.linuxPackages_latest;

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

      # The xHCI controller 1022:151e serves only the unused Goodix fingerprint
      # reader; its ports have no physical connector. On 6.18 it can fail to
      # resume ("xHC restore state timeout", "HC died"), which wedges a
      # hub_event worker and makes every later suspend fail in a loop. Bind it
      # to vfio-pci instead of xhci_pci: no xHCI resume path runs, and vfio-pci
      # runtime-suspends the idle device to D3, unlike leaving it driverless.
      boot.kernelParams = [ "vfio-pci.ids=1022:151e" ];
      boot.initrd.availableKernelModules = [ "vfio-pci" ];
      boot.extraModprobeConfig = "softdep xhci_pci pre: vfio-pci";

      services.fwupd.enable = true;

      services.udev.extraRules = ''
        # The Logitech USB receiver in the EPOMAKER keyboard's USB passthrough
        # port wakes the laptop seconds after every suspend. It is not allowed to
        # wake the machine.
        ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="046d", ATTR{idProduct}=="c547", ATTR{power/wakeup}="disabled"
      '';

      zramSwap = {
        enable = true;
        algorithm = "zstd";
        memoryPercent = 100;
      };
    };
}
