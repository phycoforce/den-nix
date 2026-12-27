{ config, ... }:
{
  # In-tree nct6683 is read-only on MSI boards before Linux 7.5.
  boot.extraModulePackages = [ config.boot.kernelPackages.nct6687d ];
  boot.kernelModules = [ "nct6687" ];
  # Binds the same chip, so only one of the two can load.
  boot.blacklistedKernelModules = [ "nct6683" ];

  programs.coolercontrol.enable = true;
}
