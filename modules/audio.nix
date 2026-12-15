{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.hardware.vayu;
  # ALSA otherwise searches its own store path and misses the Vayu profile.
  ucmEnv.ALSA_CONFIG_UCM2 = "${pkgs.vayuUcm}/share/alsa/ucm2";
in
lib.mkIf (cfg.enable && cfg.audio.enable) {
  environment.systemPackages = [ pkgs.alsa-utils ];
  environment.variables = ucmEnv;
  systemd.user.services.pipewire.environment = ucmEnv;
  systemd.user.services.wireplumber.environment = ucmEnv;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    wireplumber.extraConfig."99-vayu-call-mixer" = {
      "monitor.alsa.rules" = [
        {
          matches = [ { "device.name" = "alsa_card.platform-sound"; } ];
          # Hostless modem audio bypasses PipeWire's software mute.
          actions.update-props."api.alsa.soft-mixer" = false;
        }
      ];
    };
    alsa.enable = true;
    pulse.enable = true;
  };
}
