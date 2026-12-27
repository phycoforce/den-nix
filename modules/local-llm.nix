{ den, ... }:
{
  # Private models on the local GPU: Strata serves them, opencode is the agent,
  # and ComfyUI makes images.
  # Kept apart from agents.nix on purpose: no cloud login, secrets or memini here.
  den.aspects.local-llm = {
    provides.to-hosts.nixos.virtualisation.podman.enable = true;

    homeManager =
      { lib, pkgs, ... }:
      let
        # Updating Strata or ComfyUI: both are pinned, nothing updates by itself.
        # 1. Find the newest tag of the same series (0.2.x-cuda13, cu132-slim-DATE):
        #      podman search --list-tags --limit 2000 docker.io/yanwk/comfyui-boot | grep cu132-slim-2 | sort
        #    and its digest:
        #      nix run nixpkgs#skopeo -- inspect --no-tags --format '{{.Digest}}' docker://IMAGE:TAG
        # 2. Put both in the pin below, `mise run switch`, then stop and reopen the
        #    app. The first start downloads the new image.
        # 3. ComfyUI only, while it is open, reinstall the add-ons' packages:
        #      podman exec comfyui cm-cli restore-dependencies
        #      systemctl --user restart comfyui
        # 4. Once it works, `podman rmi` the old image. To go back, restore the old
        #    pin and repeat from step 2.
        #
        # ComfyUI add-ons: `podman exec comfyui cm-cli update NAME`, then restart.
        # Never `update all`: it also updates ComfyUI, which then clashes with the image.
        # Never reinstall ComfyUI-Krea2T-Enhancer: upstream is gone and the copy on
        # SSD2 is patched by hand (ref_latents) to run on 0.50.

        # Only from GitHub/ghcr: strata-ai.net is a malware clone.
        image = "ghcr.io/niko1221/strata:0.2.44-cuda13@sha256:c6a2b2c6eb7f17d853a7995134919591e33f4783f224986b9dd2ad866462cc47";
        # Models, presets and prepared copies: 40 GB and up per model.
        dataDir = "/mnt/SSD2/strata";

        comfyuiImage = "docker.io/yanwk/comfyui-boot:cu132-slim-20261224@sha256:d63e4da2d6543ebc3a8722445449c47f13865a70219ea63da70c96bfa75041a4";
        comfyuiDir = "/mnt/SSD2/comfyui";
        # ComfyUI itself lives in the image; only these folders are kept.
        comfyuiMounts = {
          cache = "/root/.cache";
          pip = "/root/.local";
          custom_nodes = "/root/ComfyUI/custom_nodes";
          input = "/root/ComfyUI/input";
          models = "/root/ComfyUI/models";
          output = "/root/ComfyUI/output";
          user = "/root/ComfyUI/user";
        };

        # Rootless podman needs the setuid newuidmap.
        podmanPath = "PATH=/run/wrappers/bin:/run/current-system/sw/bin";
        mkdirs =
          dir: names:
          "${lib.getExe' pkgs.coreutils "mkdir"} -p ${
            lib.concatMapStringsSep " " (name: "${dir}/${name}") names
          }";
        quadlet = lib.generators.toINI { listsAsDuplicateKeys = true; };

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

        comfyui = pkgs.writeShellApplication {
          name = "comfyui";
          runtimeInputs = with pkgs; [
            curl
            podman
            xdg-utils
          ];
          text = ''
            url=http://127.0.0.1:8188
            podman image exists ${comfyuiImage} || podman pull ${comfyuiImage}
            systemctl --user start comfyui.service
            echo "Waiting for ComfyUI..."
            curl --retry 120 --retry-delay 1 --retry-all-errors -fsS -o /dev/null "$url" 2>/dev/null
            xdg-open "$url"
          '';
        };

        launcher = name: exec: {
          inherit name exec;
          icon = "applications-science";
          categories = [ "Development" ];
        };
      in
      {
        home.packages = [
          comfyui
          localLlm
          strata
        ];

        # A podman quadlet; systemd turns it into strata.service. Idle until
        # `strata launch` loads a model, so on demand and never at login.
        xdg.configFile."containers/systemd/strata.container".text = quadlet {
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
            Environment = podmanPath;
            ExecStartPre = mkdirs dataDir [
              "config"
              "home"
              "install"
              "state"
              "Strata-data"
            ];
            # Unload cleanly first; that also deletes the cached conversations.
            ExecStop = "-${lib.getExe pkgs.podman} exec strata strata launch --stop";
            # The idle process ends on SIGTERM.
            SuccessExitStatus = 143;
            TimeoutStopSec = 60;
          };
        };

        # Conflicts: they cannot share 16 GB, so starting one stops the other.
        xdg.configFile."containers/systemd/comfyui.container".text = quadlet {
          Unit = {
            Description = "ComfyUI container";
            RequiresMountsFor = comfyuiDir;
            Conflicts = "strata.service";
            After = "strata.service";
          };
          Container = {
            ContainerName = "comfyui";
            Image = comfyuiImage;
            Pull = "never";
            RunInit = true;
            AddDevice = "nvidia.com/gpu=all";
            # No login page, and add-ons can be installed from it: this PC only.
            PublishPort = "127.0.0.1:8188:8188";
            Volume = lib.mapAttrsToList (name: path: "${comfyuiDir}/${name}:${path}") comfyuiMounts;
            ShmSize = "2g";
            Environment = [
              "COMFYUI_PATH=/root/ComfyUI"
              "PIP_USER=true"
              # 0 means no isolation: isolated builds find no Python library in this image.
              "PIP_NO_BUILD_ISOLATION=0"
            ];
          };
          Service = {
            Environment = podmanPath;
            ExecStartPre = mkdirs comfyuiDir (lib.attrNames comfyuiMounts);
            # It ends on SIGTERM.
            SuccessExitStatus = 143;
          };
        };

        xdg.desktopEntries = {
          strata = launcher "Strata: choose model" "ghostty -e strata launch";
          strata-chat = launcher "Strata: chat" "ghostty -e local-llm web";
          # Not `strata launch --stop`: that starts the container, which stops ComfyUI.
          strata-stop = launcher "Strata: stop" "systemctl --user stop strata.service";
          comfyui = launcher "ComfyUI: open" "ghostty -e comfyui";
          comfyui-stop = launcher "ComfyUI: stop" "systemctl --user stop comfyui.service";
        };
      };
  };
}
