{ inputs, ... }:
{
  # nixpkgs has 0.22; Nightjar and the Wi-Fi fixes need 0.24. A release tag, so an
  # update never moves it: edit the tag, then run `mise run write-flake` and
  # `nix flake update moonshine`.
  flake-file.inputs.moonshine = {
    url = "github:hgaiser/moonshine/v0.24.0";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # Streams games to Moonlight and Nightjar clients at home.
  den.aspects.moonshine =
    { user, ... }:
    let
      # The RTX 4080. The encoder ignores compositor.gpu and takes the first
      # Vulkan device, which is the AMD iGPU.
      nvidiaFirst.MESA_VK_DEVICE_SELECT = "10de:2702";
    in
    {
      provides.to-hosts.nixos = {
        imports = [ inputs.moonshine.nixosModules.default ];

        services.moonshine = {
          enable = true;
          user = user.userName;
          uid = 1000;
          settings = {
            compositor.gpu = "0000:01:00.0";
            # Time for a game to close properly before it is killed.
            sandbox.stop_timeout_secs = 30;
            application = [
              {
                title = "Steam";
                command = [
                  "/run/current-system/sw/bin/steam"
                  "-steamos3"
                  "steam://open/bigpicture"
                ];
                steam_integration = true;
                # Games get the user session's environment, not the service's.
                env = nvidiaFirst;
              }
            ];
            # Private entries, kept out of this repo as .desktop files. No switch needed.
            application_scanner = [
              {
                type = "desktop";
                directories = [ "$HOME/.local/share/moonshine/applications" ];
                stdout = "journal";
                stderr = "journal";
                env = nvidiaFirst;
              }
            ];
          };
        };

        systemd.services."moonshine@${user.userName}".environment = nvidiaFirst;

        # Wired LAN only. The module's openFirewall covers every interface and
        # includes the control panel, which has no password.
        networking.firewall.interfaces.enp6s0 = {
          allowedTCPPorts = [
            47984
            47989
            48010
          ];
          allowedUDPPorts = [
            47998
            47999
            48000
          ];
        };
      };
    };
}
