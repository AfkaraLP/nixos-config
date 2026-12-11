{ config, pkgs, lib, ... }:

{
  ### BOOT
  systemd = {
    services = {
      systemd-udev-settle.enable = false; # enable if stuff fails
      NetworkManager-wait-online.enable = false;
      systemd-timesyncd.enable = false;
      systemd-rfkill.enable = false;

    };
    tpm2.enable = false;
  };

  powerManagement = {
    enable = true;
    cpuFreqGovernor = "performance";
  };
  services.chrony.enable = true;

  # Boot optimizations
  boot = {
    # Steam Frame's 28de:2432 adapter needs the in-tree rtw89_8852cu driver.
    kernelPackages = pkgs.linuxPackages_latest;
    extraModprobeConfig = ''
      options cfg80211 ieee80211_regdom=DE
    '';

    loader = {
      systemd-boot.configurationLimit = 10;
      systemd-boot.enable = true;
      efi.canTouchEfiVariables = true;
    };

    kernelParams = [ "rootflags=ro" "amd_pstate=active" "quiet" ];

    initrd = {
      compressor = "zstd";
      availableKernelModules = [ "nvme" "ext4" ];
    };
  };

  programs.appimage = {
    enable = true;
    binfmt = true;
  };
}
