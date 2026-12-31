{
  inputs,
  lib,
  self,
  ...
}:
{
  perSystem =
    {
      pkgs,
      self',
      ...
    }:
    {
      packages = {
        zsh = inputs.wrappers.wrappers.zsh.wrap {
          inherit pkgs;
          runtimePkgs = [
            pkgs.carapace
            pkgs.devenv
            pkgs.fzf
          ];
          zshrc.content = ''
            source ${./devenv.zsh}

            if (( ''${+terminfo[smkx]} )) && (( ''${+terminfo[rmkx]} )); then
              function zle-line-init() { echoti smkx }
              function zle-line-finish() { echoti rmkx }
              zle -N zle-line-init
              zle -N zle-line-finish
            fi

            autoload -U compinit && compinit
            export CARAPACE_BRIDGES='zsh,fish,bash,inshellisense'
            zstyle ':completion:*' format $'\e[2;37mCompleting %d\e[m'
            source <(${lib.getExe pkgs.carapace} _carapace)
            zstyle ':completion:*' matcher-list 'm:{[:lower:]}={[:upper:]}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'

            autoload -U select-word-style
            select-word-style bash

            autoload -U up-line-or-beginning-search down-line-or-beginning-search
            zle -N up-line-or-beginning-search
            zle -N down-line-or-beginning-search
            bindkey "^[OA" up-line-or-beginning-search
            bindkey "^[OB" down-line-or-beginning-search

            bindkey "^[[1;5C" forward-word
            bindkey "^[[1;5D" backward-word
            bindkey "^[[3;5~" kill-word
            bindkey "^H" backward-kill-word

            source <(${lib.getExe pkgs.fzf} --zsh)

            setopt NO_CASE_GLOB

            if command -v ${lib.getExe pkgs.nix-your-shell} > /dev/null; then
              ${lib.getExe pkgs.nix-your-shell} -- zsh | source /dev/stdin
            fi

            eval "$(${lib.getExe self'.packages.oh-my-posh} init zsh)"

            # With hot reload, `devenv shell` redraws through its own terminal and
            # drops inline images (https://github.com/cachix/devenv/issues/3130).
            # The hook below calls this function too. `--reload` still opts in.
            devenv() {
              if [[ "$1" == shell && -z "''${argv[(r)--reload]}" ]]; then
                command devenv shell --no-reload "''${@:2}"
              else
                command devenv "$@"
              fi
            }
            eval "$(${lib.getExe pkgs.devenv} hook zsh)"

            typeset -ag precmd_functions
            if (( ! ''${precmd_functions[(I)__devenv_reload_apply]} )); then
              precmd_functions+=(__devenv_reload_apply)
            fi
            if (( ! ''${precmd_functions[(I)__devenv_restore_path]} )); then
              precmd_functions+=(__devenv_restore_path)
            fi
          '';
        };

        oh-my-posh = inputs.wrappers.wrappers.oh-my-posh.wrap {
          inherit pkgs;
          configFile = ./config.toml;
        };
      };
    };

  flake.modules.nixos.zsh =
    { pkgs, ... }:
    {
      # nixpkgs writes the login shell to /etc/passwd as
      # /run/current-system/sw/bin/zsh (lib.toShellPath), and programs.zsh
      # installs plain pkgs.zsh at that path. In a buildEnv, the first package
      # wins a collision, so the wrapper must come first. Otherwise every
      # terminal runs plain zsh with no ZDOTDIR, and zsh-newuser-install
      # reports "no zsh startup files".
      environment.systemPackages = lib.mkBefore [ self.packages.${pkgs.stdenv.hostPlatform.system}.zsh ];

      programs.zsh = {
        enable = true;
        enableCompletion = true;
        enableBashCompletion = true;
        autosuggestions.enable = true;
        syntaxHighlighting.enable = true;
        histSize = 10000;
      };

      users.defaultUserShell = self.packages.${pkgs.stdenv.hostPlatform.system}.zsh;
    };
}
