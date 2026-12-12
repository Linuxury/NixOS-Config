# ===========================================================================
# modules/development/editors/vscode/vscode.nix — VS Code (Microsoft build)
#
# Package + settings. Extensions stay mutable (installed from the app / Noctalia
# writes its theme into ~/.vscode/extensions). The Claude Code and Markdown
# auto-preview extensions are installed for any user who lacks them.
#
# Settings: same base as VSCodium (dotfiles/vscodium/settings.json) with the
# flow-icons license key from agenix injected, written as a real file so
# VS Code can modify it at runtime.
#
# Also sets VISUAL="code --wait" for every user on the host (EDITOR=hx comes
# from core.nix). --wait keeps the calling tool waiting until the tab closes.
#
# Enable per host by importing this module (installs for the host, settings for
# every Home Manager user on it); remove the import to turn it off.
# ===========================================================================
{ pkgs, lib, config, inputs, ... }:

let
  colorTheme = config.vscode.colorTheme;
in
{
  # Per-host theme override, e.g. in ThinkPad.nix: vscode.colorTheme = "Dark Modern";
  # null keeps the base file's theme (NoctaliaTheme, for Noctalia hosts).
  options.vscode.colorTheme = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "workbench.colorTheme for this host; null = the dotfiles base value.";
  };

  config.environment.systemPackages = [ pkgs.vscode ];

  config.environment.variables.VISUAL = "code --wait";

  # sharedModules: applies to every HM user on the host (linuxury, babylinux,
  # alex). lib here is Home Manager's (it carries lib.hm.dag).
  config.home-manager.sharedModules = [ ({ lib, ... }: {
    # Activation (after writeBoundary): replace a symlink at the target with a
    # real file, then merge the base settings with flow-icons.licenseKey (read
    # from /run/agenix/flow-icons-license when readable) into
    # ~/.config/Code/User/settings.json. Base = the live ~/dotfiles clone when
    # present (linuxury), else the pinned dotfiles flake input.
    home.activation.vscodeSettings =
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        _base="$HOME/dotfiles/vscodium/settings.json"
        [ -f "$_base" ] || _base="${inputs.dotfiles}/vscodium/settings.json"
        _target="$HOME/.config/Code/User/settings.json"
        _license="/run/agenix/flow-icons-license"

        [ -L "$_target" ] && rm "$_target"
        mkdir -p "$(dirname "$_target")"

        ${pkgs.python3}/bin/python3 -c "
  import json, os
  with open('$_base') as f:
      s = json.load(f)
  if os.access('$_license', os.R_OK):
      with open('$_license') as f:
          s['flow-icons.licenseKey'] = f.read().strip()
  ${lib.optionalString (colorTheme != null) "s['workbench.colorTheme'] = '${colorTheme}'"}
  with open('$_target', 'w') as f:
      json.dump(s, f, indent=2)
      f.write('\n')
  "
      '';

    # Best effort: offline (or at early boot) it warns and the next switch
    # retries. Updates are left to VS Code.
    home.activation.vscodeExtensions =
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        for _ext in anthropic.claude-code knworks.auto-markdown-preview-lock; do
          if ! ls -d "$HOME/.vscode/extensions/$_ext"-* >/dev/null 2>&1; then
            ${pkgs.coreutils}/bin/timeout 120 ${pkgs.vscode}/bin/code \
              --install-extension "$_ext" \
              || echo "vscode: WARNING, $_ext not installed" >&2
          fi
        done
      '';
  }) ];
}
