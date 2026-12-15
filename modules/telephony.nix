{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.hardware.vayu;
in
lib.mkIf (cfg.enable && cfg.telephony.enable) {
  # GNOME Calls activates callaudiod over session D-Bus to select the UCM
  # voice profile and port. q6voiced waits for that routing before opening
  # VoiceMMode1, so both daemons need the same user's session.
  environment.systemPackages = [ pkgs.vayuCallaudiod ];

  systemd.user.services.q6voiced = {
    description = "Voice-call PCM trigger (q6voiced)";
    unitConfig.ConditionUser = "!root";
    wantedBy = [ "default.target" ];
    after = [
      "pipewire.service"
      "wireplumber.service"
    ];
    environment.DBUS_SESSION_BUS_ADDRESS = "unix:path=%t/bus";
    serviceConfig = {
      # hw:0,2 = VoiceMMode1 — third frontend dai-link on the vayu card
      # (after MultiMedia1/2). Check /proc/asound/pcm if links change.
      ExecStart = "${pkgs.vayuQ6voiced}/bin/q6voiced hw:0,2";
      Restart = "always";
      RestartSec = 2;
    };
  };
}
