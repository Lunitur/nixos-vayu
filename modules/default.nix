{
  config,
  options,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hardware.vayu;
  subsystem =
    description:
    lib.mkOption {
      type = lib.types.bool;
      default = cfg.enable;
      inherit description;
    };
in
{
  imports = [
    ./kernel.nix
    ./firmware.nix
    ./modem.nix
    ./audio.nix
    ./telephony.nix
    ./camera.nix
    ./video.nix
    ./sensors.nix
    ./bluetooth.nix
    ./haptics.nix
    ./usb-gadget.nix
  ];

  options.hardware.vayu = {
    enable = lib.mkEnableOption "Xiaomi Poco X3 Pro (vayu) hardware support";
    kernel.ccache.enable = lib.mkEnableOption "ccache for Vayu kernel builds on the build host";
    kernel.package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.vayuKernel;
      defaultText = lib.literalExpression "pkgs.vayuKernel";
      description = "Vayu kernel package. May be replaced with a cross-compiled package.";
    };
    panel = lib.mkOption {
      type = lib.types.enum [
        "huaxing"
        "tianma"
      ];
      description = "Display panel variant; selects the matching device tree. Must be set for the installed panel. Set to either \"huaxing\" or \"tianma\".";
    };
    modem.enable = subsystem "Enable the Qualcomm modem and SIM provisioning.";
    modem.remoteproc = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Remoteproc instance used to start the modem. By default, find it by name.";
    };
    gnss.enable = lib.mkOption {
      type = lib.types.bool;
      default = cfg.enable && cfg.modem.enable;
      description = "Allow device-initiated GNSS sessions on the Qualcomm modem.";
    };
    audio.enable = subsystem "Enable the Vayu UCM profile and PipeWire.";
    telephony.enable = lib.mkOption {
      type = lib.types.bool;
      default = cfg.enable && cfg.modem.enable && cfg.audio.enable;
      description = "Enable voice-call routing through callaudiod and q6voiced.";
    };
    video.enable = subsystem "Enable the Venus hardware video decoder using stock modem-partition firmware.";
    sensors.enable = lib.mkEnableOption "Qualcomm Sensor Core support using stock Vayu firmware and calibration";
    camera.enable = subsystem "Enable the camera userspace stack.";
    bluetooth.enable = subsystem "Enable Bluetooth and initialize its controller address.";
    bluetooth.address = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}");
      default = null;
      example = "02:12:34:56:78:9A";
      description = "Bluetooth address. When null, derive a stable address from the device identity.";
    };
    usbGadget.enable = lib.mkEnableOption "USB NCM tethering and an authenticated ACM console";
  };

  config = lib.mkIf cfg.enable {
    nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
    nixpkgs.overlays = [ (import ../overlay.nix) ];
    assertions = [
      {
        assertion = pkgs.stdenv.hostPlatform.isAarch64;
        message = "hardware.vayu requires an aarch64 host platform.";
      }
      {
        assertion = !cfg.telephony.enable || (cfg.modem.enable && cfg.audio.enable);
        message = "Vayu telephony requires both modem and audio support.";
      }
      {
        assertion = !cfg.gnss.enable || cfg.modem.enable;
        message = "Vayu GNSS requires modem support.";
      }
      {
        assertion = !cfg.enable || options.hardware.vayu.panel.isDefined;
        message = "Set hardware.vayu.panel to \"huaxing\" or \"tianma\" for the installed display panel.";
      }
    ];
  };
}
