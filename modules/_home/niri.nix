_: {
  # Config only: programs.niri in _nixos/niri.nix owns the units and portals.
  wayland.windowManager.niri = {
    enable = true;
    systemd.enable = false;
    portalPackage = null;
    extraConfig = builtins.readFile ./niri.kdl;
  };
}
