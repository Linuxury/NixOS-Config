# ===========================================================================
# modules/system/graphical/app-winc.nix — Winc code editor
#
# Not in nixpkgs; pkgs/winc/package.nix wraps upstream's AppImage. Turn it
# on by importing this file from a host; remove the import to turn it off.
# ===========================================================================

{ pkgs, ... }:

{
  nixpkgs.overlays = [
    (final: prev: {
      winc = prev.callPackage ../../../pkgs/winc/package.nix { };
    })
  ];

  environment.systemPackages = [ pkgs.winc ];
}
