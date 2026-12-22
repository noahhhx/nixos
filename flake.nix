{
  description = "NixOS configuration following the Dendritic pattern";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    import-tree.url = "github:denful/import-tree";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixos-hardware.url = "github:NixOS/nixos-hardware";

    pi-shop = {
      url = "github:noahhhx/pi-shop";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    wlctl = {
      url = "github:aashish-thapa/wlctl";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    elephant = {
      url = "github:abenz1267/elephant";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    walker = {
      url = "github:abenz1267/walker";
      inputs.elephant.follows = "elephant";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    eoscam = {
      url = "github:noahhhx/eoscam";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    powr = {
      url = "github:noahhhx/powr";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    tool-leprechaun = {
      url = "github:noahhhx/tool-leprechaun";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # RuneLite plugin without a flake; modules/apps/mobcheck.nix builds it.
    mobcheck = {
      url = "github:xuanmn/MobCheck";
      flake = false;
    };

    # nixpkgs 26.05 ships umu 1.4.0, which can't fetch current GE-Proton
    # releases or the steamrt4 runtime that GE-Proton 11 needs.
    umu = {
      url = "github:Open-Wine-Components/umu-launcher/1.4.4?dir=packaging/nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    wrappers = {
      url = "github:nix-community/nix-wrapper-modules";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        (inputs.import-tree ./modules)

        inputs.flake-parts.flakeModules.modules
      ];
    };
}
