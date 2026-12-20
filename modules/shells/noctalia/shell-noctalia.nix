# ===========================================================================
# modules/shells/noctalia/shell-noctalia.nix — Noctalia shell layer (v5+)
#
# Noctalia is a C++ Wayland desktop shell (bar, launcher, lock screen,
# idle, wallpaper, theming). The package and the programs.noctalia module
# both come from nixpkgs / Home Manager.
#
# What this module sets up:
#   - programs.noctalia.enable          installs the package
#   - programs.noctalia.systemd.enable  runs it as a systemd user service;
#     the upstream module ties it to graphical-session.target
#   - programs.noctalia.settings        declarative config.toml
#     (wallpaper, theme templates, idle, lock screen, screenshots,
#     session menu, plugins, hooks; see each block below). The
#     wallpaper_changed hook writes ~/.local/share/current-wallpaper so the
#     matugen path unit (themes/theme-matugen.nix) runs.
#   - led-sync template                 on hosts with hardware.openrgb.enable,
#     plus the idle state: rgb-off.service (boot, before the greeter) and
#     powerManagement hooks (off before suspend/shutdown, palette on resume)
# Upstream programs.noctalia options not set here:
#   package          Noctalia build (default: pkgs.noctalia)
#   extraPackages    extra commands on Noctalia's PATH (e.g. for plugins)
#   checkConfig      validate config.toml at build time (default true)
#   customPalettes   extra colour palettes
#
# Theming split: Noctalia's own templates own app theming (kitty, gtk, qt,
# starship, umbriel, pywalfox, papirus-icons, ...). Thunderbird is themed
# live through pywalfox (the add-on is force-installed by
# system/graphical/thunderbird.nix), not the `thunderbird` template: that
# one is userChrome.css, only read at startup. Which templates are on is
# app state (Settings → Theme → Templates, saved to
# ~/.local/state/noctalia/settings.toml), not Nix. matugen
# (themes/theme-matugen.nix) only covers Kvantum, which has no Noctalia
# template. Templates need writable target files, so they must not point at
# Home Manager (read-only store) paths; that is why the fastfetch template
# is off.
#
# Turned on by noctalia-dev.shell.enable, or by noctalia-dev.enable
# (modules/noctalia-dev) together with the other Noctalia parts. The login
# greeter is its own part (noctalia-dev.greeter.enable); unlike wayle it
# does not need greeters/sddm. To switch shell, turn the switch off and
# import shells/wayle plus greeters/sddm.
# ===========================================================================

{ config, lib, pkgs, ... }:

let
  # Pushes the palette's primary color to OpenRGB devices + the Lemokey
  # keyboard. Only wired up on hosts with hardware.openrgb.enable.
  ledSync = pkgs.writeShellApplication {
    name = "led-sync";
    runtimeInputs = [ config.services.hardware.openrgb.package ] ++ (with pkgs; [ gawk gnugrep coreutils ]);
    text = builtins.readFile ./color-sync/led-sync.sh;
  };
in
{
  options.noctalia-dev.shell.enable = lib.mkEnableOption "the Noctalia shell (bar, launcher, lock, theming) for every user";

  config = lib.mkIf config.noctalia-dev.shell.enable {
    home-manager.sharedModules = [
      ({ lib, ... }: {
        programs.noctalia = {
          enable = true;

          # Systemd user service; the upstream module adds the
          # graphical-session.target dependency itself.
          systemd.enable = true;

          # Declarative config.toml — only the fields that differ from
          # Noctalia's defaults.
          settings = {
            # ── Wallpaper ──────────────────────────────────────────────────────
            # Rotates wallpapers from ~/Pictures/Wallpapers (the per-host
            # wallpaper symlink): random order, every 30 min, subfolders
            # included. The wallpaper_changed hook (below) reports each change.
            wallpaper = {
              enabled   = true;
              directory = "~/Pictures/Wallpapers";
              automation = {
                enabled          = true;
                interval_seconds = 1800;
                order            = "random";
                recursive        = true;
              };
            };

            # ── Theme ──────────────────────────────────────────────────────────
            # Dark mode, accent colours taken from the active wallpaper.
            # templates.user adds user templates (input_path rendered with the
            # palette to output_path, optional post_hook) next to the built-in
            # ones toggled in the app.
            theme = {
              mode   = "dark";
              source = "wallpaper";
              templates.user = lib.optionalAttrs config.hardware.openrgb.enable {
                # LED sync: render the bare primary hex, then push it to the
                # RGB hardware (see color-sync/led-sync.sh).
                led-sync = {
                  input_path  = "${pkgs.writeText "led-color" "{{colors.primary.default.hex_stripped}}"}";
                  output_path = "$XDG_CACHE_HOME/noctalia/led-color";
                  post_hook   = "${ledSync}/bin/led-sync";
                };
              } // {
                # Loaded by Firefox as userContent.css (system/graphical/firefox.nix).
                duckduckgo = {
                  input_path  = "${./color-sync/duckduckgo.css}";
                  output_path = "$XDG_CACHE_HOME/noctalia/duckduckgo.css";
                };
              } // lib.optionalAttrs (config.programs.steam.millennium.enable or false) {
                # Steam Enhanced palette; Millennium reads quick.css at Steam start.
                steam-enhanced = {
                  input_path  = "${./color-sync/steam-quick.css}";
                  output_path = "$HOME/.config/millennium/quick.css";
                };
              } // lib.optionalAttrs (pkgs ? mailcraft-accent) {
                mailcraft = {
                  input_path  = "${pkgs.writeText "mailcraft-accent" "{{colors.primary.default.hex}}"}";
                  output_path = "$XDG_CACHE_HOME/noctalia/mailcraft-accent";
                  post_hook   = "${lib.getExe pkgs.mailcraft-accent} \"\${XDG_CACHE_HOME:-$HOME/.cache}/noctalia/mailcraft-accent\"";
                };
              };
            };

            # Noctalia no longer follows the GTK font size (12 here, stock 11),
            # so scale its text up to match.
            accessibility.font_scale = 1.1;

            # ── Idle ───────────────────────────────────────────────────────────
            # Noctalia is the only idle manager (hypridle is not started, so
            # Noctalia owns org.freedesktop.ScreenSaver and honours app
            # inhibits). Desktop: no suspend. Each action is preceded by a 60 s
            # fade, and a timeout is when that fade starts, so: fade at 14 min,
            # lock at 15, fade at 25, screen off at 26. The fade is an overlay
            # layer, hidden by the lock screen, so only the first one is seen.
            idle.pre_action_fade_seconds = 60.0;
            idle.behavior.lock = { action = "lock"; enabled = true; timeout = 840.0; };
            idle.behavior.screen-off = { action = "screen_off"; enabled = true; timeout = 1500.0; };
            idle.behavior.lock-and-suspend.enabled  = false;

            # Dark lock screen with no entry animation: the animation reveals it
            # from the desktop, which flashed full brightness after the fade.
            lockscreen = {
              transition     = [ ];
              tint_color     = "#000000";
              tint_intensity = 0.85;
            };

            # ── Screenshots ────────────────────────────────────────────────────
            # Built-in capture. Only the directory and format are set; other
            # fields (save_to_file, copy_to_clipboard, freeze_screen, ...) keep
            # their defaults.
            shell.screenshot.directory = "~/Pictures/Screenshots";
            # Lossless WebP (quality 100): smaller than PNG, same pixels.
            # Clipboard/pipe output stays PNG regardless.
            shell.screenshot.format  = "webp";
            shell.screenshot.quality = 100;

            # ── Umbriel ────────────────────────────────────────────────────────
            # Both no-ops on any other compositor (noctalia checks isUmbriel()).
            # Close the overview when an app is launched from it, and feed
            # Umbriel's audio-reactive effects from noctalia's PipeWire spectrum.
            shell.umbriel_overview_close_on_launch_enabled = true;
            shell.umbriel_audio_provider_enabled           = true;

            # ── Session panel ──────────────────────────────────────────────────
            # Noctalia's default five actions + reboot to UEFI firmware setup.
            # Declaring the list replaces the defaults, so all of them are
            # spelled out (shortcuts match upstream's 1–5). reboot_uefi refuses
            # to run (logs an error) on non-UEFI boots.
            shell.session.actions = [
              { action = "lock";             shortcut = "1"; }
              { action = "logout";           shortcut = "2"; }
              { action = "lock_and_suspend"; shortcut = "3"; }
              { action = "reboot";           shortcut = "4"; }
              { action = "shutdown";         shortcut = "5"; variant = "destructive"; }
              { action = "reboot_uefi";      shortcut = "6"; }
            ];

            # ── App launching ──────────────────────────────────────────────────
            # Run launcher/dock apps as their own app-*.service units instead of
            # children of noctalia.service — otherwise every home-manager restart
            # of noctalia (most nru runs) kills every app launched through it.
            shell.launch_apps_as_systemd_services = true;

            # ── Plugins ────────────────────────────────────────────────────────
            # nixos-updates: bar badge + panel for pending package/Flatpak updates.
            # Its update_command is app state (Settings → Plugins → ⚙): it
            # opens a floating terminal via `umbriel msg spawn kitty --class
            # nix-updates` (rule in umbriel's window-rules.toml), because the
            # plugin has no terminal setting
            # (noctalia-dev/community-plugins#1237).
            # Declaring any source replaces Noctalia's built-in list, so official
            # and community must be listed here too. Don't add/remove sources via
            # IPC or the GUI: that saves a full source list to the app-owned
            # settings.toml, which then overrides this one.
            plugin_settings."dmopp/nixos-updates" = {
              flake_dir            = "${config.users.users.linuxury.home}/nixos-config";
              check_interval_hours = 1;
            };

            plugins = {
              enabled = [ "dmopp/nixos-updates" ];
              source  = [
                { name = "official";  kind = "git"; location = "https://github.com/noctalia-dev/official-plugins";  enabled = true; }
                { name = "community"; kind = "git"; location = "https://github.com/noctalia-dev/community-plugins"; enabled = true; }
              ];
            };

            # ── Hooks ──────────────────────────────────────────────────────────
            # wallpaper_changed: write the new wallpaper path to the handoff
            # file that the matugen path unit (themes/theme-matugen.nix) watches.
            # $NOCTALIA_WALLPAPER_PATH is set by noctalia before running this.
            hooks.wallpaper_changed =
              ''echo "$NOCTALIA_WALLPAPER_PATH" > "$HOME/.local/share/current-wallpaper"'';
          };
        };
      })

      # =========================================================================
      # Empties shell-autostart.lua — the systemd service above starts Noctalia.
      # Empties shell-active.lua   — Noctalia needs no extra Hyprland binds.
      # hyprland.lua runs both with dofile(); an empty file does nothing.
      # =========================================================================
      ({ lib, ... }: {
        home.activation.noctaliaV5HyprFiles = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
          for _f in \
            "$HOME/dotfiles/hypr/shell-autostart.lua" \
            "$HOME/dotfiles/hypr/shell-active.lua"; do
            [ -d "$(dirname "$_f")" ] && : > "$_f"
          done
        '';

      })

    ];

    # =========================================================================
    # RGB idle state: off (keyboard white) until login, before suspend and at
    # shutdown; the led-sync template recolors at login and on palette change.
    # =========================================================================
    systemd.services.rgb-off = lib.mkIf config.hardware.openrgb.enable {
      description = "Turn RGB lighting off until login";
      wantedBy = [ "multi-user.target" ];
      after    = [ "openrgb.service" ];
      wants    = [ "openrgb.service" ];
      # Before the greeter, so it can never override login's led-sync.
      before   = [ "display-manager.service" ];
      path     = [ config.services.hardware.openrgb.package ];
      serviceConfig = { Type = "oneshot"; TimeoutStartSec = 30; };
      script = ''
        # The server lists no devices until its detection finishes (~20 s max).
        for _ in $(seq 20); do
          openrgb --nodetect --list-devices 2>/dev/null | grep -q '^0:' && break
          sleep 1
        done
        ${ledSync}/bin/led-sync off
      '';
    };

    powerManagement = lib.mkIf config.hardware.openrgb.enable {
      # Runs before suspend/hibernate and at shutdown.
      powerDownCommands = "${ledSync}/bin/led-sync off || true";
      # Re-apply the most recent palette color (newest user cache wins).
      resumeCommands = ''
        f=$(ls -t /home/*/.cache/noctalia/led-color 2>/dev/null | head -n1)
        [ -n "$f" ] && XDG_CACHE_HOME=''${f%/noctalia/led-color} ${ledSync}/bin/led-sync || true
      '';
    };
  };
}
