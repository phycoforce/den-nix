{ den, lib, ... }:
{
  den.default.includes = [ den.batteries.inputs' ];

  den.default.nixos = {
    system.stateVersion = "26.05";
    home-manager = {
      # One nixpkgs evaluation for the host and Home Manager.
      useGlobalPkgs = true;
      # Packages live in the system generation: a nix-env profile is never
      # garbage collected, and its manifest once broke silently.
      useUserPackages = true;
    };
  };
  den.default.homeManager.home.stateVersion = "26.05";

  den.schema.user.classes = lib.mkDefault [ "homeManager" ];

  # User aspects deliver OS config via provides.to-hosts; hosts must opt in to receive it.
  den.schema.host.includes = [ den.batteries.mutual-provider ];
}
