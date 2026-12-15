{
  pkgs,
  lib,
  src,
  version ? "7.0.0",
  modDirVersion ? "${version}-sm8150",
  gpuFirmware ? null,
  kernelPatches ? [ ],
  randstructSeed ? "",
  features ? {
    efiBootStub = true;
    netfilterRPFilter = true;
  },
  # Applied to both target and build package sets to select each compiler.
  stdenvFor ? (packages: packages.stdenv),
}:

let
  buildKernel = pkgs.linuxManualConfig.override {
    buildPackages = pkgs.buildPackages // {
      stdenv = stdenvFor pkgs.buildPackages;
    };
  };

  configLine =
    name: value: if value == "n" then "# CONFIG_${name} is not set" else "CONFIG_${name}=${value}";
  fragment = pkgs.writeText "vayu.config" (
    lib.concatMapAttrsStringSep "\n" configLine (import ./vayu-config.nix)
    # Built-in DRM_MSM needs all three Adreno blobs before the root filesystem is available.
    + lib.optionalString (gpuFirmware != null) ''

      CONFIG_EXTRA_FIRMWARE="qcom/a630_sqe.fw qcom/a640_gmu.bin qcom/sm8150/xiaomi/vayu/a640_zap.mbn"
      CONFIG_EXTRA_FIRMWARE_DIR="${gpuFirmware}/lib/firmware"
    ''
  );

  configfile =
    pkgs.runCommandCC "vayu-kernel-config"
      {
        depsBuildBuild = [ pkgs.buildPackages.stdenv.cc ];
        nativeBuildInputs = with pkgs.buildPackages; [
          bison
          flex
          openssl
          perl
        ];
      }
      ''
        export ARCH=arm64 CROSS_COMPILE=${pkgs.stdenv.cc.targetPrefix}
        make -C ${src} O="$PWD" defconfig
        tr -d '\r' < ${src}/arch/arm64/configs/sm8150.config > sm8150.config
        ${src}/scripts/kconfig/merge_config.sh -m .config sm8150.config ${fragment}
        make -C ${src} O="$PWD" olddefconfig
        cp .config "$out"
      '';
  kernel = buildKernel {
    inherit
      src
      version
      modDirVersion
      configfile
      kernelPatches
      features
      randstructSeed
      ;
    stdenv = stdenvFor pkgs;
    # Match Nixpkgs' generic kernel metadata without building .config during evaluation.
    config = {
      CONFIG_MODULES = "y";
      CONFIG_FW_LOADER = "y";
      CONFIG_RUST = "n";
    };
  };
in
kernel.overrideAttrs (old: {
  # Undo linux-vayu's seed override so Nixpkgs can apply its own randstruct patch.
  prePatch = ''
    sed -Ei 's/^SEED=\$\{3:-(.*)\}$/SEED=\1/' scripts/gen-randstruct-seed.sh
  '';
  nativeBuildInputs = old.nativeBuildInputs ++ lib.optional (gpuFirmware != null) gpuFirmware;
  postInstall = ''
    cp "$buildRoot/.config" "$out/build.config"
  ''
  + old.postInstall;
})
