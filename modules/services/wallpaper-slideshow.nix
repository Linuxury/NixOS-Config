# ===========================================================================
# modules/services/wallpaper-slideshow.nix — matugen color sync
#
# COSMIC handles wallpaper rotation; this module themes from whatever image
# cosmic-bg is showing right now (its state file), in the current dark/light
# mode:
#   - app themes (kitty, helix, VS Code, btop, ...) follow it always
#   - the COSMIC theme follows it only while "Matugen Dark"/"Matugen Light" is
#     the active theme; other themes are never touched
#
# Home Manager module: cosmic.nix adds it to home-manager.sharedModules, so
# every user on a COSMIC host gets it. Remove it from that list to turn it off.
# ===========================================================================

{ pkgs, lib, inputs, ... }:

let
  # Noctalia's VS Code template with its Noctalia-only terminal_* colours
  # mapped to matugen roles (same mapping as matugen's kitty template).
  vscodeTemplate = pkgs.runCommand "vscode-noctalia-matugen.json" { } ''
    sed -e 's/terminal_normal_black/surface/;      s/terminal_bright_black/surface_container_highest/' \
        -e 's/terminal_normal_red/error/;          s/terminal_bright_red/on_error_container/' \
        -e 's/terminal_normal_green/secondary_fixed_dim/; s/terminal_bright_green/secondary_fixed/' \
        -e 's/terminal_normal_yellow/tertiary_fixed_dim/; s/terminal_bright_yellow/tertiary_fixed/' \
        -e 's/terminal_normal_blue/on_primary_fixed_variant/;     s/terminal_bright_blue/primary/' \
        -e 's/terminal_normal_magenta/on_secondary_fixed_variant/; s/terminal_bright_magenta/secondary/' \
        -e 's/terminal_normal_cyan/on_tertiary_fixed_variant/;    s/terminal_bright_cyan/tertiary/' \
        -e 's/terminal_normal_white/on_surface_variant/;          s/terminal_bright_white/on_surface/' \
        ${inputs.noctalia-community-templates}/vscode/vscode.json > $out
  '';
in
{
  # =========================================================================
  # Required packages
  # =========================================================================
  home.packages = with pkgs; [
    matugen       # Material You color generator — themes entire desktop
    imagemagick   # dominant color extraction (workaround for matugen 4.x image bug)
    findutils     # find command for wallpaper discovery
    coreutils     # shuf for random selection
    git           # needed by matugenTemplates activation below
    python3       # matugen-cosmic-merge.py and the template post-processing
    jq            # merges the pywalfox template output with the wallpaper path below
  ];

  # =========================================================================
  # matugen templates — clone from InioX/matugen-themes if not present
  # =========================================================================
  home.activation.matugenTemplates = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    TEMPLATES_DIR="$HOME/.config/matugen/templates"
    if [ ! -d "$TEMPLATES_DIR" ]; then
      echo "matugen: cloning templates from InioX/matugen-themes…"
      ${pkgs.git}/bin/git clone --depth=1 \
        https://github.com/InioX/matugen-themes.git \
        "$TEMPLATES_DIR" \
        && echo "matugen: templates ready at $TEMPLATES_DIR" \
        || echo "matugen: WARNING — template clone failed (no internet?). Run manually:"$'\n'"  git clone https://github.com/InioX/matugen-themes ~/.config/matugen/templates"
    fi
  '';

  # =========================================================================
  # Seed files — pre-create empty color files so apps don't fail on first boot
  # =========================================================================
  home.activation.kittyColors = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    COLORS_FILE="$HOME/.config/kitty/colors.conf"
    if [ ! -f "$COLORS_FILE" ]; then
      mkdir -p "$(dirname "$COLORS_FILE")"
      touch "$COLORS_FILE"
    fi

    # kitty.conf is a copy-once file, so an older copy may not load the colours.
    CONF="$HOME/.config/kitty/kitty.conf"
    if [ -f "$CONF" ] && [ ! -L "$CONF" ] && ! grep -qE '^(glob)?include +colors\.conf' "$CONF"; then
      printf '\nglobinclude colors.conf\n' >> "$CONF"
    fi
  '';

  # =========================================================================
  # matugen config.toml
  # =========================================================================
  home.file.".config/matugen/config.toml" = {
    force = true;
    text = ''
      # ===========================================================
      # matugen configuration
      # Generates Material You color themes from wallpaper images
      # Templates from: https://github.com/InioX/matugen-themes
      # ===========================================================

      [config]
      mode = "dark"
      reload_apps = true

      # Repo-tracked (not the InioX clone above) — mirrors this repo's own
      # hand-written starship layout (directory/git/fill/python/rust/jobs/
      # cmd_duration), just with matugen's dynamic colors slotted into the
      # palette instead of static Nord hexes. Same pattern as pywalfox below.
      [templates.starship]
      input_path  = "${inputs.zsh}/starship/starship-colors.toml.template"
      output_path = "~/.config/starship-colors.toml"
      post_hook   = "cp ~/.config/starship-colors.toml ~/.config/starship.toml"

      [templates.gtk]
      input_path  = "~/.config/matugen/templates/templates/gtk-colors.css"
      output_path = "~/.config/gtk-4.0/colors.css"

      # Rendered only; the service below merges and imports it.
      [templates.cosmic]
      input_path  = "~/.config/matugen/templates/templates/cosmic_theme.ron"
      output_path = "~/.cache/matugen/cosmic.ron"
      post_hook   = "python3 ~/.config/matugen/templates/templates/cosmic_postprocess.py ~/.cache/matugen/cosmic.ron"

      [templates.kitty]
      input_path  = "~/.config/matugen/templates/templates/kitty-colors.conf"
      output_path = "~/.config/kitty/colors.conf"
      post_hook   = "pkill -USR1 kitty || true"

      [templates.btop]
      input_path  = "~/.config/matugen/templates/templates/btop.theme"
      output_path = "~/.config/btop/themes/matugen.theme"
      post_hook   = "mkdir -p ~/.config/btop/themes && sed -i 's/^color_theme = .*/color_theme = \"matugen\"/' ~/.config/btop/btop.conf 2>/dev/null || true"

      [templates.zed]
      input_path  = "~/.config/matugen/templates/templates/zed-colors.json"
      output_path = "~/.config/zed/themes/matugen.json"

      # Named noctalia.toml on purpose: the shared Helix config (dotfiles
      # helix/config.toml) sets theme = "noctalia", which Noctalia writes on
      # Hyprland/Umbriel hosts; here matugen fills the same slot from the same
      # Noctalia template, so Helix looks alike on every host. USR1 makes
      # running hx instances reload their config.
      [templates.helix]
      input_path  = "${pkgs.noctalia}/share/noctalia/assets/templates/helix/helix.toml"
      output_path = "~/.config/helix/themes/noctalia.toml"
      post_hook   = "pkill -USR1 -x hx || true"

      # Same trick for VS Code: fill the Noctalia theme extension's colour
      # file (any installed version). The extension marks it _watch, so VS Code
      # picks up new colours live. No extension installed → nothing copied.
      [templates.vscode]
      input_path  = "${vscodeTemplate}"
      output_path = "~/.cache/matugen/vscode-noctalia.json"
      post_hook   = "for d in ~/.vscode/extensions/noctalia.noctaliatheme-*/themes; do [ -d $d ] && cp ~/.cache/matugen/vscode-noctalia.json $d/NoctaliaTheme-color-theme.json; done; true"

      # Repo-tracked (not the InioX clone above) — feeds pywalfox's color
      # source, merged with the wallpaper path into ~/.cache/wal/colors.json
      # by the jq step below. Reuses kitty's own color0-15 mapping.
      [templates.pywalfox]
      input_path  = "${inputs.dotfiles}/hypr/pywalfox-colors.json.template"
      output_path = "~/.cache/matugen/pywal-colors-raw.json"

      ${lib.optionalString (pkgs ? mailcraft-accent) ''
        [templates.mailcraft]
        input_path  = "${pkgs.writeText "mailcraft-accent" "{{colors.primary.default.hex}}"}"
        output_path = "~/.cache/matugen/mailcraft-accent"
        post_hook   = "${lib.getExe pkgs.mailcraft-accent} ~/.cache/matugen/mailcraft-accent"
      ''}
    '';
  };

  # =========================================================================
  # Wallpaper color sync service
  #
  # Triggered by the path unit below (wallpaper rotated or picked, mode or
  # theme switched) and by the timer (login / catch-up).
  # =========================================================================
  systemd.user.services.wallpaper-color-sync = {
    Unit = {
      Description = "Sync matugen colors with the wallpaper on screen";
      After       = [ "graphical-session.target" ];
      StartLimitIntervalSec = 0;
    };

    Service = {
      Type        = "oneshot";
      Environment = [
        "SHELL=/bin/sh"
        "PATH=/run/current-system/sw/bin:/etc/profiles/per-user/%u/bin:/usr/bin:/bin"
      ];
      ExecStart = "${pkgs.writeShellScript "wallpaper-color-sync" ''
        set -euo pipefail

        COSMIC="$HOME/.config/cosmic"
        STATE="$HOME/.local/state/cosmic/com.system76.CosmicBackground/v1/wallpapers"
        LOG="$HOME/.local/share/wallpaper-slideshow.log"
        STAMP="$HOME/.local/share/last-matugen-wallpaper"

        log() {
          echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG"
        }

        # cosmic-bg records the image it is showing, slideshow included.
        WALLPAPER=$(grep -oP 'Path\("\K[^"]+' "$STATE" 2>/dev/null | head -1 || true)
        [ -f "$WALLPAPER" ] || exit 0

        MODE=Dark
        [ "$(cat "$COSMIC/com.system76.CosmicTheme.Mode/v1/is_dark" 2>/dev/null)" = false ] && MODE=Light
        THEME=$(cat "$COSMIC/com.system76.CosmicTheme.$MODE/v2/name" 2>/dev/null || true)

        # Run once per (image, mode, theme). Importing the theme rewrites the
        # watched files, so this also stops the loop.
        KEY="$WALLPAPER|$MODE|$THEME"
        [ "$KEY" = "$(cat "$STAMP" 2>/dev/null || true)" ] && exit 0

        DOMINANT_HEX=$(convert "$WALLPAPER" -resize 1x1\! -format "%[hex:u]" info: 2>/dev/null)
        [ -n "$DOMINANT_HEX" ] || { log "WARNING: ImageMagick failed on $WALLPAPER"; exit 0; }

        log "Color sync: $MODE, $WALLPAPER, #$DOMINANT_HEX"
        # matugen 4.x can crash after a few templates (HashMap order), so run
        # it three times.
        rm -f "$HOME/.cache/matugen/cosmic.ron"
        for _ in 1 2 3; do
          matugen color hex "#''${DOMINANT_HEX:0:6}" -m "''${MODE,,}" >> "$LOG" 2>&1 || true
        done

        if [ "$THEME" = "\"Matugen $MODE\"" ] && [ -f "$HOME/.cache/matugen/cosmic.ron" ]; then
          # Settings, if open, can write its old copy back over the built theme
          # a few seconds after a mode switch, so check and import again.
          built() { (cd "$COSMIC/com.system76.CosmicTheme.$MODE/v2" && cat accent background) | md5sum; }
          if python3 ${./matugen-cosmic-merge.py} "$HOME/.cache/matugen/cosmic.ron" \
              "$COSMIC/com.system76.CosmicTheme.$MODE.Builder/v2" "$MODE" \
              "$HOME/.cache/matugen/cosmic-merged.ron" >> "$LOG" 2>&1; then
            for attempt in 1 2 3; do
              # Import also switches COSMIC to the theme's mode, so stop if the
              # mode or theme was changed meanwhile.
              now=Dark
              [ "$(cat "$COSMIC/com.system76.CosmicTheme.Mode/v1/is_dark" 2>/dev/null)" = false ] && now=Light
              [ "$now" = "$MODE" ] || break
              [ "$(cat "$COSMIC/com.system76.CosmicTheme.$MODE/v2/name" 2>/dev/null)" = "$THEME" ] || break
              cosmic-settings appearance import "$HOME/.cache/matugen/cosmic-merged.ron" >> "$LOG" 2>&1 \
                || { log "WARN COSMIC theme import failed"; break; }
              imported=$(built)
              sleep 8
              [ "$(built)" = "$imported" ] && break
              log "COSMIC theme was overwritten (attempt $attempt)"
            done
          else
            log "WARN COSMIC theme merge failed"
          fi
        fi

        # Key order in the source JSON is load-bearing: pywalfox reads colours
        # by position, so never pipe this through jq -S.
        mkdir -p "$HOME/.cache/wal"
        if [ -f "$HOME/.cache/matugen/pywal-colors-raw.json" ]; then
          jq --arg wallpaper "$WALLPAPER" '{wallpaper: $wallpaper, colors: .}' \
            "$HOME/.cache/matugen/pywal-colors-raw.json" > "$HOME/.cache/wal/colors.json" \
            || log "WARN pywal colors sync failed"
          # Firefox only rereads the file when told to; no-op if it is closed.
          pywalfox update >> "$LOG" 2>&1 || true
        fi

        echo "$KEY" > "$STAMP"
      ''}";
    };
  };

  systemd.user.paths.wallpaper-color-sync = {
    Unit.Description = "Watch the shown wallpaper, mode and theme";
    Path.PathChanged = [
      "%h/.local/state/cosmic/com.system76.CosmicBackground/v1/wallpapers"
      "%h/.config/cosmic/com.system76.CosmicTheme.Mode/v1/is_dark"
      "%h/.config/cosmic/com.system76.CosmicTheme.Dark/v2/name"
      "%h/.config/cosmic/com.system76.CosmicTheme.Light/v2/name"
    ];
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # =========================================================================
  # Timer — runs color sync on login and periodically
  #
  # Catches wallpaper changes that don't trigger a config file write
  # (e.g. COSMIC's internal slideshow rotation using source: Path(dir)).
  # Fires once on login, then every 10 minutes to stay in sync.
  # =========================================================================
  systemd.user.timers.wallpaper-color-sync = {
    Unit = {
      Description = "Periodic matugen color sync";
    };

    Timer = {
      OnBootSec        = "30s";
      OnUnitActiveSec  = "10min";
      Persistent       = true;
      Unit             = "wallpaper-color-sync.service";
    };

    Install = {
      WantedBy = [ "timers.target" ];
    };
  };
}
