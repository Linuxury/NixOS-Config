# ===========================================================================
# modules/development/ai-tools/claude.nix — Claude Code + AI Skills
#
# Installs the claude-code CLI and wires the full AI skill environment for
# every HM user on this host via sharedModules — no per-host or per-user
# additions needed. Import this module once, all users get everything;
# remove the import to turn it off.
#
#   ~/.agents/skills      — agent harness skill library: one folder per skill,
#                           built below from the flake inputs upstream-skills
#                           and impeccable, plus pony-trail from pkgs.ponytrail.
#                           Pinned in flake.lock and read-only; the pins move
#                           with nru. To add a skill set: add a flake input
#                           (flake = false) and one link line inside agentsSkillsDir
#                           (let block).
#
#   ~/.agents/skills-catalog.md — the upstream catalog: a searchable index of
#                           every skill, so Claude can find the ones it does
#                           not load up front.
#
#   ~/.claude, ~/.claude.json, ~/AGENTS.md, ~/CLAUDE.md
#                           links into the synced ~/.agents, for the users in
#                           agentsUsers. A real ~/.claude is moved to
#                           ~/.local/state/claude-backup/ and copied across.
#
#   ~/.claude/skills/     — Claude Code skill pony-trail, installed via
#                           activation (a home.file link would conflict where
#                           ~/.claude is itself a symlink).
#
#   ~/.claude/settings.json — the plugins and marketplaces in claudePlugins
#                           (let block) are merged in via activation, so all
#                           users have them without wiping their existing settings.
#                           Where ~/.agents/Claude/hooks/session-start.sh exists,
#                           hooks.SessionStart is set to its 12 entries too, and
#                           where the token-saving-mods pack exists, the mods in
#                           tokenSavingMods are enabled. The git rules in
#                           gitRules go to the same users as the hooks.
#
#   ~/.local/share/claude-marketplaces/ — fixed-path links to the marketplaces
#                           that come from flake inputs.
#
# The VSCodium extension setting claudeCode.claudeProcessWrapper (written by
# editors/vscodium/vscodium-hm.nix) points at the bash wrapper so the extension
# uses the same Nix-installed binary.
#
# Requires: modules/development/ai-tools/ai-tools.nix (nix-ld)
# ===========================================================================

{ pkgs, lib, inputs, ... }:

let
  # One folder per skill, as ~/.agents/skills expects. Later links win on a
  # name clash.
  agentsSkillsDir = pkgs.runCommand "agent-skills" { } ''
    mkdir -p $out
    link() { ln -sfn "$1" "$out/$(basename "$1")"; }
    for d in ${inputs.upstream-skills}/skills/*/; do
      d="''${d%/}"; n=$(basename "$d")
      case $n in *superpowers*) continue ;; esac  # excluded on purpose
      if [[ $n =~ ^[a-z0-9-]+$ ]] || [ ! -f "$d/SKILL.md" ]; then link "$d"; continue; fi
      # Zed only loads names of lowercase letters, digits and hyphens: copy and rename.
      m=$(printf %s "$n" | tr 'A-Z_' 'a-z-')
      mkdir "$out/$m"; cp -r --no-preserve=mode "$d"/. "$out/$m"/
      sed -i "s/^name:.*/name: $m/" "$out/$m/SKILL.md"
    done
    link ${inputs.impeccable}/.agents/skills/impeccable
    link ${pkgs.ponytrail}/share/ponytrail/skills/pony-trail
  '';

  # Users whose ~/.agents is synced by Syncthing.
  agentsUsers = [ "linuxury" "babylinux" ];

  # Plugins to enable for every user, and the marketplaces they come from.
  #   enabledPlugins  "<plugin>@<marketplace>" = true/false (false = known but off)
  #   marketplaces    name -> source: { source = "github"; repo = ...; } or
  #                   { source = "directory"; path = ...; }
  # The official marketplace (lua-lsp, typescript-lsp) is built in.
  # Directory paths go through marketplaceDir, never straight to the store:
  # settings.json is synced between hosts, and store paths differ per host.
  marketplaceDir = ".local/share/claude-marketplaces";
  claudePlugins = home: {
    enabledPlugins = {
      "ponytail@ponytail" = true;
      "ribbon@robonuggets" = false;
      "savvy-progress@claude-kit" = true;
      "cache-tax@claude-code-mods" = true;
      "blast-radius@claude-code-playground-mods" = true;
      "replay-theater@claude-code-playground-mods" = false;
      "lua-lsp@claude-plugins-official" = true;
      "typescript-lsp@claude-plugins-official" = true;
      # Essentials bundle: planning, git pushing, lint, debugging, TDD skills.
      "agentic-bundle-essentials@agentic-awesome-skills" = true;
    };
    marketplaces = {
      ponytail.source = { source = "github"; repo = "DietrichGebert/ponytail"; };
      robonuggets.source = { source = "github"; repo = "robonuggets/ribbon"; };
      claude-kit.source = { source = "github"; repo = "JohnnyVizz/claude-kit"; };
      claude-code-mods.source = { source = "github"; repo = "karanb192/claude-code-mods"; };
      # The upstream repo is itself a marketplace of skill bundles; only the
      # Essentials bundle is enabled above. Pinned through the flake input.
      agentic-awesome-skills.source = {
        source = "directory";
        path = "${home}/${marketplaceDir}/agentic-awesome-skills";
      };
      # In a subfolder of its repo, so it is a directory marketplace.
      claude-code-playground-mods.source = {
        source = "directory";
        path = "${home}/${marketplaceDir}/claude-code-playground-mods";
      };
    };
  };

  # Mods from the local token-saving-mods pack. Enabled only for users who have
  # the pack (from the synced ~/.agents).
  #   effort-optimizer  sets the effort level per prompt
  #   model-router      picks the model for each subagent
  #   handoff           offers a fresh session when a chat gets long
  tokenSavingPack = ".agents/Claude/mods/token-saving-mods";
  tokenSavingMods = home: {
    enabledPlugins = {
      "effort-optimizer@token-saving-mods" = true;
      "model-router@token-saving-mods" = true;
      "handoff@token-saving-mods" = true;
    };
    marketplaces.token-saving-mods.source = {
      source = "directory";
      path = "${home}/${tokenSavingPack}";
    };
  };

  # Git safety: ask before commit and push, block force
  # push and hard reset. Set on every switch because a
  # stale synced settings.json can drop them. deny beats ask, ask beats allow.
  gitRules = {
    ask = [
      "Bash(git commit *)"
      "Bash(git push *)"
      "Bash(git -C * commit *)"
      "Bash(git -C * push *)"
    ];
    deny = [
      "Bash(git push --force*)"
      "Bash(git push -f *)"
      "Bash(git push * --force*)"
      "Bash(git push * -f)"
      "Bash(git push * -f *)"
      "Bash(git push * +*)"
      "Bash(git -C * push *--force*)"
      "Bash(git -C * push * -f)"
      "Bash(git -C * push * -f *)"
      "Bash(git -C * push -f *)"
      "Bash(git -C * push * +*)"
      "Bash(git reset --hard*)"
      "Bash(git reset * --hard*)"
      "Bash(git -C * reset *--hard*)"
    ];
  };
in

{
  # =========================================================================
  # System packages — CLI tools available to all users
  #   claude  wrapper script around pkgs.claude-code that sets SHELL to bash
  # =========================================================================
  environment.systemPackages = [
    # Bash wrapper: claude-code uses bash-specific features that break under sh.
    (pkgs.writeShellScriptBin "claude" ''
      exec env SHELL=${pkgs.bash}/bin/bash ${pkgs.claude-code}/bin/claude "$@"
    '')
  ];

  # =========================================================================
  # No co-author or attribution lines — managed settings apply to every user
  # on the host and beat their own settings.json.
  # =========================================================================
  environment.etc."claude-code/managed-settings.json".text = builtins.toJSON {
    attribution = { commit = ""; pr = ""; };
  };

  # =========================================================================
  # Home Manager — applied to every HM user on this host
  # (home-manager.sharedModules entries are merged into each user's config)
  # =========================================================================
  home-manager.sharedModules = [
    ({ pkgs, lib, config, ... }: {

      # =====================================================================
      # ponytrail — dev tool, only for HM users (headless hosts have no HM)
      # =====================================================================
      home.packages = [ pkgs.ponytrail ];

      # =====================================================================
      # ~/.agents/skills — full agent harness skill library
      #
      # Before linking, a real (non-symlink) directory at that path is moved to
      # ~/.agents/skills.bak so Home Manager can create the managed symlink.
      # =====================================================================
      home.activation.migrateAgentsSkills =
        lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
          _target="$HOME/.agents/skills"
          if [ -d "$_target" ] && [ ! -L "$_target" ]; then
            $VERBOSE_ECHO "Migrating $_target → $_target.bak (now managed by Nix)"
            mv "$_target" "$_target.bak"
          fi
          unset _target
        '';

      home.file.".agents/skills".source = agentsSkillsDir;

      # One line per skill (name, description, category) for every skill in the
      # library. Claude only loads a few skills up front; to find any other one:
      # grep -i <keyword> ~/.agents/skills-catalog.md, then read
      # ~/.agents/skills/<name>/SKILL.md.
      home.file.".agents/skills-catalog.md".source = "${inputs.upstream-skills}/CATALOG.md";

      # =====================================================================
      # ~/.local/share/claude-marketplaces — links to the flake-input marketplaces
      # =====================================================================
      home.file."${marketplaceDir}/agentic-awesome-skills".source = inputs.upstream-skills;
      home.file."${marketplaceDir}/claude-code-playground-mods".source =
        "${inputs.claude-code-playground}/claude-code/mods";

      # =====================================================================
      # Links into ~/.agents (synced by Syncthing), for agentsUsers
      # =====================================================================
      home.file."AGENTS.md" = lib.mkIf (lib.elem config.home.username agentsUsers) {
        source = config.lib.file.mkOutOfStoreSymlink
          "${config.home.homeDirectory}/.agents/Shared/AGENTS.md";
      };
      home.file."CLAUDE.md" = lib.mkIf (lib.elem config.home.username agentsUsers) {
        source = config.lib.file.mkOutOfStoreSymlink
          "${config.home.homeDirectory}/.agents/Claude/CLAUDE.md";
      };
      home.file.".claude" = lib.mkIf (lib.elem config.home.username agentsUsers) {
        source = config.lib.file.mkOutOfStoreSymlink
          "${config.home.homeDirectory}/.agents/Claude";
      };

      # A real ~/.claude or ~/.claude.json holds a login and history: move it
      # to a backup, then copy into ~/.agents/Claude without overwriting.
      home.activation.migrateClaudeDir =
        lib.mkIf (lib.elem config.home.username agentsUsers)
          (lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
            _bak="$HOME/.local/state/claude-backup/$(date +%Y%m%d-%H%M%S)"
            mkdir -p "$HOME/.agents/Claude"
            if [ -d "$HOME/.claude" ] && [ ! -L "$HOME/.claude" ]; then
              mkdir -p -m 700 "$_bak"
              mv "$HOME/.claude" "$_bak/claude"
              cp -a --update=none "$_bak/claude/." "$HOME/.agents/Claude/"
            fi
            if [ -f "$HOME/.claude.json" ] && [ ! -L "$HOME/.claude.json" ]; then
              mkdir -p -m 700 "$_bak"
              mv "$HOME/.claude.json" "$_bak/claude.json"
              cp -a --update=none "$_bak/claude.json" "$HOME/.agents/Claude/state.json"
            fi
            unset _bak
          '');

      # Direct link: a home.file link would resolve through ~/.local/state,
      # which Claude Code's atomic writes cannot cross.
      home.activation.claudeJsonLink =
        lib.mkIf (lib.elem config.home.username agentsUsers)
          (lib.hm.dag.entryAfter [ "linkGeneration" ] ''
            ln -sfn "$HOME/.agents/Claude/state.json" "$HOME/.claude.json"
          '');

      # =====================================================================
      # ~/.claude/skills — Claude Code specific skills
      #
      # Installed via activation rather than home.file to avoid conflicts
      # where ~/.claude is a symlink (to ~/.agents/Claude/). Copied once; an
      # existing pony-trail folder is left alone.
      # =====================================================================
      home.activation.installClaudeSkills =
        lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          _base="$HOME/.claude/skills"
          mkdir -p "$_base"

          # pony-trail — bundled inside the ponytrail Nix package
          if [ ! -d "$_base/pony-trail" ]; then
            $VERBOSE_ECHO "Installing pony-trail skill"
            cp -r ${pkgs.ponytrail}/share/ponytrail/skills/pony-trail/. "$_base/pony-trail/"
          fi

          unset _base
        '';

      # =====================================================================
      # ~/.claude/settings.json — enable the plugins listed in claudePlugins
      # (let block) and register their marketplaces.
      #
      # Merges only the keys we own (enabledPlugins, extraKnownMarketplaces) into
      # an existing settings.json (created as {} when missing) so user-local
      # settings (permissions, MCP servers, theme, etc.) are preserved. Also works
      # where ~/.claude is a symlink, because the shell resolves it at write time.
      # =====================================================================
      home.activation.configureClaudeSettings =
        lib.hm.dag.entryAfter [ "installClaudeSkills" ] ''
          _cfg="$HOME/.claude/settings.json"
          if [ ! -f "$_cfg" ]; then
            printf '{}' > "$_cfg"
          fi
          _mods='{}'
          if [ -d "$HOME/${tokenSavingPack}" ]; then
            _mods=${lib.escapeShellArg (builtins.toJSON (tokenSavingMods config.home.homeDirectory))}
          fi
          _tmp=$(${lib.getExe pkgs.jq} --argjson m "$_mods" \
            --argjson c ${lib.escapeShellArg (builtins.toJSON (claudePlugins config.home.homeDirectory))} '
              .enabledPlugins = ((.enabledPlugins // {}) + $c.enabledPlugins + ($m.enabledPlugins // {}))
            | .extraKnownMarketplaces = ((.extraKnownMarketplaces // {}) + $c.marketplaces + ($m.marketplaces // {}))
            ' "$_cfg")
          # SessionStart: one hook entry per part of session-start.sh (rules,
          # state, 10 memory chunks), since a hook's output is capped at 10k
          # chars. Only for users who have the script (from the synced
          # ~/.agents); reasserted every switch in case a sync reverts it.
          # gitRules: missing rules are added, rules added by hand are kept.
          _ss="$HOME/.agents/Claude/hooks/session-start.sh"
          if [ -x "$_ss" ]; then
            _tmp=$(printf '%s' "$_tmp" | ${lib.getExe pkgs.jq} --arg s '~/.agents/Claude/hooks/session-start.sh' \
              --argjson g ${lib.escapeShellArg (builtins.toJSON gitRules)} '
                .permissions.ask = ((.permissions.ask // []) | . + ($g.ask - .))
              | .permissions.deny = ((.permissions.deny // []) | . + ($g.deny - .))
              | .hooks.SessionStart =
                [ {hooks: [{type: "command", command: "\($s) rules", statusMessage: "Loading AGENTS.md rules..."}]},
                  {hooks: [{type: "command", command: "\($s) state", statusMessage: "Loading NOW / PENDING / intake..."}]} ]
                + [range(0; 10) as $n | {hooks: [{type: "command", command: "\($s) mem \($n)"}]}]
              ')
          fi
          # Unchanged content is not rewritten, so a rebuild alone gives
          # Syncthing nothing to sync.
          if [ "$_tmp" != "$(cat "$_cfg")" ]; then
            printf '%s\n' "$_tmp" > "$_cfg"
          fi
          unset _cfg _tmp _ss _mods

          # Hide ponytail's bar above the prompt (the plugin stays active).
          if [ "$(cat "$HOME/.claude/.ponytail-band" 2>/dev/null)" != off ]; then
            printf off > "$HOME/.claude/.ponytail-band"
          fi
        '';

    })
  ];
}
