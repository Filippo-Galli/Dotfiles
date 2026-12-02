{
  config,
  lib,
  pkgs,
  inputs,
  stateVersion,
  ...
}:

let
  lanIf = "enp6s0";
in
{
  imports = [
    ./hardware-configuration.nix

    ../../programs/tailscale.nix
  ];

  sops = {
    defaultSopsFile = ./secrets.yaml;
    defaultSopsFormat = "yaml";

    age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];

    secrets = {
      ssh_port = {
        restartUnits = [ "firewall.service" ];
      };

      filippo_password = {
        neededForUsers = true;
      };

      root_password = {
        neededForUsers = true;
      };
    };

    templates."sshd-port.conf" = {
      content = ''
        Port ${config.sops.placeholder.ssh_port}
      '';
      restartUnits = [ "sshd.service" ];
    };
  };

  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    auto-optimise-store = true;
    trusted-users = [
      "root"
      "filippo"
    ];
  };

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };

  nixpkgs.config.allowUnfree = true;

  boot = {
    loader = {
      systemd-boot = {
        enable = true;
        configurationLimit = 10; # keep /boot from filling up
      };
      efi.canTouchEfiVariables = true;
      timeout = 2;
    };

    kernelParams = [ "transparent_hugepage=madvise" ];

    supportedFilesystems = [ "zfs" ];
    zfs.forceImportRoot = false;
  };

  hardware.enableRedistributableFirmware = true;

  services.zfs = {
    autoScrub.enable = true;
    trim.enable = true;
  };

  services.smartd = {
    enable = true;
    autodetect = true;
  };

  zramSwap.enable = true;
  services.fwupd.enable = true;

  networking = {
    hostName = "appa";
    hostId = "609ca65e";

    useNetworkd = true;
    useDHCP = false;

    firewall = {
      enable = true;
      extraCommands = ''
        if [ -s ${lib.escapeShellArg config.sops.secrets.ssh_port.path} ]; then
          ssh_port="$(${pkgs.coreutils}/bin/tr -d '[:space:]' < ${lib.escapeShellArg config.sops.secrets.ssh_port.path})"
          case "$ssh_port" in
            ""|*[!0-9]*)
              echo "Invalid ssh_port secret value" >&2
              ;;
            *)
              ip46tables -A nixos-fw -i ${lanIf} -p tcp --dport "$ssh_port" -j nixos-fw-accept
              ;;
          esac
        fi
      '';
    };
  };

  systemd.services.firewall = lib.mkIf config.sops.useSystemdActivation {
    after = [ "sops-install-secrets.service" ];
    wants = [ "sops-install-secrets.service" ];
  };

  systemd.network.networks."10-lan" = {
    matchConfig.Name = lanIf;
    networkConfig = {
      DHCP = "ipv4";
      IPv6AcceptRA = true;
    };
    linkConfig.RequiredForOnline = "routable";
  };

  services.tailscale.useRoutingFeatures = "client";

  time.timeZone = "Europe/Rome";

  i18n.defaultLocale = "en_US.UTF-8";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "it_IT.UTF-8";
    LC_IDENTIFICATION = "it_IT.UTF-8";
    LC_MEASUREMENT = "it_IT.UTF-8";
    LC_MONETARY = "it_IT.UTF-8";
    LC_NAME = "it_IT.UTF-8";
    LC_NUMERIC = "it_IT.UTF-8";
    LC_PAPER = "it_IT.UTF-8";
    LC_TELEPHONE = "it_IT.UTF-8";
    LC_TIME = "it_IT.UTF-8";
  };

  console.keyMap = "it2";

  services.openssh = {
    enable = true;
    ports = [ ];
    openFirewall = false;
    extraConfig = ''
      Include ${config.sops.templates."sshd-port.conf".path}
    '';
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AllowUsers = [ "filippo" ];
      MaxAuthTries = 3;
      LoginGraceTime = 20;
    };
  };

  security = {
    sudo = {
      enable = true;
      extraConfig = ''
        Defaults pwfeedback
        Defaults lecture = never
        Defaults timestamp_timeout=30
      '';
    };
    apparmor.enable = true;
  };

  users = {
    mutableUsers = false;

    users = {
      filippo = {
        isNormalUser = true;
        description = "Filippo Galli";
        extraGroups = [ "wheel" ];
        hashedPasswordFile = config.sops.secrets.filippo_password.path;
        openssh.authorizedKeys.keys = [
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM5999CjpyZ340e8Lz8vV3e8kRtvJFHhoMKAn+vluPOv filippo@appa"
        ];
      };

      root = {
        hashedPasswordFile = config.sops.secrets.root_password.path;
      };
    };
  };

  environment.systemPackages = with pkgs; [
    wget
    git
    tmux
    htop
    nushell
    sops
    age
    ssh-to-age
  ];

  programs.neovim = {
    enable = true;
    defaultEditor = true;
  };

  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      stdenv.cc.cc.lib
      zlib
      openssl
      glib
      util-linux
      icu
      libxml2
      libxslt
      bzip2
    ];
  };

  system = {
    inherit stateVersion;
    configurationRevision = inputs.self.shortRev or inputs.self.dirtyShortRev or null;
  };
}
