{ ... }:
{
  flake.modules.homeManager.git = {
    programs.git = {
      enable = true;
      settings.user = {
        name = "noahhhx";
        email = "noahhh@tuta.com";
      };
    };
  };
}
