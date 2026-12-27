{
  boot.loader = {
    efi.canTouchEfiVariables = true;
    systemd-boot = {
      enable = true;
      configurationLimit = 10;
    };
  };

  boot.consoleLogLevel = 3;

  boot.initrd.availableKernelModules = [ "usb_storage" ];
  boot.kernelModules = [ "kvm-amd" ];
  boot.kernelParams = [
    "quiet"
    "udev.log_level=3"
    "rd.udev.log_level=3"
    "rd.systemd.show_status=auto"
    # The CachyOS kernel enables zswap by default, which would compress in front of zram.
    "zswap.enabled=0"
  ];

  zramSwap.enable = true;
}
