{
  config,
  options,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.hardware.vayu;
  kernel = cfg.kernel.package;
  package =
    if cfg.kernel.ccache.enable && !(kernel.stdenv.cc.cc.isCcache or false) then
      import ../kernel/ccache.nix { inherit lib kernel; }
    else
      kernel;
in
lib.mkIf cfg.enable {
  boot.kernelPackages = pkgs.linuxPackagesFor package;
  boot.initrd = {
    systemd.tpm2.enable = false;
    systemd.services.systemd-vconsole-setup.enable = false;
    includeDefaultModules = false;
  }
  // lib.optionalAttrs ((options.boot.initrd.systemd.enable.type.name or null) == "bool") {
    systemd.enable = lib.mkDefault true;
  };
  hardware.deviceTree = {
    enable = true;
    name = "qcom/sm8150-xiaomi-vayu-${cfg.panel}.dtb";
  };
  boot.kernelParams = [
    "fw_devlink=off"
    "console=tty0"
    "dwc3.mode=peripheral"
    "fbcon=nodefer"
    # SoftISP capture buffers exhaust the default 32 MiB CMA region.
    "cma=256M"
  ];
  # Virtual console setup can blank the framebuffer during early boot.
  systemd.services.systemd-vconsole-setup.enable = false;
}
