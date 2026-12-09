# ===========================================================================
# modules/desktops/cosmic/cosmic-themes.nix — COSMIC user settings
#
# Theme, icons, fonts and cursor are left at COSMIC's defaults so Settings and
# theme bundles own them. This module only adds:
#   - Blueman desktop entry: hides from app launcher (COSMIC has built-in BT)
#   - COSMIC Files sidebar favorites (network shares via RON format)
#
# Home Manager module: cosmic.nix adds it to home-manager.sharedModules for
# every user on a COSMIC host. Remove it from that list to turn it off.
# ===========================================================================

{ ... }:

{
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
