# Cheap eval-time checks asserting Den aspect wiring; run via `nix flake check`.
{ inputs, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    let
      host = inputs.self.nixosConfigurations.temperantia;
      temperantia = host.config;
      aaron = temperantia.home-manager.users.aaron;

      activationCalls =
        bin: lib.any (entry: lib.hasInfix "bin/${bin}" entry.data) (lib.attrValues aaron.home.activation);

      # No root input may drag a private nixpkgs into the lock. Allowed: the
      # root's own, nixpkgs-lib (flake-parts), and nix-cachyos-kernel's pin.
      lock = lib.importJSON ../flake.lock;
      privateNixpkgs = lib.filter (n: lib.hasPrefix "nixpkgs" n) (
        lib.subtractLists [ lock.nodes.root.inputs.nixpkgs "nixpkgs-lib" "nixpkgs" ] (
          lib.attrNames lock.nodes
        )
      );

      templateIds = aaron.programs.noctalia.settings.theme.templates.community_ids;

      invariants = {
        temperantia-evaluates = {
          ok = lib.isString (builtins.unsafeDiscardStringContext temperantia.system.build.toplevel.drvPath);
          why = "the host system does not evaluate";
        };
        temperantia-niri = {
          ok = temperantia.programs.niri.enable;
          why = "desktop.nix no longer reaches _nixos/niri.nix";
        };
        aaron-hm-bash = {
          ok = aaron.programs.bash.enable;
          why = "aaron.nix no longer reaches _home/core.nix";
        };
        aaron-provides-1password = {
          ok = temperantia.programs._1password.enable;
          why = "aaron-linux's provides.to-hosts no longer reaches the host";
        };
        lock-no-private-nixpkgs = {
          ok = privateNixpkgs == [ ];
          why = "inputs without a nixpkgs follows: ${toString privateNixpkgs}";
        };
        claude-code-floor = {
          ok = lib.versionAtLeast host.pkgs.claude-code.version "2.1.219";
          why = "claude-code ${host.pkgs.claude-code.version} is older than 2.1.219, which Opus 5 needs";
        };
        noctalia-package-from-nixpkgs = {
          ok = aaron.programs.noctalia.package.outPath == host.pkgs.noctalia.outPath;
          why = "programs.noctalia.package is not the host's Hydra-cached build";
        };
        noctalia-v5 = {
          ok = lib.versionAtLeast host.pkgs.noctalia.version "5";
          why = "noctalia ${host.pkgs.noctalia.version} breaks every `noctalia msg` keybind in _home/niri.kdl";
        };
        claude-no-cli-in-activation = {
          ok = !activationCalls "claude";
          why = "an activation step runs claude: an OAuth refresh against an unreachable API loses the login";
        };
        claude-plugins-user-service = {
          ok = aaron.systemd.user.services ? claude-code-plugins;
          why = "claude plugin installs belong in a reachability-gated user service";
        };
        codex-no-cli-in-activation = {
          ok = !activationCalls "codex";
          why = "an activation step runs codex; config.toml must stay a declarative merge";
        };
        codex-plugins-user-service = {
          ok = aaron.systemd.user.services ? codex-plugins;
          why = "codex plugin installs belong in a reachability-gated user service";
        };
        noctalia-community-templates = {
          ok = lib.all (id: lib.elem id templateIds) [
            "discord"
            "vscode"
          ];
          why = "communication.nix and development.nix hold the client halves of the discord and vscode templates";
        };
      };
    in
    {
      checks =
        lib.mapAttrs (
          name:
          { ok, why }:
          pkgs.runCommandLocal name { inherit why; } (
            if ok then "touch $out" else ''echo "${name}: $why" >&2; exit 1''
          )
        ) invariants
        // {
          # `niri validate` runs in this build, so a broken niri.kdl fails here too.
          niri-config = aaron.xdg.configFile."niri/config.kdl".source;
        };
    };
}
