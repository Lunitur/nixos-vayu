{
  inputs = {
    vayu.url = "github:Lunitur/nixos-vayu";
    nixpkgs.follows = "vayu/nixpkgs";
  };

  outputs =
    { nixpkgs, vayu, ... }:
    {
      nixosConfigurations.phone = nixpkgs.lib.nixosSystem {
        modules = [
          vayu.nixosModules.vayu
          vayu.nixosModules.renegade
          vayu.nixosModules.phosh
          {
            hardware.vayu.enable = true;
            hardware.vayu.panel = "REPLACE_WITH_PANEL";

            fileSystems."/" = {
              device = "/dev/disk/by-label/nixos";
              fsType = "ext4";
            };
            fileSystems."/boot" = {
              device = "/dev/disk/by-label/ESP";
              fsType = "vfat";
            };

            users.users.phone = {
              isNormalUser = true;
              extraGroups = [
                "wheel"
                "networkmanager"
              ];
              initialHashedPassword = "REPLACE_WITH_HASH";
            };
            services.desktopManager.phosh = {
              user = "phone";
              group = "users";
            };
            system.stateVersion = "26.11";
          }
        ];
      };
    };
}
