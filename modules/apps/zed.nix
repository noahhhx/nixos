{ ... }:
{
  flake.modules.nixos.zed = {
    programs.zsh.shellAliases.zed = "zeditor";
  };

  flake.modules.homeManager.zed =
    { pkgs, ... }:
    {
      programs.zed-editor = {
        enable = true;
        # Settings and keymaps stay mutable: home-manager merges these into the
        # files Zed writes, so changes made in the UI survive.
        userSettings.project_panel.dock = "left";
        userKeymaps = [
          {
            context = "Workspace";
            bindings.ctrl-b = "workspace::ToggleLeftDock";
          }
        ];
      };

      home.packages = [
        # Zed's Nix extension expects its language server on PATH.
        pkgs.nil
      ];
    };
}
