# PipeWire and WirePlumber must both load the patched libcamera stack.
{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.hardware.vayu;
in
lib.mkIf (cfg.enable && cfg.camera.enable) {
  # The session's udmabuf allocator defaults to 64 MiB per frame.
  # An aligned 8000×6000 RGBX buffer needs 183 MiB.
  boot.kernelParams = [ "udmabuf.size_limit_mb=192" ];

  services.pipewire = {
    enable = true;
    package = pkgs.vayuPipewire;
    wireplumber = {
      package = pkgs.wireplumber.override { pipewire = pkgs.vayuPipewire; };
      # WirePlumber otherwise labels both rear sensors "Built-in Back Camera".
      extraConfig."90-vayu-cameras" = {
        "monitor.libcamera.rules" = [
          {
            matches = [ { "device.product.name" = "ov8856"; } ];
            actions.update-props."node.description" = "Ultrawide Camera";
          }
        ];
      };
    };
  };
  environment.systemPackages = with pkgs; [
    vayuLibcamera
    v4l-utils
  ];
}
