{ inputs, ... }:
{
  flake.modules.homeManager.walker =
    { config, ... }:
    {
      imports = [ inputs.walker.homeManagerModules.default ];

      programs.walker = {
        enable = true;
        runAsService = true;
      };

      # Elephant indexes desktop entries at startup and misses entries that a
      # switch adds. Restart it whenever the user's packages change.
      systemd.user.services.elephant.Service.X-Restart-Triggers = [ "${config.home.path}" ];
    };
}
