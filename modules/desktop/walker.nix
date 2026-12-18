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
      # switch adds. Restart it whenever the user's packages change. Walker
      # Requires= elephant, so sd-switch's stop of elephant also stops walker,
      # and only units it restarts come back. Give walker the same trigger.
      systemd.user.services =
        let
          restartOnPackageChange.Service.X-Restart-Triggers = [ "${config.home.path}" ];
        in
        {
          elephant = restartOnPackageChange;
          walker = restartOnPackageChange;
        };
    };
}
