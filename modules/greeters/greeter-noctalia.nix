# ===========================================================================
# modules/greeters/greeter-noctalia.nix — noctalia-greeter (greetd)
#
# First-party login greeter for Noctalia v5. Runs under greetd with its own
# bundled wlroots compositor — no SDDM/Qt6 involved.
#
# Turned on by noctalia-dev.greeter.enable, or by noctalia-dev.enable
# (modules/noctalia-dev) together with the other Noctalia parts. Works
# without the Noctalia shell.
#
# What this module owns:
#   - services.greetd + services.displayManager.noctalia-greeter (enabled via nixpkgs'
#     services/display-managers/noctalia-greeter.nix)
#   - Default session — "Umbriel" (Name= from Umbriel's own session .desktop
#     entry, registered automatically by modules/compositors/umbriel).
#     session.default matches by picker label, not id. The default is shared
#     by every host that enables this greeter (Ryzen5900x), so a host with
#     a different compositor would need a per-host default instead.
#   - Cursor theme (BreezeX-Light, matches the Hyprland/Noctalia session —
#     see modules/themes/gtk.nix). Not in nixpkgs; provided by the
#     breezex-cursors overlay (flake.nix). Installed system-wide below so the
#     greeter compositor can find it under /run/current-system/sw/share/icons
#     regardless of which compositor module is paired with this shell.
#
# What this module does NOT own:
#   - Wallpaper/palette sync — appearance.scheme = "Synced" below picks up
#     whatever Noctalia Shell last pushed via Settings -> Security ->
#     Noctalia Greeter -> "Sync Now". That's a manual action in the shell,
#     not something worth replicating declaratively (unlike hypr-sddm's
#     matugen-driven wallpaper copy, which exists because SDDM has no
#     native concept of "the shell's current theme").
#
# Options (services.displayManager.noctalia-greeter.*):
#   enable                   run the greeter under greetd
#   package                  greeter build (default: pkgs.noctalia-greeter)
#   passwordlessSyncUsers    users allowed the appearance-only sync without
#                            a password prompt (Polkit rule)
#   settings                 greeter config: session.default, appearance
#                            (scheme, theme_mode), cursor (theme, size, path)
#   Not set here: extraArgs (extra noctalia-greeter-session args),
#   cursorTheme (name/package; settings.cursor is set directly instead).
# ===========================================================================

{ config, lib, pkgs, ... }:

{
  options.noctalia-dev.greeter.enable = lib.mkEnableOption "the Noctalia login greeter (greetd)";

  config = lib.mkIf config.noctalia-dev.greeter.enable {
    services.displayManager.noctalia-greeter = {
      enable = true;

      # Polkit rule: appearance-only sync from the shell skips the password prompt
      # for every normal user on the host (whoever is logged in can sync).
      passwordlessSyncUsers = lib.attrNames (lib.filterAttrs (_: u: u.isNormalUser) config.users.users);

      settings = {
        session.default = "Umbriel";

        appearance = {
          scheme = "Synced";
          theme_mode = "dark";
        };

        cursor = {
          theme = "BreezeX-Light";
          size = 24;
          path = "/run/current-system/sw/share/icons";
        };
      };
    };

    environment.systemPackages = [ pkgs.breezex-cursors ];
  };
}
