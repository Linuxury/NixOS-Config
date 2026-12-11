# ===========================================================================
# modules/system/graphical/luciole.nix — Luciole file manager
#
# noctalia-dev's native Wayland file manager (sibling of Noctalia/Umbriel),
# from nixpkgs. Installs the app system-wide only; it does NOT take over
# folders or Open/Save dialogs. To make it the picker, add its package to
# xdg.portal.extraPortals and set the host's
# xdg.portal.config.<session>."org.freedesktop.impl.portal.FileChooser"
# to [ "luciole" ].
#
# Trash and smb:// / sftp:// need GVfs, which graphical.nix already enables.
# Config: ~/.config/luciole/config.toml (live-reloaded).
#
# Turned on by noctalia-dev.luciole.enable, or by noctalia-dev.enable
# (modules/noctalia-dev) together with the other Noctalia parts.
# ===========================================================================

{ config, lib, pkgs, ... }:

{
  options.noctalia-dev.luciole.enable = lib.mkEnableOption "the Luciole file manager";

  config = lib.mkIf config.noctalia-dev.luciole.enable {
    environment.systemPackages = [ pkgs.luciole ];
  };
}
