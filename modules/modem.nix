{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.hardware.vayu;
  uimHelper = pkgs.writeShellScript "vayu-uim" ''
    export PATH=${pkgs.libqmi}/bin:${pkgs.qrtr}/bin
    exec ${pkgs.python3}/bin/python3 -u ${../data/modem/provision.py} "$@"
  '';
  modemService = description: command: {
    inherit description;
    wantedBy = [ "multi-user.target" ];
    before = [ "modem-start.service" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = command;
      Restart = "always";
    };
  };
  modemDependencies = [
    "rmtfs.service"
    "tqftpserv.service"
  ];
  managerDependencies = [
    "vayu-uim-provision.service"
  ]
  ++ lib.optional cfg.gnss.enable "vayu-gnss-setup.service";
in
lib.mkIf (cfg.enable && cfg.modem.enable) {
  networking.modemmanager = {
    enable = true;
    package = pkgs.vayuModemManager;
  };
  environment.systemPackages = with pkgs; [
    rmtfs
    vayuTqftpserv
    qrtr
    libqmi # qmicli — modem/UIM debugging
  ];

  # QRTR kernel modules - needed for QMI communication with modem
  boot.kernelModules = [
    "qrtr"
    "qrtr_smd"
    "qrtr_tun"
    "qcom_pd_mapper"
  ];

  # The patched server reads from /run/current-system/firmware.
  systemd.services.tqftpserv = modemService "Qualcomm TQFTP Server" "${pkgs.vayuTqftpserv}/bin/tqftpserv";
  systemd.services.rmtfs = modemService "Qualcomm Remote Filesystem Service" "${pkgs.rmtfs}/bin/rmtfs -r -P";

  systemd.services.modem-start = {
    description = "Boot Qualcomm Modem";
    wantedBy = [ "multi-user.target" ];
    requires = modemDependencies;
    after = modemDependencies;
    script = ''
      ${
        if cfg.modem.remoteproc != null then
          ''
            state=/sys/class/remoteproc/${lib.escapeShellArg cfg.modem.remoteproc}/state
          ''
        else
          ''
            for name in /sys/class/remoteproc/remoteproc*/name; do
              if [ -f "$name" ] && [ "$(cat "$name")" = modem ]; then
                state="''${name%/name}/state"
                break
              fi
            done
            if [ -z "''${state:-}" ]; then
              echo 'Modem remote processor is unavailable' >&2
              exit 1
            fi
          ''
      }
      if [ "$(cat "$state")" != running ]; then
        echo start > "$state"
      fi
    '';
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
  };

  systemd.services.vayu-uim-provision = {
    description = "Activate the primary Qualcomm SIM before modem discovery";
    wantedBy = [ "multi-user.target" ];
    requires = [ "modem-start.service" ];
    after = [ "modem-start.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StateDirectory = "vayu-uim";
      TimeoutStartSec = "3min";
      ExecStart = uimHelper;
    };
  };

  systemd.services.vayu-gnss-setup = lib.mkIf cfg.gnss.enable {
    description = "Allow device-initiated GNSS sessions";
    requires = [ "modem-start.service" ];
    after = [
      "modem-start.service"
      "vayu-uim-provision.service"
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      TimeoutStartSec = "20s";
      # Stock firmware locks positioning by default. Keep network-initiated sessions locked.
      ExecStart = "${pkgs.libqmi}/bin/qmicli -d qrtr://0 --loc-set-engine-lock=mt";
    };
  };

  systemd.services.ModemManager = {
    environment.VAYU_UIM_HELPER = toString uimHelper;
    after = managerDependencies;
    wants = managerDependencies;
    # Overriding the unit drops its upstream WantedBy symlink.
    wantedBy = [ "multi-user.target" ];
  };
}
