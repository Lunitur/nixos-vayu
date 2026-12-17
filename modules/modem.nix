{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.hardware.vayu;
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
  networking.modemmanager.enable = true;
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

  # Firmware leaves the USIM in 'detected' until a primary GW session exists.
  # Provision it before ModemManager probes to avoid false SIM-swap events.
  systemd.services.vayu-uim-provision = {
    description = "Activate UIM provisioning session";
    wantedBy = [ "multi-user.target" ];
    requires = [ "modem-start.service" ];
    after = [ "modem-start.service" ];
    before = [ "ModemManager.service" ];
    path = [
      pkgs.libqmi
      pkgs.gnugrep
      pkgs.gawk
    ];
    script = ''
      # MM's slot scan lets the LAST active physical slot win
      # (mm-shared-qmi.c load_sim_slots), and vayu firmware reports both
      # slots active. Match that: pick the highest slot with a USIM,
      # otherwise MM's primary SIM and our session disagree -> SIM-swap loop.
      pick_slot() {
        echo "$1" | awk '
          /^Slot \[/                 { gsub(/[^0-9]/, "", $2); slot = $2; present = 0 }
          /Card state:.*present/     { present = 1 }
          /Application type:.*usim/  { usim = present }
          /Application ID:/          { grab = usim; usim = 0 }
          grab && /^[\t ]*[0-9A-F:]+$/ { gsub(/:/, ""); sel_slot = slot; sel_aid = $1; grab = 0 }
          END { if (sel_slot) print sel_slot, sel_aid }
        '
      }
      # Modem boot + SIM init takes a while, and slots enumerate at very
      # different speeds (slot 2 can lag slot 1 by tens of seconds, and
      # card *presence* itself lags — not just the app list). Poll until
      # the slot pick has been stable for 20s; a late-appearing card
      # resets the counter. Hard timeout ~3min, then best-effort.
      status=""
      sel=""
      stable=0
      for _ in $(seq 1 90); do
        if status=$(qmicli -pd qrtr://0 --uim-get-card-status 2>/dev/null); then
          cur=$(pick_slot "$status")
          if [ -n "$cur" ]; then
            if [ "$cur" = "$sel" ]; then
              stable=$((stable + 1))
            else
              stable=0
              sel="$cur"
            fi
            [ "$stable" -ge 10 ] && break
          fi
        fi
        sleep 2
      done
      if [ -z "$sel" ]; then
        echo "no present SIM with a USIM app; skipping"
        exit 0
      fi
      slot=''${sel% *}
      aid=''${sel#* }
      if echo "$status" | grep -qE "Primary GW: +slot '$slot'"; then
        echo "provisioning session already active on slot $slot"
        exit 0
      fi
      echo "activating primary GW provisioning session: slot $slot aid $aid"
      qmicli -pd qrtr://0 --uim-change-provisioning-session="session-type=primary-gw-provisioning,activate=yes,slot=$slot,aid=$aid"
    '';
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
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
    after = managerDependencies;
    wants = managerDependencies;
    # Overriding the unit drops its upstream WantedBy symlink.
    wantedBy = [ "multi-user.target" ];
  };
}
