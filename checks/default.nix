{
  lib,
  pkgs,
  self,
  system,
}:
let
  evaluate =
    module:
    (lib.nixosSystem {
      modules = [
        self.nixosModules.vayu
        {
          nixpkgs.hostPlatform = lib.mkDefault system;
          system.stateVersion = "26.05";
        }
        module
      ];
    }).config;
  vayuConfig =
    settings:
    evaluate {
      nixpkgs.hostPlatform = "aarch64-linux";
      hardware.vayu = {
        enable = true;
        panel = "huaxing";
      }
      // settings;
    };
  disabled = evaluate { };
  enabled = vayuConfig { };
  withoutModem = vayuConfig { modem.enable = false; };
  tianma = vayuConfig { panel = "tianma"; };
  cachedKernel = vayuConfig { kernel.ccache.enable = true; };
  developmentKernel = self.packages.${system}.kernel-dev;
  withDevelopmentKernel = vayuConfig { kernel.package = lib.mkForce developmentKernel; };
  check = name: pkgs.runCommand name { } "touch $out";
in
{
  modules =
    assert disabled.nixpkgs.overlays == [ ];
    assert !disabled.services.pipewire.enable;

    assert !withoutModem.hardware.vayu.telephony.enable;
    assert !withoutModem.hardware.vayu.gnss.enable;
    assert !(withoutModem.systemd.services ? vayu-gnss-setup);
    check "vayu-module-evaluation";
  panel =
    assert enabled.hardware.deviceTree.name == "qcom/sm8150-xiaomi-vayu-huaxing.dtb";
    assert tianma.hardware.deviceTree.name == "qcom/sm8150-xiaomi-vayu-tianma.dtb";
    check "vayu-panel-selection";
  camera-ipa =
    let
      cameraSource = pkgs.applyPatches {
        inherit (pkgs.vayuLibcamera) src patches;
      };
    in
    pkgs.runCommandCC "vayu-camera-ipa"
      {
        nativeBuildInputs = [ pkgs.pkg-config ];
        buildInputs = [ pkgs.vayuLibcamera ];
      }
      ''
        camera=${pkgs.vayuLibcamera}
        $CXX -std=c++20 -UNDEBUG -DLIBCAMERA_BASE_PRIVATE -I${cameraSource}/include \
          ${./camera.cpp} -o test-camera \
          "$camera/lib/libcamera/ipa/ipa_softisp.so" $(pkg-config --cflags --libs libcamera)
        ./test-camera "$camera/share/libcamera/ipa/softisp"
        touch "$out"
      '';
  kernel-development =
    assert withDevelopmentKernel.boot.kernelPackages.kernel.drvPath == developmentKernel.drvPath;
    assert cachedKernel.boot.kernelPackages.kernel.stdenv.cc.cc.isCcache;
    check "vayu-kernel-development";
  modem-provision =
    let
      inherit (enabled.systemd.services) ModemManager vayu-uim-provision;
    in
    assert
      ModemManager.environment.VAYU_UIM_HELPER == toString vayu-uim-provision.serviceConfig.ExecStart;
    assert builtins.elem "vayu-uim-provision.service" ModemManager.after;
    assert !(withoutModem.systemd.services ? vayu-uim-provision);
    pkgs.runCommand "vayu-modem-provision" { } ''
      PYTHONPATH=${../data/modem} ${pkgs.python3}/bin/python3 -B ${./modem.py}
      touch "$out"
    '';
  modemmanager = pkgs.vayuModemManager;
  # Retain the daemon's real startup/routing regression suite.
  callaudiod = pkgs.vayuCallaudiod;
  q6voiced = pkgs.vayuQ6voiced;
}
