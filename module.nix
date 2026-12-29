{ config, lib, pkgs, ... }:

let
  cfg = config.services.q36;
  kernel = config.boot.kernelPackages.kernel.version;
  between = lo: hi: lib.versionAtLeast kernel lo && lib.versionOlder kernel hi;
  governor = pkgs.cyan-skillfish-governor-smu;
in
{
  options.services.q36 = {
    enable = lib.mkEnableOption "q36 on an AMD BC-250";

    package = lib.mkOption {
      type = lib.types.package;
      description = "The q36 package.";
    };

    governor.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Run cyan-skillfish-governor-smu.";
    };

    server = {
      enable = lib.mkEnableOption "q36-server as a systemd service";
      model = lib.mkOption {
        type = lib.types.str;
        default = "/var/lib/q36/gguf/Qwen4-35B-A3B-UD-IQ2_XXS-00001-of-00002.gguf";
        description = "Path to a GGUF that q36 supports.";
      };
      host = lib.mkOption { type = lib.types.str; default = "127.0.0.1"; };
      port = lib.mkOption { type = lib.types.port; default = 8000; };
      context = lib.mkOption { type = lib.types.ints.positive; default = 32768; };
      openFirewall = lib.mkOption { type = lib.types.bool; default = false; };
      extraArgs = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        example = [ "--mtp" ];
      };
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      assertions = [{
        assertion = !(between "6.15.0" "6.15.7") && !(between "6.17.8" "6.17.11");
        message = "Kernel ${kernel} has known BC-250 GPU initialization failures.";
      }];

      hardware.graphics.enable = true;

      # Let the GPU map most of the 16 GB of unified memory.
      boot.kernelParams = [
        "amdgpu.gttsize=14750"
        "ttm.pages_limit=3959290"
        "ttm.page_pool_size=3959290"
      ];

      environment.systemPackages = [ cfg.package pkgs.vulkan-tools ];

      users.groups.q36 = { };
      users.users.q36 = {
        isSystemUser = true;
        group = "q36";
      };

      # Members of the q36 group can download models here.
      systemd.tmpfiles.rules = [
        "d /var/lib/q36 0755 q36 q36 -"
        "d /var/lib/q36/gguf 2775 q36 q36 -"
      ];
    }

    (lib.mkIf cfg.governor.enable {
      environment.etc."cyan-skillfish-governor-smu/config.toml".source =
        lib.mkDefault "${governor}/share/cyan-skillfish-governor-smu/default-config.toml";
      services.dbus.packages = [ governor ];
      systemd.services.cyan-skillfish-governor-smu = {
        description = "Cyan Skillfish GPU governor";
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-udev-settle.service" ];
        wants = [ "systemd-udev-settle.service" ];
        restartTriggers = [ config.environment.etc."cyan-skillfish-governor-smu/config.toml".source ];
        serviceConfig = {
          ExecStart = "${lib.getExe governor} /etc/cyan-skillfish-governor-smu/config.toml";
          Restart = "on-failure";
          RestartSec = 5;
          OOMScoreAdjust = -1000;
        };
      };
    })

    (lib.mkIf cfg.server.enable {
      networking.firewall.allowedTCPPorts =
        lib.mkIf cfg.server.openFirewall [ cfg.server.port ];

      systemd.services.q36-server = {
        description = "q36 inference server";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ];
        # Skip quietly until the model has been downloaded.
        unitConfig.ConditionPathExists = cfg.server.model;
        environment.HOME = "/var/lib/q36";
        serviceConfig = {
          User = "q36";
          Group = "q36";
          SupplementaryGroups = [ "render" "video" ];
          WorkingDirectory = "/var/lib/q36";
          ExecStart = lib.escapeShellArgs ([
            "${cfg.package}/bin/q36-server"
            "-m" cfg.server.model
            "--host" cfg.server.host
            "--port" (toString cfg.server.port)
            "--ctx" (toString cfg.server.context)
          ] ++ cfg.server.extraArgs);
          Restart = "on-failure";
          RestartSec = 10;
        };
      };
    })
  ]);
}
