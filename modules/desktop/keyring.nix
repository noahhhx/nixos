{ ... }:
{
  flake.modules.nixos.keyring = {
    # The gnome-keyring module adds pam_gnome_keyring to the login stack, and
    # greetd's stack includes login, so the keyring unlocks at greeter login.
    services.gnome.gnome-keyring.enable = true;
  };
}
