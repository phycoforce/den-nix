{
  config,
  lib,
  pkgs,
  ...
}:
let
  driverGlibc = lib.getLib config.hardware.nvidia.package.stdenv.cc.libc;
in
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
  hardware.nvidia-container-toolkit = {
    enable = true;
    # The driver comes from the CachyOS nixpkgs pin, but the spec only mounts our
    # glibc, so nvidia-smi would find no loader inside a container.
    mounts = lib.optional (driverGlibc != lib.getLib pkgs.glibc) {
      hostPath = "${driverGlibc}/lib";
      containerPath = "${driverGlibc}/lib";
    };
  };
}
