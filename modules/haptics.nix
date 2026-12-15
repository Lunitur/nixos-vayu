{
  config,
  lib,
  pkgs,
  ...
}:
lib.mkIf (config.hardware.vayu.enable && config.programs.feedbackd.enable) {
  environment.systemPackages = [
    (pkgs.runCommand "vayu-feedbackd-theme" { } ''
      install -Dm644 ${../data/feedbackd}/xiaomi,vayu.json \
        "$out/share/feedbackd/themes/xiaomi,vayu.json"
    '')
  ];
}
