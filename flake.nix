{
  description = "Reusable NixOS hardware support for the Poco X3 Pro (vayu)";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;
      overlay = import ./overlay.nix;
      pkgsBySystem = lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (
        system:
        import nixpkgs {
          inherit system;
          overlays = [ overlay ];
        }
      );
      forSystems = f: lib.mapAttrs f pkgsBySystem;
      envOr =
        name: fallback:
        let
          value = builtins.getEnv name;
        in
        if value == "" then fallback else value;
    in
    {
      nixosModules = {
        default = self.nixosModules.vayu;
        vayu = ./modules;
        renegade = ./profiles/renegade.nix;
        phosh = ./profiles/phosh.nix;
        stay-awake = ./profiles/stay-awake.nix;
        development = ./profiles/development.nix;
      };
      overlays.default = overlay;
      packages = forSystems (
        system: pkgs:
        let
          kernel =
            if system == "aarch64-linux" then
              pkgs.vayuKernel
            else
              pkgs.pkgsCross.aarch64-multiplatform.vayuKernel;
        in
        {
          inherit kernel;
          default = kernel;
          kernel-dev = import ./kernel/ccache.nix {
            inherit lib kernel;
            ccacheDir = envOr "VAYU_CCACHE_DIR" "/var/cache/ccache";
          };
          inherit (pkgs)
            ccache
            vayuFirmware
            vayuUcm
            vayuCallaudiod
            vayuQ6voiced
            vayuLibcamera
            ;
        }
      );
      checks = forSystems (
        system: pkgs:
        import ./checks {
          inherit
            lib
            pkgs
            self
            system
            ;
        }
      );
      formatter = forSystems (_: pkgs: pkgs.nixfmt-tree);
      devShells = forSystems (
        _: pkgs: {
          default = pkgs.mkShellNoCC {
            packages = with pkgs; [
              android-tools
              dtc
              nixfmt
            ];
          };
        }
      );
    };
}
