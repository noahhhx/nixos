{ ... }:
{
  flake.modules.nixos.obs = {
    programs.obs-studio = {
      enable = true;
      # The virtual camera loads v4l2loopback with its own options, which
      # conflict with the eoscam loopback device. Recording doesn't need it.
      enableVirtualCamera = false;
    };
  };
}
