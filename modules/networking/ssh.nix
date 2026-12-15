{ ... }:
{
  flake.modules.homeManager.ssh =
    { config, ... }:
    {
      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings."*.ts.net".user = config.home.username;
      };
    };
}
