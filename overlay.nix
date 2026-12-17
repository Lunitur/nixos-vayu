final: prev: {
  vayuKernelSource = final.callPackage ./kernel/source.nix { };
  vayuKernel = final.callPackage ./kernel {
    src = final.vayuKernelSource;
    kernelPatches = [ ];
    gpuFirmware = final.vayuFirmware;
  };
  vayuFirmware = prev.fetchgit {
    url = "https://gitlab.com/alinasrullayev/firmware-xiaomi-vayu";
    rev = "9240ae83a70189c7513666a245a72de2c7aaf698";
    hash = "sha256-mE0oUDrNd0+nw6I9yo8l17raFKjqHzJ9CFQAgoPN7UQ=";
  };
  vayuModemManager = prev.modemmanager.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./data/modem/netlink-completion.patch
      ./data/modem/primary-sim.patch
    ];
  });
  vayuTqftpserv = prev.tqftpserv.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace translate.c --replace-fail \
        "/run/current-system/sw/share/uncompressed-firmware" "/run/current-system/firmware/"
    '';
  });
  vayuUcm = prev.symlinkJoin {
    name = "alsa-ucm-conf-vayu";
    paths = [
      prev.alsa-ucm-conf
      (prev.runCommand "vayu-ucm-files" { } ''
        install -Dm644 ${./data/ucm/HiFi.conf} $out/share/alsa/ucm2/Xiaomi/vayu/HiFi.conf
        install -Dm644 ${./data/ucm/VoiceCall.conf} $out/share/alsa/ucm2/Xiaomi/vayu/VoiceCall.conf
        install -Dm644 ${./data/ucm/vayu.conf} \
          "$out/share/alsa/ucm2/conf.d/sm8150/Xiaomi-PocoX3Pro-vayu.conf"
      '')
    ];
  };
  vayuCallaudiod = prev.callaudiod.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./data/callaudiod/active-port.patch
      ./data/callaudiod/startup-discovery.patch
      ./data/callaudiod/call-controls.patch
    ];
    postPatch = (old.postPatch or "") + ''
      cp ${./data/callaudiod/startup-test.c} src/startup-test.c
      cat >> src/meson.build <<'EOF'
      test('startup', executable('startup-test',
        config_h, generated_dbus_sources, libcallaudio_enum_sources,
        'startup-test.c', 'cad-manager.c',
        dependencies: cad_deps,
        include_directories: include_directories('..', '../libcallaudio')))
      EOF
    '';
    doCheck = true;
  });
  vayuQ6voiced = prev.stdenv.mkDerivation {
    pname = "q6voiced";
    version = "0.2.1";
    src = prev.fetchgit {
      url = "https://gitlab.postmarketos.org/postmarketOS/q6voiced.git";
      rev = "c44a403b4fd2fa9e4550b2d997539e68dbe607f3";
      hash = "sha256-iJDEvVU5SyFQpqZntbyax5Y4KzacVNhgk84VDCcEcFM=";
    };
    patches = [
      ./data/q6voiced/start-hostless-streams.patch
      ./data/q6voiced/uplink-test-tone.patch
      ./data/q6voiced/restore-mic-route.patch
      ./data/q6voiced/sync-call-profile.patch
      ./data/q6voiced/retry-call-setup.patch
    ];
    nativeBuildInputs = [ prev.pkg-config ];
    buildInputs = [
      prev.dbus
      prev.alsa-lib
    ];
    buildPhase = ''
      runHook preBuild
      $CC q6voiced.c -o q6voiced -pthread $(pkg-config --cflags --libs dbus-1 alsa)
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -Dm755 q6voiced $out/bin/q6voiced
      runHook postInstall
    '';
  };
  vayuLibcamera = prev.libcamera.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./data/libcamera/sensor-helpers.patch
      ./data/libcamera/stream-sizes.patch
      ./data/libcamera/af.patch
      ./data/libcamera/awb.patch
    ];
    postInstall = (old.postInstall or "") + ''
      install -Dm444 -t $out/share/libcamera/ipa/softisp \
        ${./data/libcamera-tuning}/imx582.yaml \
        ${./data/libcamera-tuning}/ov8856.yaml \
        ${./data/libcamera-tuning}/s5k3t2.yaml
    '';
  });
  # WirePlumber must use this package too: it hosts the libcamera SPA nodes.
  vayuPipewire = (prev.pipewire.override { libcamera = final.vayuLibcamera; }).overrideAttrs (_: {
    # test-context exceeds its 15-second timeout under aarch64 QEMU emulation.
    doCheck = false;
  });
}
