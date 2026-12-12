# ===========================================================================
# modules/desktops/cosmic/cosmic.nix — COSMIC Desktop Environment
#
# COSMIC is System76's Rust-based desktop environment.
# Packaged in nixpkgs — no external flake needed.
#
# This module is the DEFAULT desktop for all non-server hosts.
# It gets enabled in every desktop and laptop host config; remove the import
# to turn it off.
# ===========================================================================

{ config, lib, pkgs, ... }:

{
  services.desktopManager.cosmic.enable = true;

  # COSMIC (services.desktopManager.cosmic.*):
  #   enable                   install COSMIC and its bundled apps
  #   xwayland.enable          XWayland in the COSMIC session (default true)
  #   showExcludedPkgsWarning  warn when a core package is excluded
  #   environment.cosmic.excludePackages  bundled apps to leave out
  # =========================================================================
  # COSMIC Data Control — Wayland clipboard protocol
  #
  # Enables the zwlr_data_control_v1 Wayland protocol, which allows
  # clipboard manager applets (like the one in the COSMIC panel) to read
  # and monitor clipboard content from other applications.
  # Without this, the clipboard applet is visible but non-functional.
  # =========================================================================
  environment.variables.COSMIC_DATA_CONTROL_ENABLED = "1";

  # =========================================================================
  # COSMIC Display Manager
  #
  # The display manager is the login screen you see before the desktop loads.
  # cosmic-greeter is COSMIC's own login screen, designed to match the DE.
  #   enable   run cosmic-greeter (via greetd)
  #   package  greeter build (not set here)
  # =========================================================================
  services.displayManager.cosmic-greeter.enable = true;

  # =========================================================================
  # XWayland — X11 compatibility layer
  #
  # Runs an X server inside the Wayland session so legacy X11 apps
  # (and Electron apps forced to XWayland mode) work without a native
  # Wayland renderer. COSMIC's module may enable this implicitly, but
  # declaring it here makes the dependency explicit and clear.
  # =========================================================================
  programs.xwayland.enable = true;

  # =========================================================================
  # XDG Portal — Desktop integration layer
  #
  # Portals allow sandboxed apps (like Flatpaks) to interact with the
  # desktop — file pickers, screen sharing, notifications, etc.
  # COSMIC provides its own portal implementation.
  # =========================================================================
  xdg.portal = {
    enable = true;
    # xdg-desktop-portal-gtk acts as a fallback for portal interfaces that
    # COSMIC hasn't implemented yet (e.g. some Flatpak app requests).
    # "cosmic;gtk" means: try COSMIC first, fall back to GTK if unavailable.
    extraPortals = [ pkgs.xdg-desktop-portal-cosmic pkgs.xdg-desktop-portal-gtk ];
    config.common.default = "cosmic;gtk";
  };

  # =========================================================================
  # Cursor theme
  #
  # cosmic-comp takes the cursor only from XCURSOR_THEME, not from the theme
  # chosen in Settings. start-cosmic runs a login shell, so export the choice
  # here. A change applies at the next login.
  # =========================================================================
  environment.extraInit = ''
    _cosmic="$HOME/.config/cosmic/com.system76.CosmicTheme"
    _mode=Light
    [ "$(cat "$_cosmic.Mode/v1/is_dark" 2>/dev/null)" = true ] && _mode=Dark
    _cursor=$(sed -n 's/^Some("\(.*\)")$/\1/p' "$_cosmic.$_mode/v2/cursor_theme" 2>/dev/null) || true
    if [ -n "$_cursor" ]; then export XCURSOR_THEME="$_cursor"; fi
    unset _cosmic _mode _cursor
  '';

  # =========================================================================
  # COSMIC-specific packages
  #
  # COSMIC apps (files, text-editor, store, terminal, etc.) are bundled
  # automatically by services.desktopManager.cosmic.enable — no need to
  # list them here. Listing them explicitly breaks evaluation with
  # "undefined variable" whenever a package is renamed.
  #
  # Community COSMIC extensions available in nixpkgs go here.
  # Still on Flatpak (not yet in nixpkgs — migrate when they land):
  #   Clipboard Manager  → io.github.cosmic_utils.cosmic-ext-applet-clipboard-manager
  #   Tempest weather    → com.vintagetechie.CosmicExtAppletTempest
  environment.systemPackages = with pkgs; [
    cosmic-ext-applet-privacy-indicator  # Camera/mic/screen-share indicator in panel
    system76-constellations              # Theme bundles (pkgs/system76-constellations)

    # Extra icon and cursor themes, to pick in Settings > Appearance
    tela-icon-theme
    papirus-icon-theme
    breezex-cursors
  ]
  # Default wallpaper: COSMIC's own points at /usr/share/..., which NixOS does
  # not have. hiPrio so these win over the files cosmic-bg ships.
  ++ map
    (id: lib.hiPrio (pkgs.writeTextDir "share/cosmic/com.system76.CosmicBackground${id}/v1/all" ''
      (
          output: "all",
          source: Path("/run/current-system/sw/share/backgrounds/cosmic/webb-inspired-wallpaper-system76.jpg"),
          filter_by_theme: false,
          rotation_frequency: 3600,
          transition_duration: 500,
          filter_method: Lanczos,
          scaling_mode: Zoom,
          sampling_method: Alphanumeric,
      )
    ''))
    [ "" ".Dark" ".Light" ];

  # =========================================================================
  # PackageKit — D-Bus package management abstraction
  #
  # COSMIC Store queries PackageKit for the "Installed" and "Updates" views.
  # Without this service running, Store logs ServiceUnknown D-Bus errors and
  # cannot list system packages. PackageKit has no Nix backend so it won't
  # manage Nix packages, but the daemon must be present for Store to function.
  # =========================================================================
  services.packagekit.enable = true;

  # =========================================================================
  # Matugen app theming + COSMIC user settings — injected into every HM user
  #
  # home-manager.sharedModules adds these HM modules to all users on any host
  # that imports cosmic/cosmic.nix. No need to import them individually in
  # each user's home.nix — they're automatic for every COSMIC desktop.
  # =========================================================================
  home-manager.sharedModules = [
    ../../services/wallpaper-slideshow.nix
    ./cosmic-themes.nix
  ];

  # =========================================================================
  # Keyring — Secret storage for apps
  #
  # Without a keyring, apps like Zed and browsers that use the Secret Service
  # API (via libsecret) will prompt for a password on every launch instead of
  # reading stored credentials. GNOME Keyring works fine outside of GNOME —
  # it's just a DBus daemon implementing the Secret Service spec.
  #
  # enableGnomeKeyring on the login PAM service makes cosmic-greeter unlock
  # the keyring automatically at login so no separate unlock prompt appears.
  # =========================================================================
  services.gnome.gnome-keyring.enable = true;
  security.pam.services.cosmic-greeter.enableGnomeKeyring = true; # cosmic-greeter's own PAM service, not greetd
  security.pam.services.login.enableGnomeKeyring = true;          # TTY login fallback


}
