{ pkgs, ... }:
{
  programs.niri.enable = true;

  programs.qylock = {
    enable = true;
    theme = "pixel-night-city";
    sddm.enable = true;
    quickshell.enable = false;
  };

  services = {
    xserver.enable = true;

    displayManager.sddm = {
      enable = true;
      # Keep the greeter on X11 for reliable mouse input before login.
      wayland.enable = false;
      extraPackages = with pkgs.kdePackages; [
        breeze-icons
        kirigami
        ksvg
        qqc2-breeze-style
        qqc2-desktop-style
      ];
    };
  };

  environment.systemPackages = with pkgs; [
    adw-gtk3
    adwaita-icon-theme
    capitaine-cursors
    ghostty
    hicolor-icon-theme
    kdePackages.breeze
    kdePackages.breeze-icons
    nautilus
    xwayland-satellite
  ];
}
