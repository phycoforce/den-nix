{ den, ... }:
{
  # Private models on the local GPU: Strata serves them, opencode is the agent.
  # Kept apart from agents.nix on purpose: no cloud login, secrets or memini here.
  den.aspects.local-llm = {
    provides.to-hosts.nixos.virtualisation.podman.enable = true;

    homeManager =
      { lib, pkgs, ... }:
      let
        # Only from GitHub/ghcr: strata-ai.net is a malware clone.
        image = "ghcr.io/niko1221/strata:0.2.44-cuda13@sha256:c6a2b2c6eb7f17d853a7995134919591e33f4783f224986b9dd2ad866462cc47";
        # Models, presets and prepared copies: 40 GB and up per model.
        dataDir = "/mnt/SSD2/strata";

        # Strata's own CLI (launch, monitor, connect, ...), run in the container.
        strata = pkgs.writeShellApplication {
          name = "strata";
          runtimeInputs = [ pkgs.podman ];
          text = ''
            podman image exists ${image} || podman pull ${image}
            systemctl --user start strata.service
            tty=()
            [ -t 0 ] && [ -t 1 ] && tty=(--tty)
            exec podman exec --interactive "''${tty[@]}" --env TERM strata strata "$@"
          '';
        };

        localLlm = pkgs.writeShellApplication {
          name = "local-llm";
          runtimeInputs = with pkgs; [
            bubblewrap
            jq
            strata
            xdg-utils
          ];
          runtimeEnv.OPENCODE = lib.getExe pkgs.opencode;
          text = builtins.readFile ./_home/local-llm.sh;
        };

        launcher = name: exec: {
          inherit name exec;
          icon = "applications-science";
          categories = [ "Development" ];
        };
      in
      {
        home.packages = [
          localLlm
          strata
        ];

        # A podman quadlet; systemd turns it into strata.service. Idle until
        # `strata launch` loads a model, so on demand and never at login.
        xdg.configFile."containers/systemd/strata.container".text =
          lib.generators.toINI { listsAsDuplicateKeys = true; }
            {
              Unit = {
                Description = "Strata container";
                RequiresMountsFor = dataDir;
              };
              Container = {
                ContainerName = "strata";
                Image = image;
                Pull = "never";
                Exec = "sleep infinity";
                RunInit = true;
                AddDevice = "nvidia.com/gpu=all";
                # Strata's default, "this computer only", listens on loopback.
                Network = "host";
                Volume = "${dataDir}:/data";
                ShmSize = "2g";
                PodmanArgs = "--memory 22g --memory-swap 22g";
                HealthCmd = "none";
                StopTimeout = 10;
                # Engine updates stay with the image pin, not Strata's updater.
                Environment = [
                  "STRATA_NO_AUTO_UPDATE=1"
                  "STRATA_UPDATE_CHECK=0"
                ];
              };
              Service = {
                # Rootless podman needs the setuid newuidmap.
                Environment = "PATH=/run/wrappers/bin:/run/current-system/sw/bin";
                ExecStartPre = "${lib.getExe' pkgs.coreutils "mkdir"} -p ${
                  lib.concatMapStringsSep " " (dir: "${dataDir}/${dir}") [
                    "config"
                    "home"
                    "install"
                    "state"
                    "Strata-data"
                  ]
                }";
                # Unload cleanly first; that also deletes the cached conversations.
                ExecStop = "-${lib.getExe pkgs.podman} exec strata strata launch --stop";
                # The idle process ends on SIGTERM.
                SuccessExitStatus = 143;
                TimeoutStopSec = 60;
              };
            };

        xdg.desktopEntries = {
          strata = launcher "Strata: choose model" "ghostty -e strata launch";
          strata-chat = launcher "Strata: chat" "ghostty -e local-llm web";
          strata-stop = launcher "Strata: stop" "strata launch --stop";
        };
      };
  };
}
