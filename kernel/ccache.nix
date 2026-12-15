{
  lib,
  kernel,
  ccacheDir ? "/var/cache/ccache",
}:
let
  withCcacheStdenv = kernel.override {
    stdenvFor =
      packages:
      packages.ccacheStdenv.override {
        extraConfig = ''
          export CCACHE_DIR=${lib.escapeShellArg ccacheDir}
          export CCACHE_BASEDIR="$NIX_BUILD_TOP"
          export CCACHE_COMPILERCHECK=content
          export CCACHE_COMPRESS=1
          export CCACHE_MAXSIZE=20G
          export CCACHE_UMASK=007
          if [ ! -w "$CCACHE_DIR" ]; then
            echo "Kernel compiler cache is not writable: $CCACHE_DIR" >&2
            echo "See docs/kernel-development.md for cache setup." >&2
            exit 1
          fi
        '';
      };
  };
in
withCcacheStdenv.overrideAttrs (old: {
  # Compile in /build/source, then move into $dev after compilation. The
  # changing store path would otherwise invalidate every ccache entry.
  preUnpack = "";
  postInstall = ''
    ${old.preUnpack}
    mv "$NIX_BUILD_TOP/source" .
    cd source
  ''
  + old.postInstall;
  env = old.env // {
    NIX_OUTPATH_USED_AS_RANDOM_SEED = "vayu-kernel";
  };
})
