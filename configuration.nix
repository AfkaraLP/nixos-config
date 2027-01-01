# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{ config, lib, pkgs, inputs, ... }:

let
  # t3code 0.1.15 from NixOS/nixpkgs#589125; drop once it is merged.
  t3code = pkgs.callPackage ./pkgs/t3code/package.nix { };
  t3codePort = 3773;
  omp = pkgs.stdenvNoCC.mkDerivation {
    pname = "omp";
    version = "19.3.0";

    src = pkgs.fetchurl {
      url = "https://github.com/can1357/oh-my-pi/releases/download/v19.3.0/omp-linux-x64";
      hash = "sha256-QmwIEhI30wCRKuhjWbw9XFb+tS4LiyFZ1+x4JGj67ZY=";
    };

    dontUnpack = true;
    installPhase = ''
      install -Dm755 "$src" "$out/libexec/omp"
      mkdir -p "$out/bin"
      cat > "$out/bin/omp" <<EOF
      #!${pkgs.runtimeShell}
      exec ${pkgs.stdenv.cc.bintools.dynamicLinker} \
        --library-path "${pkgs.lib.makeLibraryPath [
          pkgs.stdenv.cc.cc.lib
          pkgs.glibc
          pkgs.openssl
          pkgs.zlib
        ]}" \
        "$out/libexec/omp" "\$@"
      EOF
      chmod 755 "$out/bin/omp"
    '';

    dontPatchELF = true;
    dontStrip = true;
    doInstallCheck = true;
    installCheckPhase = ''
      HOME="$TMPDIR" "$out/bin/omp" --version
    '';
  };
in
{
  imports = [ # Include the results of the hardware scan.
    ./.hidden/hardware-configuration.nix
    ./default_programs.nix
  ];

  networking = {
    hostName = "nixos"; # Define your hostname.
    networkmanager = {
      enable = true;
      settings = {
        # No Wi-Fi dozing: the Steam Frame dongle let frames sit in the AP
        # buffer (DTIM 2 @ 100 ms), which showed up as ~80 ms latency spikes.
        connection."wifi.powersave" = 2;
        connection-wake-on-lan = {
          match-device = "interface-name:enp34s0";
          "ethernet.wake-on-lan" = 64; # Magic packets only.
        };
      };
    };
    nameservers = [ "1.1.1.1" "9.9.9.9" ];
    firewall.interfaces = {
      "tailscale0".allowedTCPPorts = [ 22 t3codePort ];
      "enp34s0".allowedTCPPorts = [ t3codePort ];
    };
  }; # networking

  time.timeZone = "Europe/Berlin";

  i18n.defaultLocale = "en_US.UTF-8";

  security.rtkit.enable = true;
  security.sudo.wheelNeedsPassword = false;

  # Secret Service for t3code (Electron safeStorage) and the infisical CLI;
  # Unlocked at login via pam_oo7 (greetd includes the login PAM stack).
  services.oo7.enable = true;

  users.users.afkara = {
    isNormalUser = true;
    description = "afkara";
    linger = true; # Start user services (t3code) at boot, before login.
    extraGroups = [ "networkmanager" "wheel" "scanner" "lp" "dialout" ];
    packages = with pkgs; [ ];
    openssh.authorizedKeys.keys = lib.splitString "\n" (
      lib.removeSuffix "\n" (builtins.readFile (builtins.fetchurl {
        url = "https://github.com/AfkaraLP.keys";
        sha256 = "1y5g30yzshakm81lm6m3mqivlrxivsd6fjjpwv6nq17s6xgzb9ik";
      }))
    );
  }; # users.users.afkara

  services = {
    avahi = {
      enable = true;
      nssmdns4 = true;
      nssmdns6 = true;
      openFirewall = true;
    };
    tailscale = { enable = true; };
    sunshine = {
      enable = true;
      openFirewall = true;
      # No capSysAdmin: KMS capture hangs against the running compositor (DRM
      # master); Sunshine's wlr-screencopy capture works without it.
    };

    openssh = {
      enable = true;
      openFirewall = false;
      settings = {
        PasswordAuthentication = false;
        PermitRootLogin = "no";
      };
    };
    flatpak.enable = true;
    fwupd.enable = true;
    udev.packages = with pkgs; [ via ];
    xserver = {
      xkb = {
        layout = "us";
        variant = "workman";
      }; # xkb

      videoDrivers = [ "nvidia" ];
    }; # xserver

    pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
      extraConfig.pipewire."92-low-latency" = {
        "context.properties" = {
          "default.clock.rate" = 48000;
          "default.clock.quantum" = 1024;
          "default.clock.min-quantum" = 1024;
          "default.clock.max-quantum" = 2048;
        };
      };
      extraConfig.pipewire-pulse."93-spotify-buffer" = {
        "pulse.rules" = [
          {
            matches = [ { "application.name" = "spotify"; } ];
            actions.update-props = {
              # Spotify's requests must cover the graph's 1024-frame minimum.
              "pulse.min.req" = "1024/48000";
              "pulse.min.quantum" = "1024/48000";
            };
          }
        ];
      };
      wireplumber = {
        configPackages = [
          (pkgs.writeTextDir
            "share/wireplumber/wireplumber.conf.d/11-bluetooth-policy.conf" ''
              wireplumber.settings = { bluetooth.autoswitch-to-headset-profile = false }
            '')
        ];
        extraConfig = {
          "10-bluez" = {
            "monitor.bluez.properties" = {
              "bluez5.enable-sbc-xq" = true;
              "bluez5.enable-msbc" = true;
              "bluez5.enable-hw-volume" = true;
              # Keep stereo playback available; call-only roles force CVSD mono.
              "bluez5.roles" = [
                "a2dp_sink"
                "a2dp_source"
                "bap_sink"
                "bap_source"
                "hsp_hs"
                "hsp_ag"
                "hfp_ag"
              ];
            };
          };
        };
      };

    }; # pipewire

    greetd = {
      enable = true;
      settings = {
        default_session = {
          command = "${pkgs.tuigreet}/bin/tuigreet --time --cmd 'uwsm start -e -D Hyprland hyprland.desktop'";
          user = "greeter";
        };
      };
    };
  }; # services

  # Sunshine's NVENC needs libcuda.so.1, which lives outside Nix rpaths.
  systemd.user.services.sunshine.environment.LD_LIBRARY_PATH = "/run/opengl-driver/lib";

  # T3 Code server for other devices on the LAN and tailnet; pair with `t3 pair`.
  # Replaces `t3 up`, whose downloaded runtime cannot run on NixOS.
  systemd.user.services.t3code = {
    description = "T3 Code server";
    wantedBy = [ "default.target" ];
    unitConfig.ConditionUser = "afkara";
    # Agents need the normal user tools, not just the systemd defaults.
    path = [
      "/run/wrappers"
      "/home/afkara/.nix-profile"
      "/etc/profiles/per-user/afkara"
      "/run/current-system/sw"
    ];
    serviceConfig = {
      ExecStart = "${lib.getExe' t3code "t3"} serve --lan --port ${toString t3codePort}";
      WorkingDirectory = "%h";
      Restart = "on-failure";
      RestartSec = 5;
    };
  };

  nixpkgs.config.allowUnfree = true;

  system.stateVersion = "24.11";

  environment = {
    etc."libinput/local-overrides.quirks".text = ''
      [Never Debounce]
      MatchUdevType=mouse
      ModelBouncingKeys=1
    '';
    systemPackages = with pkgs; [
      awscli2
      t3code
      inputs.blud.packages.${pkgs.stdenv.hostPlatform.system}.default
      nvitop
      devenv
      proton-vpn-cli
      bat
      inputs.glide-browser.packages.x86_64-linux.default
      omp
      claude-code
      gh
      infisical
      usbutils
      iw
      tldr
      tesseract
      # FHS sandbox hides /etc/egl, so NVIDIA EGL has no Wayland platform -> llvmpipe
      (symlinkJoin {
        name = "lunar-client";
        paths = [ lunar-client ];
        nativeBuildInputs = [ makeWrapper ];
        postBuild = "wrapProgram $out/bin/lunarclient --set __EGL_EXTERNAL_PLATFORM_CONFIG_DIRS /run/opengl-driver/share/egl/egl_external_platform.d";
      })
      killall
      nixd
      nixfmt
      dconf
      sway-contrib.grimshot
      wl-clipboard
      easyeffects
      jujutsu
      kdePackages.dolphin # default file explorer
      sane-backends
      simple-scan
      bottom
      wayfreeze
      (prismlauncher.override {
        jdks = [ temurin-bin-21 temurin-bin-17 temurin-bin-8 ];
        additionalPrograms = [ ffmpeg ];
        additionalLibs = [ pkgs.glfw ];
      })
      mangohud
      opencode
      ansible
      opentofu
    ]; # systemPackages

    variables = {
      NIXOS_OZONE_WL = "1";
      GBM_BACKEND = "nvidia-drm";
      __GLX_VENDOR_LIBRARY_NAME = "nvidia";
      # bwrap/FHS apps (Lunar Client) get an empty /etc, hiding /etc/egl; without this NVIDIA EGL has no Wayland platform and they fall back to llvmpipe
      __EGL_EXTERNAL_PLATFORM_CONFIG_DIRS = "/run/opengl-driver/share/egl/egl_external_platform.d";
      NVD_BACKEND = "direct";
      LIBVA_DRIVER_NAME = "nvidia";
    }; # variables
  }; # environment

  hardware = {
    sane = {
      enable = true;
      extraBackends = with pkgs; [ hplip sane-airscan ];
    };
    nvidia = {
      open = false;
      modesetting.enable = true;
      package = config.boot.kernelPackages.nvidiaPackages.latest;
      nvidiaSettings = true;
    }; # nvidia

    graphics = {
      enable = true;
      enable32Bit = true;
      extraPackages = with pkgs; [ nvidia-vaapi-driver ];
    }; # graphics

    bluetooth = {
      enable = true;
      settings = {
        General = {
          Name = "Hello";
          ControllerMode = "dual";
          FastConnectable = "true";
          Experimental = "true";
        }; # General
        Policy = { AutoEnable = "true"; }; # Policy
      }; # settings
    }; # bluetooth

  }; # hardware

  # BlueZ's AutoEnable powers the adapter; it does not reconnect speakers.
  # Keep trying this paired speaker while Bluetooth is on, including after resume.
  systemd.services.vieta-party-autoconnect = {
    description = "Auto-connect Vieta Pro #PARTY";
    after = [ "bluetooth.service" ];
    path = [ pkgs.systemd pkgs.gnugrep ];
    serviceConfig = {
      Type = "oneshot";
      TimeoutStartSec = "20s";
      # An unreachable/powered-off speaker is normal; the timer tries again.
      SuccessExitStatus = [ 1 ];
    };
    script = ''
      device="$(busctl --system --list tree org.bluez |
        grep '/dev_F4_4E_FD_16_78_B5$')" || exit 0
      adapter="''${device%/dev_*}"
      if [ "$(busctl --system get-property org.bluez "$adapter" org.bluez.Adapter1 Powered)" = "b true" ] &&
         [ "$(busctl --system get-property org.bluez "$device" org.bluez.Device1 Connected)" = "b false" ]; then
        exec busctl --system --timeout=15s call org.bluez "$device" org.bluez.Device1 Connect
      fi
    '';
  };

  systemd.timers.vieta-party-autoconnect = {
    description = "Check Vieta Pro #PARTY connection";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "5s";
      OnUnitInactiveSec = "5s";
      AccuracySec = "1s";
    };
  };

  xdg.portal = {
    enable = true;
    configPackages = [ pkgs.hyprland ];
  }; # xdg.portal

  nix = {
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 30d";
    };
    settings = {
      auto-optimise-store = true;
      cores = 6;
      experimental-features = [ "nix-command" "flakes" ];
    };
  };
} # END
