# ===========================================================================
# modules/services/auto-update/auto-update.nix — Automatic System Updates
#
# Two-tier update model:
#
#   ┌─────────────────────────────────────────────────────────────────────┐
#   │ PRIMARY HOST (isPrimary = true — Ryzen5900x)                        │
#   │   On demand only — nru, or the Update button of the nixos-updates   │
#   │   Noctalia plugin (checks for new package versions in background).  │
#   │   nixos-auto-update [--force] does the same unattended:             │
#   │     1. git pull --autostash (sync any remote config changes)        │
#   │     2. nix flake update → advances nixpkgs pin in flake.lock        │
#   │     3. nixos-rebuild switch --flake /local/nixos-config#hostname    │
#   │     4. git commit + push flake.lock → other hosts see new packages  │
#   │     5. Vault log + desktop toast + email on failure                 │
#   └─────────────────────────────────────────────────────────────────────┘
#   ┌─────────────────────────────────────────────────────────────────────┐
#   │ NON-PRIMARY HOSTS (isPrimary = false, default)                      │
#   │   40 min after a graphical login (user timer):                      │
#   │     1. curl GitHub → compare HEAD to last-built rev                 │
#   │     2. Skip silently if same rev AND last build < 30 days ago       │
#   │     3. Toast "update in 5 min", wait 5 min (nru can take over)      │
#   │     4. nixos-rebuild switch --flake github:linuxury/nixos-config    │
#   │     5. Record new rev to /etc/nixos-last-update-rev                 │
#   │     6. Vault log + desktop toast + email on failure                 │
#   │   Weekly (system.autoUpgrade, schedule option, default Sunday       │
#   │   03:00; hosts set their own time):                                 │
#   │     → Rebuilds from GitHub; the only unattended path on servers     │
#   └─────────────────────────────────────────────────────────────────────┘
#
# Per-host configuration:
#   services.nixos-auto-update.primaryUser    = "babylinux"; # default: linuxury
#   services.nixos-auto-update.isPrimary      = true;         # Ryzen5900x only
#   services.nixos-auto-update.nixosConfigPath = "/home/linuxury/nixos-config";
#
# Unattended triggers (weekly timer + session-start service) run only when
#   services.nixos-auto-update.enable = true (the default). The
#   nixos-auto-update command itself is always available for manual use
#   (nru, Noctalia plugin).
# ===========================================================================

{ config, pkgs, lib, ... }:

let
  notifyScript    = ./scripts/notify-update-result.sh;
  nixosLogRebuild = pkgs.writeShellScriptBin "nixos-log-rebuild"
    (builtins.readFile ./scripts/nixos-log-rebuild.sh);
  cfg             = config.services.nixos-auto-update;
in

{
  # =========================================================================
  # Options
  # =========================================================================
  options.services.nixos-auto-update = {

    enable = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = ''
        Run unattended updates (system.autoUpgrade timer + session-start user
        service) on non-primary hosts. Manual runs are unaffected.
      '';
    };

    primaryUser = lib.mkOption {
      type        = lib.types.str;
      default     = "linuxury";
      description = ''
        Primary user on this host. Vault writes, notification ownership, and
        the smtp-app-password secret are all scoped to this user.
        Set it to the user who owns the machine (e.g. "babylinux" or "alex").
      '';
    };

    isPrimary = lib.mkOption {
      type        = lib.types.bool;
      default     = false;
      description = ''
        When true, this host owns the nixpkgs update cycle:
          - Runs nix flake update to advance the nixpkgs pin
          - Builds from the local nixos-config directory (not GitHub)
          - Commits and pushes the updated flake.lock to GitHub
        All other hosts then rebuild from GitHub and receive the new packages.
        Set to true on exactly ONE host — the admin's primary machine.
      '';
    };

    nixosConfigPath = lib.mkOption {
      type        = lib.types.str;
      default     = "/home/linuxury/nixos-config";
      description = ''
        Absolute path to the nixos-config git repository on this host.
        Only used when isPrimary = true. The primaryUser must have write
        access and a working git push credential (SSH key to GitHub).
      '';
    };

    schedule = lib.mkOption {
      type        = lib.types.str;
      default     = "Sun 03:00";
      description = ''
        systemd OnCalendar expression for the system.autoUpgrade timer.
        Defaults to weekly, Sunday 3am. Override per-host to stagger hosts.
        Examples: "Sun 03:00" (weekly), "*-*-* 03:00" (daily 3am).
        Graphical hosts also check 40 min after login, so on them the timer
        is a catch-all for machines left on without anyone logged in.
      '';
    };

    notifyBeforeUpdate = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = ''
        Show a desktop notification 5 minutes before the login-time update
        starts, so the user can run nru themselves instead. The 5-minute wait
        happens either way.
      '';
    };

  };

  # =========================================================================
  # Config
  # =========================================================================
  config = {

  # =========================================================================
  # Email — msmtp (lightweight SMTP client, no daemon)
  #
  # Used by notify-update-result.sh to send failure emails.
  # Only invoked when an update fails — zero overhead otherwise.
  #
  # Requires agenix secret: smtp-app-password
  # Generate Gmail app password at: https://myaccount.google.com/apppasswords
  #
  #   enable        install msmtp and write /etc/msmtprc
  #   setSendmail   point the system sendmail wrapper at msmtp
  #   defaults      settings shared by every account (port, tls, aliases)
  #   accounts      named SMTP accounts; "default" is used when none is given
  #   package       msmtp build to install
  #   extraConfig   raw lines appended to /etc/msmtprc
  # =========================================================================
  programs.msmtp = {
    enable = true;
    setSendmail = true;
    defaults = {
      aliases = "/etc/aliases";
      port = 587;
      tls = true;
      tls_starttls = true;
    };
    accounts.default = {
      host = "smtp.gmail.com";
      auth = true;
      # user/from are passed by notify-update-result.sh (--user/--from),
      # read at runtime from the notify-email agenix secret.
      passwordeval = "cat /run/agenix/smtp-app-password";
    };
  };

  # SMTP password via agenix — owned by the primary user so the
  # notify-vault@ service (which runs as primaryUser) can read it.
  age.secrets.smtp-app-password = {
    file  = ../../../secrets/notifications/smtp-app-password.age;
    mode  = "0400";
    owner = cfg.primaryUser;
  };

  # Notification address (sender and recipient), read by notify-update-result.sh.
  age.secrets.notify-email = {
    file  = ../../../secrets/notifications/notify-email.age;
    mode  = "0400";
    owner = cfg.primaryUser;
  };

  # =========================================================================
  # Scheduled weekly update — safety net for always-on machines
  #
  # Rebuilds from GitHub once a week (cfg.schedule), picking up whatever
  # flake.lock the primary pushed that week. Non-primary hosts only — the primary never
  # updates unattended; its user decides when, via the nixos-updates Noctalia
  # plugin or nru.
  #
  # Persistent = true: a missed 3am slot (machine off) fires on next boot.
  #
  #   enable              add the nixos-upgrade service and timer
  #   flake               flake URI of the config to build (replaces channel)
  #   dates               OnCalendar schedule (here cfg.schedule)
  #   allowReboot         reboot when the new generation changes kernel/initrd
  #   randomizedDelaySec  random start delay so hosts don't all build at once
  #   persistent          run a missed slot at next boot
  #   Not set here: operation (switch | boot), flags (extra nixos-rebuild
  #   args), channel / upgrade (channel-based hosts), fixedRandomDelay,
  #   rebootWindow { lower upper }, runGarbageCollection.
  # =========================================================================
  system.autoUpgrade = lib.mkIf (cfg.enable && !cfg.isPrimary) {
    enable             = true;
    flake              = "github:linuxury/nixos-config";
    dates              = cfg.schedule;
    allowReboot        = false;
    randomizedDelaySec = "45min";
    persistent         = true;
  };

  # =========================================================================
  # Vault notification service — writes to Obsidian vault as primaryUser
  #
  # This system service runs as the host's primary user, regardless of who
  # triggered the update (root via weekly timer, or any user via session
  # start). This ensures vault writes land in the right ~/Obsidian with
  # correct ownership for Syncthing to sync.
  #
  # Called via: systemctl start notify-vault@success.service
  #             systemctl start notify-vault@failure.service
  #
  # XDG_RUNTIME_DIR uses the primary user's pinned UID (modules/users/uids.nix).
  # =========================================================================
  systemd.services."notify-vault@" = {
    description = "Write update notification to Obsidian vault (%i)";
    # These packages are not in the minimal system service PATH — must be explicit
    path = with pkgs; [ hostname coreutils gnugrep gnused gawk nix msmtp libnotify curl nixosLogRebuild ];
    serviceConfig = {
      Type      = "oneshot";
      User      = cfg.primaryUser;
      Group     = "users";
      ExecStart = "${pkgs.bash}/bin/bash ${notifyScript} %i /var/log/nixos-auto-update.log";
      # notify-send needs XDG_RUNTIME_DIR + D-Bus session socket
      # msmtp needs HOME to find its config
      Environment = [
        "XDG_RUNTIME_DIR=/run/user/${toString config.users.users.${cfg.primaryUser}.uid}"
        "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/${toString config.users.users.${cfg.primaryUser}.uid}/bus"
        "HOME=/home/${cfg.primaryUser}"
      ];
    };
  };

  # =========================================================================
  # Weekly schedule notification hooks
  #
  # system.autoUpgrade has no built-in hooks. These systemd overrides
  # trigger notify-vault@.service (which runs as primaryUser) when the
  # weekly update succeeds or fails.
  # =========================================================================
  systemd.services.nixos-upgrade.onSuccess = [ "notify-vault@success.service" ];
  systemd.services.nixos-upgrade.onFailure = [ "notify-vault@failure.service" ];

  # Boot-time race guard: a missed 3am slot fires the persistent timer
  # immediately on boot, which can collide with an interactive nru run
  # right after login — both hit "Unit already loaded" on the same
  # transient unit. ExecCondition skips the auto-upgrade (CONDITION
  # result, no failure email) if the machine booted <20min ago. On graphical
  # hosts the login check covers the skipped run; servers rarely reboot.
  systemd.services.nixos-upgrade.serviceConfig.ExecCondition = lib.mkIf (!cfg.isPrimary) (
    pkgs.writeShellScript "nixos-upgrade-boot-guard" ''
      uptime_secs=$(awk '{print int($1)}' /proc/uptime)
      if [ "$uptime_secs" -lt 1200 ]; then
        echo "System booted ''${uptime_secs}s ago (<20min) — skipping to avoid race with interactive nru"
        exit 1
      fi
    ''
  );

  # =========================================================================
  # Update log and stamp files — pre-created with primaryUser ownership
  #
  # /var/log/ and /etc/ are root-owned; tmpfiles creates these up front so
  # the update script (running as primaryUser) can write to them directly.
  # =========================================================================
  systemd.tmpfiles.rules = [
    "f /var/log/nixos-auto-update.log  0640 ${cfg.primaryUser} users -"
    # Stamp files are world-writable so any logged-in user running the session-start
    # service can write them — the primaryUser is the typical writer, but a secondary
    # user (e.g. linuxury SSHing into babylinux's machine) must not cause a false
    # "rebuild failed" report just because they can't write to a root-owned file.
    "f /etc/nixos-last-update-time     0666 root root -"
    "f /etc/nixos-last-update-rev      0666 root root -"
  ];

  # =========================================================================
  # Update script
  #
  # Two code paths:
  #
  #   isPrimary = true  — runs nix flake update, builds from local repo,
  #                       commits + pushes flake.lock so other hosts benefit
  #
  #   isPrimary = false — checks GitHub HEAD rev against last-built rev,
  #                       skips if nothing changed (with 30-day fallback),
  #                       builds from GitHub with the primary's updated lock
  # =========================================================================
  environment.systemPackages = [
    nixosLogRebuild
  ] ++ lib.optionals cfg.isPrimary [ pkgs.git ]
    ++ [
    (pkgs.writeShellScriptBin "nixos-auto-update" ''
      #!/usr/bin/env bash
      set -euo pipefail

      # ── Arguments ────────────────────────────────────────────────────────
      FORCE=false
      CHECK_ONLY=false
      case "''${1:-}" in
        --force|-f) FORCE=true ;;
        --check)    CHECK_ONLY=true ;;
        --help|-h)
          echo "Usage: nixos-auto-update [--force | --check]"
          echo "  --force, -f   Bypass update check, run immediately"
          echo "  --check       Only decide: exit 0 if an update is needed, 2 if not"
          exit 0
          ;;
      esac

      # ── Configuration ─────────────────────────────────────────────────────
      IS_PRIMARY="${if cfg.isPrimary then "true" else "false"}"
      NIXOS_CONFIG_PATH="${cfg.nixosConfigPath}"
      TIMESTAMP_FILE="/etc/nixos-last-update-time"
      REV_FILE="/etc/nixos-last-update-rev"
      FLAKE="github:linuxury/nixos-config"
      HOSTNAME=$(hostname)
      LOG_FILE="/var/log/nixos-auto-update.log"
      REMOTE_REV=""

      # ── Logging ──────────────────────────────────────────────────────────
      log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"; }

      # ── Reboot check ─────────────────────────────────────────────────────
      reboot_required() {
        local current installed
        current=$(uname -r)
        installed=$(ls /run/current-system/kernel-modules/lib/modules/ 2>/dev/null | head -1)
        [[ -n "$installed" && "$current" != "$installed" ]]
      }

      # ── Transient error check ─────────────────────────────────────────────
      is_transient_error() {
        grep -qiE "timed out|timeout|connection refused|couldn't connect|network" \
          "$LOG_FILE" 2>/dev/null
      }

      # ── Update-needed decision ────────────────────────────────────────────
      if [[ "$FORCE" == "true" ]]; then
        log "Force flag — proceeding with update"

      elif [[ "$IS_PRIMARY" == "true" ]]; then
        # Primary: at most once every 20h to avoid hammering on repeated logins
        last_update=0
        [[ -f "$TIMESTAMP_FILE" ]] && last_update=$(cat "$TIMESTAMP_FILE" 2>/dev/null || echo 0)
        now=$(date +%s)
        diff_hours=$(( (now - last_update) / 3600 ))
        if [[ $diff_hours -lt 20 ]]; then
          log "Primary host: updated ''${diff_hours}h ago — next update after 20h elapsed"
          exit 2
        fi
        log "Primary host: ''${diff_hours}h since last update — running full update"

      else
        # Non-primary: rebuild only when GitHub HEAD rev changed.
        # curl is used (not git ls-remote) — git is not installed on babylinux/alex
        # machines. The vnd.github.sha media type returns the 40-char SHA as plain
        # text with no JSON parsing. Falls back to time-based check if unreachable.
        REMOTE_REV=$(curl -sf --max-time 10 \
          -H "Accept: application/vnd.github.sha" \
          "https://api.github.com/repos/linuxury/nixos-config/commits/main" \
          2>/dev/null) || true
        LAST_REV=$(cat "$REV_FILE" 2>/dev/null || echo "")

        if [[ -n "$REMOTE_REV" && "$REMOTE_REV" == "$LAST_REV" ]]; then
          # Rev is same — check 30-day safety fallback
          last_update=0
          [[ -f "$TIMESTAMP_FILE" ]] && last_update=$(cat "$TIMESTAMP_FILE" 2>/dev/null || echo 0)
          now=$(date +%s)
          diff_days=$(( (now - last_update) / 86400 ))
          if [[ $diff_days -lt 30 ]]; then
            log "Already at ''${REMOTE_REV:0:8} — no changes in ''${diff_days}d, skipping"
            exit 2
          fi
          log "Rev unchanged but 30-day fallback triggered (''${diff_days}d since last build)"
        elif [[ -n "$REMOTE_REV" ]]; then
          log "GitHub HEAD: ''${REMOTE_REV:0:8}, last built: ''${LAST_REV:0:8} — update needed"
        else
          # GitHub unreachable — fall back to 7-day time check
          log "GitHub unreachable — falling back to time-based check"
          last_update=0
          [[ -f "$TIMESTAMP_FILE" ]] && last_update=$(cat "$TIMESTAMP_FILE" 2>/dev/null || echo 0)
          now=$(date +%s)
          diff_days=$(( (now - last_update) / 86400 ))
          if [[ $diff_days -lt 7 ]]; then
            log "GitHub unreachable and last build was ''${diff_days}d ago — skipping"
            exit 2
          fi
          log "GitHub unreachable but ''${diff_days}d since last build — forcing rebuild"
        fi
      fi

      [[ "$CHECK_ONLY" == "true" ]] && exit 0

      log "Starting NixOS system update..."

      # ── Start notifications ────────────────────────────────────────────
      curl -s --max-time 10 \
        -H "Title: Update Starting — $HOSTNAME" \
        -H "Priority: low" \
        -H "Tags: arrows_counterclockwise" \
        -d "Fetching latest config and rebuilding... $(date '+%H:%M')" \
        "http://media-server:2586/nixos-updates" 2>/dev/null || true

      notify-send \
        --app-name "NixOS Update" \
        --icon "system-software-update" \
        --urgency normal \
        "NixOS Update Starting" \
        "Rebuilding system in the background..." 2>/dev/null || true

      # ── Primary: git pull + nix flake update ─────────────────────────
      if [[ "$IS_PRIMARY" == "true" ]]; then
        log "Pulling latest remote changes..."
        git -C "$NIXOS_CONFIG_PATH" pull --rebase --autostash 2>&1 | tee -a "$LOG_FILE" || \
          log "WARN: git pull failed — continuing with local state"

        log "Updating nixpkgs pin (nix flake update)..."
        nix flake update --flake "$NIXOS_CONFIG_PATH" 2>&1 | tee -a "$LOG_FILE"

        FLAKE_REF="$NIXOS_CONFIG_PATH"
      else
        FLAKE_REF="$FLAKE"
      fi

      # ── Dry-build — validate config before applying anything ──────────
      log "Running dry-build to validate configuration..."
      if ! sudo nixos-rebuild dry-build --flake "$FLAKE_REF#$HOSTNAME" >> "$LOG_FILE" 2>&1; then
        log "ERROR: dry-build failed — configuration has errors, aborting"
        exit 1
      fi
      log "Dry-build passed — proceeding with rebuild"

      # ── Rebuild ────────────────────────────────────────────────────────
      # Capture exit code explicitly. nixos-rebuild returns:
      #   0 = success
      #   1 = build/activation failure (real error)
      #   4 = unit activation warnings (e.g. fwupd-refresh timeout) — build
      #       succeeded; treating this as failure causes spurious notifications.
      log "Running nixos-rebuild switch..."
      rebuild_exit=0
      sudo nixos-rebuild switch --flake "$FLAKE_REF#$HOSTNAME" >> "$LOG_FILE" 2>&1 || rebuild_exit=$?
      if [[ $rebuild_exit -eq 1 ]]; then
        log "ERROR: nixos-rebuild failed"
        if is_transient_error; then
          log "Transient error detected — retrying in 5 minutes..."
          sleep 300
          log "Retrying nixos-rebuild switch..."
          retry_exit=0
          sudo nixos-rebuild switch --flake "$FLAKE_REF#$HOSTNAME" >> "$LOG_FILE" 2>&1 || retry_exit=$?
          if [[ $retry_exit -eq 1 ]]; then
            log "ERROR: rebuild failed again after retry"
            exit 1
          fi
          log "Rebuild succeeded on retry"
        else
          exit 1
        fi
      elif [[ $rebuild_exit -ne 0 ]]; then
        log "Rebuild succeeded with unit activation warnings (exit $rebuild_exit)"
      fi

      # ── Primary: commit + push updated flake.lock ─────────────────────
      if [[ "$IS_PRIMARY" == "true" ]]; then
        if ! git -C "$NIXOS_CONFIG_PATH" diff --quiet flake.lock 2>/dev/null; then
          log "flake.lock updated — committing and pushing..."
          git -C "$NIXOS_CONFIG_PATH" add flake.lock
          git -C "$NIXOS_CONFIG_PATH" commit -m \
            "flake: auto-update nixpkgs ($(date +%Y-%m-%d))" 2>&1 | tee -a "$LOG_FILE"
          git -C "$NIXOS_CONFIG_PATH" push 2>&1 | tee -a "$LOG_FILE" || \
            log "WARN: push failed — other hosts won't get the nixpkgs update until manually pushed"
        else
          log "flake.lock unchanged — nixpkgs was already at latest"
        fi
      fi

      # ── Non-primary: record the rev we just built ─────────────────────
      # Use || true so a write failure (e.g. wrong user, unexpected permission)
      # never turns a successful rebuild into a reported failure.
      if [[ "$IS_PRIMARY" != "true" && -n "$REMOTE_REV" ]]; then
        if echo "$REMOTE_REV" > "$REV_FILE" 2>/dev/null; then
          log "Recorded rev ''${REMOTE_REV:0:8} to $REV_FILE"
        else
          log "WARN: could not write rev to $REV_FILE — next run will re-check"
        fi
      fi

      # ── Record timestamp ───────────────────────────────────────────────
      date +%s > "$TIMESTAMP_FILE" 2>/dev/null || \
        log "WARN: could not write timestamp to $TIMESTAMP_FILE"
      log "Update completed successfully"

      # ── Post-rebuild cleanup ───────────────────────────────────────────
      log "Cleaning up old generations (keep 30 days)..."
      sudo ${pkgs.nix}/bin/nix-collect-garbage --delete-older-than 30d >> "$LOG_FILE" 2>&1 || true

      log "Pruning old snapshots..."
      sudo ${pkgs.snapper}/bin/snapper -c root cleanup timeline >> "$LOG_FILE" 2>&1 || true
      sudo ${pkgs.snapper}/bin/snapper -c home cleanup timeline >> "$LOG_FILE" 2>&1 || true

      log "Checking for firmware updates..."
      # Full store paths: the sudo rules below match exact paths, and plain
      # names resolve to /run/current-system/sw/bin, so they'd prompt and fail.
      # refresh exits 2 when metadata is already current (fwupd-refresh.timer),
      # which isn't a reason to skip the update.
      sudo ${pkgs.fwupd}/bin/fwupdmgr refresh >> "$LOG_FILE" 2>&1 || true
      sudo ${pkgs.fwupd}/bin/fwupdmgr update -y --no-reboot-check >> "$LOG_FILE" 2>&1 || \
        log "No firmware updates available or update skipped"

      # ── Reboot notification ────────────────────────────────────────────
      if reboot_required; then
        log "Kernel update detected — reboot required"
        curl -s --max-time 10 \
          -H "Title: Reboot Required — $HOSTNAME" \
          -H "Priority: high" \
          -H "Tags: warning,arrows_counterclockwise" \
          -d "Kernel updated. Reboot when convenient. $(date '+%H:%M')" \
          "http://media-server:2586/nixos-updates" 2>/dev/null || true
        notify-send \
          --app-name "NixOS Update" \
          --icon "system-reboot" \
          --urgency critical \
          --expire-time 0 \
          "Reboot Required" \
          "A kernel update was applied. Please reboot when convenient." 2>/dev/null || true
      fi

      log "Done."
    '')
  ];

  # =========================================================================
  # Login-time update — user timer + service (non-primary graphical hosts)
  #
  # The timer fires 40 min after the graphical session starts, giving the
  # user time to run nru themselves. The service then:
  #   ExecCondition  nixos-auto-update --check; no GitHub change = skipped
  #                  quietly (a skip is not a failure, no notification)
  #   ExecStartPre   optional "update in 5 min" toast, then a 5-min wait
  #   ExecStart      the update itself
  # nru reads the service's SubState (condition / start-pre / start) to
  # cancel it before the rebuild starts, or follow its log once it has.
  # Not wanted on the primary host: it updates only on demand.
  # =========================================================================
  systemd.user.timers.nixos-auto-update = {
    description = "NixOS update check 40 min after login";
    wantedBy    = lib.optionals (cfg.enable && !cfg.isPrimary) [ "graphical-session.target" ];
    # Stop with the session, so the next login re-arms the 40 min.
    partOf      = [ "graphical-session.target" ];
    # OnActiveSec counts from when the timer starts (the login), unlike
    # OnStartupSec, which counts from the user manager's start and can
    # already be in the past after an earlier SSH login.
    timerConfig.OnActiveSec = "40min";
  };

  systemd.user.services.nixos-auto-update = {
    description = "NixOS automatic update check";
    after    = [ "graphical-session.target" ];
    serviceConfig = {
      Type          = "oneshot";
      # ExecCondition is not looked up in PATH: use the profile path.
      ExecCondition = "/run/current-system/sw/bin/nixos-auto-update --check";
      ExecStartPre  = "${pkgs.writeShellScript "nixos-auto-update-warn" ''
        # nru stops the service during this wait: exit 0 so the unit ends
        # "inactive", not "failed". `& wait` lets the trap run at once.
        trap 'exit 0' TERM
        ${lib.optionalString cfg.notifyBeforeUpdate ''
          ${pkgs.libnotify}/bin/notify-send --app-name "NixOS Update" \
            --icon system-software-update \
            "System update in 5 min" "Run nru now to do it yourself." || true
        ''}
        ${pkgs.coreutils}/bin/sleep 300 &
        wait
      ''}";
      ExecStart    = "${pkgs.bash}/bin/bash -c 'nixos-auto-update; OUTCOME=$?; if [ $OUTCOME -eq 0 ]; then sudo systemctl start notify-vault@success.service; elif [ $OUTCOME -eq 1 ]; then sudo systemctl start notify-vault@failure.service; fi'";
      Restart      = "no";
      TimeoutStartSec = "1h";
      Environment  = [ "PATH=/run/wrappers/bin:/run/current-system/sw/bin" ];
    };
    unitConfig = {
      ConditionPathExists = "!/run/user/%U/nixos-update-done";
    };
  };

  # =========================================================================
  # Mark update as done for this session — prevents re-running on relogin
  # =========================================================================
  systemd.user.services.nixos-auto-update-done = {
    description = "Mark NixOS update as done for this session";
    after       = [ "nixos-auto-update.service" ];
    wantedBy    = [ "nixos-auto-update.service" ];
    serviceConfig = {
      Type      = "oneshot";
      ExecStart = "${pkgs.coreutils}/bin/touch /run/user/%U/nixos-update-done";
    };
  };

  # =========================================================================
  # Sudo rules — NOPASSWD for update commands
  #
  # nixos-rebuild and nix-collect-garbage need root. All three family users
  # get these rules so auto-update works regardless of who is logged in.
  # =========================================================================
  security.sudo.extraRules = [
    {
      users    = [ "linuxury" "babylinux" "alex" ];
      commands = [
        { command = "${pkgs.nixos-rebuild}/bin/nixos-rebuild";       options = [ "NOPASSWD" ]; }
        { command = "${pkgs.nix}/bin/nix-collect-garbage";           options = [ "NOPASSWD" ]; }
        { command = "${pkgs.nix}/bin/nix";                           options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/nixos-rebuild";      options = [ "NOPASSWD" ]; }
        { command = "${pkgs.fwupd}/bin/fwupdmgr";                   options = [ "NOPASSWD" ]; }
        { command = "${pkgs.snapper}/bin/snapper";                   options = [ "NOPASSWD" ]; }
        { command = "${pkgs.systemd}/bin/systemd-inhibit";           options = [ "NOPASSWD" ]; }
        { command = "${pkgs.systemd}/bin/reboot";                    options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/reboot";             options = [ "NOPASSWD" ]; }
        { command = "${pkgs.systemd}/bin/systemctl start notify-vault@success.service"; options = [ "NOPASSWD" ]; }
        { command = "${pkgs.systemd}/bin/systemctl start notify-vault@failure.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl start notify-vault@success.service"; options = [ "NOPASSWD" ]; }
        { command = "/run/current-system/sw/bin/systemctl start notify-vault@failure.service"; options = [ "NOPASSWD" ]; }
      ];
    }
  ];

  # =========================================================================
  # Log rotation
  # =========================================================================
  services.logrotate.settings.nixos-auto-update = {
    files     = "/var/log/nixos-auto-update.log";
    frequency = "monthly";
    rotate    = 3;
    compress  = true;
    missingok = true;
    notifempty = true;
    # Recreate the log after rotating: the update script runs as primaryUser
    # and can't create files in /var/log, and its log() fails under set -e.
    create    = "0640 ${cfg.primaryUser} users";
  };

  }; # end config
}
