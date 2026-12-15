{
  lib,
  options,
  pkgs,
  ...
}:
{
  services.desktopManager.phosh.enable = true;
  services.geoclue2 = {
    enable = lib.mkDefault true;
    enableDemoAgent = lib.mkDefault false;
    whitelistedAgents = lib.mkDefault (
      options.services.geoclue2.whitelistedAgents.default ++ [ "sm.puri.Phosh" ]
    );
  };
  networking.networkmanager.enable = lib.mkDefault true;
  environment.systemPackages = with pkgs; [
    calls
    chatty
    phosh-mobile-settings
    (snapshot.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [
        ../data/snapshot-photo-size.patch
        ../data/snapshot-shutter.patch
      ];
      # GTK can lose its GL context while repainting the live camera view.
      preFixup = (old.preFixup or "") + ''
        gappsWrapperArgs+=(--set GDK_DISABLE gl)
      '';
    }))
  ];
  # Generation switches must not start a getty that conflicts with Phosh.
  systemd.services."getty@tty1".enable = false;
  systemd.services."autovt@tty1".enable = false;
  systemd.services.phosh = {
    conflicts = [ "autovt@tty1.service" ];
    environment = {
      WLR_RENDERER = "vulkan";
      G_RESOURCE_OVERLAYS = "/mobi/phosh/gmobile=${../data/gmobile-display-panel}/mobi/phosh/gmobile";
    };
  };
  i18n.inputMethod.enable = false;
  programs.dconf = {
    enable = true;
    profiles.user.databases = [
      {
        settings = {
          "org/gnome/desktop/a11y/applications".screen-keyboard-enabled = true;
          "mobi/phosh/osk".ignore-hw-keyboards = true;
          "sm/puri/phosh".shell-layout = "device";
        };
        # Session initialization otherwise writes conflicting user defaults.
        lockAll = true;
      }
    ];
  };

  environment.sessionVariables.GSK_RENDERER = "vulkan";

  # Chatty currently pulls in libolm through its Matrix support.
  nixpkgs.config.permittedInsecurePackages = [ "olm-3.2.16" ];
}
