{ config, ... }:
{
  # In-tree nct6683 is read-only on MSI boards before Linux 7.5.
  boot.extraModulePackages = [ config.boot.kernelPackages.nct6687d ];
  boot.kernelModules = [ "nct6687" ];
  # Binds the same chip, so only one of the two can load.
  boot.blacklistedKernelModules = [ "nct6683" ];

  # Curves are set in the app and live in /etc/coolercontrol. As °C/duty %:
  #   GPU curve (GPU Temp, Default Function): 0/40 40/40 55/45 65/60 75/75 82/100 100/100
  #   CPU curve (Tctl, Smooth CPU): 0/40 60/40 70/50 80/75 88/100 100/100
  #   Smooth CPU: threshold 3 °C, delay 5 s, step 2-100 %, threshold hopping on
  #   Case fans: Mix (Maximum) of both, on System Fan #1, #2 and #6
  # The CPU fan stays on its BIOS curve.
  programs.coolercontrol.enable = true;
}
