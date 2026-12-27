{ config, ... }:
{
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  services.xserver.videoDrivers = [
    "amdgpu"
    "nvidia"
  ];

  hardware.nvidia = {
    nvidiaPersistenced = true;
    open = true;
    package = config.boot.kernelPackages.nvidiaPackages.latest;
  };

  # Generates a boot-time CDI spec so podman can use `--device nvidia.com/gpu=all`.
  hardware.nvidia-container-toolkit.enable = true;
}
