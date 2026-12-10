# ===========================================================================
# modules/desktops/cosmic/cosmic-themes.nix — COSMIC user settings
#
# Theme, icons, fonts and cursor are left at COSMIC's defaults so Settings and
# theme bundles own them. This module only adds:
#   - "Matugen Dark/Light": name, Tela icons and BreezeX cursor on the two Custom themes
#   - Blueman desktop entry: hides from app launcher (COSMIC has built-in BT)
#   - COSMIC Files sidebar favorites (network shares via RON format)
#
# Home Manager module: cosmic.nix adds it to home-manager.sharedModules for
# every user on a COSMIC host. Remove it from that list to turn it off.
# ===========================================================================

{ lib, ... }:

{
  # =========================================================================
  # "Matugen Dark" / "Matugen Light" themes
  #
  # Settings creates one saved "Custom" theme per mode. The two names must
  # differ, or Settings renames one to "Matugen 2". Re-assert their name,
  # icons and cursor on every activation; colours and wallpaper are not
  # touched. The live theme is changed only when it is one of these two.
  # =========================================================================
  home.activation.cosmicMatugenThemes = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    cosmic="$HOME/.config/cosmic"
    put() { if [ -d "''${1%/*}" ]; then printf '%s' "$2" > "$1"; fi; }
    dress() {
      put "$1/icon_theme" '"Tela"'
      put "$1/cursor_theme" 'Some("BreezeX-Light")'
    }
    for mode in Dark Light; do
      saved="$cosmic/com.system76.CosmicThemeBundle.custom-''${mode,,}"
      [ -f "$saved.Theme/v2/name" ] || continue
      put "$saved.Theme/v2/name" "\"Matugen $mode\""
      dress "$saved.Theme/v2"
      dress "$saved.Builder/v2"

      live="$cosmic/com.system76.CosmicTheme.$mode"
      case "$(cat "$live/v2/name" 2>/dev/null)" in
        "\"Custom $mode\""|"\"Matugen $mode\""|'"Matugen"'|'"Matugen 2"')
          put "$live/v2/name" "\"Matugen $mode\""
          dress "$live/v2"
          dress "$live.Builder/v2"
          ;;
      esac
    done
  '';

  # =========================================================================
  # Blueman — hide launcher entry on COSMIC
  #
  # COSMIC has its own Bluetooth panel applet. The blueman-applet autostart
  # is suppressed system-wide in core.nix via environment.etc.
  # This entry hides blueman-manager from the app launcher — it avoids a
  # duplicate "Bluetooth Manager" entry alongside COSMIC's own BT panel.
  # The binary remains available if called directly (e.g. for pairing).
  # =========================================================================
  home.file.".local/share/applications/blueman-manager.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Bluetooth Manager
    Exec=blueman-manager
    Hidden=true
  '';

  # =========================================================================
  # COSMIC Files — sidebar favorites
  #
  # COSMIC Files reads favorites from this RON file. Custom mount points
  # use the Path() variant — the last path segment becomes the display name,
  # so capitalized paths show as "Media-Server", "MinisForum", etc.
  #
  # Local drives appear automatically in COSMIC's Devices section —
  # only network shares need explicit entries here.
  #
  # Missing paths (e.g. on a laptop not on home LAN) are silently skipped.
  # =========================================================================
  home.file.".config/cosmic/com.system76.CosmicFiles/v1/favorites" = {
    force = true;
    text = ''
      [
          Home,
          Documents,
          Downloads,
          Music,
          Pictures,
          Videos,
          Path("/mnt/Media-Server"),
          Path("/mnt/MinisForum"),
          Path("/mnt/Torrents"),
      ]
    '';
  };
}
