{ den, ... }:
{
  den.aspects.aaron = {
    includes = [
      den.batteries.define-user
      den.batteries.primary-user
    ];

    user = {
      description = "Aaron";
      group = "aaron";

      openssh.authorizedKeys.keys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPFQKaFMLobrQQZKoUow6k5jaKkwnyZJi/NoypeiQKoI aaron@temperantia"
      ];
    };

    homeManager = {
      imports = [ ./_home/core.nix ];
    };

    provides.to-hosts.nixos = {
      nix.settings.trusted-users = [ "aaron" ];

      users.groups.aaron = {
        gid = 1000;
        members = [ "aaron" ];
      };
    };
  };

  den.aspects.aaron-linux = {
    includes = [
      den.aspects.aaron
      (den.batteries.unfree [ "1password" ])
      den.aspects.communication
      den.aspects.desktop
      den.aspects.development
      den.aspects.agents
      den.aspects.gaming
      den.aspects.media
      den.aspects.tailscale
    ];

    user.extraGroups = [
      "audio"
      "input"
      "render"
      "video"
    ];

    homeManager = {
      imports = [ ./_home/packages.nix ];
    };

    provides.to-hosts.nixos = {
      programs = {
        _1password.enable = true;
        _1password-gui = {
          enable = true;
          polkitPolicyOwners = [ "aaron" ];
        };
      };
    };
  };
}
