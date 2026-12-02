{ den, lib, ... }:
{
  den.default.includes = [ den.batteries.inputs' ];

  den.default.nixos.system.stateVersion = "26.05";
  den.default.homeManager.home.stateVersion = "26.05";

  den.schema.user.classes = lib.mkDefault [ "homeManager" ];

  # User aspects deliver OS config via provides.to-hosts; den#694 ends the
  # implicit delivery 2027-01-01, so receive it explicitly and adopt the end state.
  den.schema.host.includes = [ den.batteries.mutual-provider ];
  den.migrations.user-host-content.acknowledged = true;
}
