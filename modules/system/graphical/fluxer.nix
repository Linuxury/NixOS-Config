# ===========================================================================
# modules/system/graphical/fluxer.nix — Fluxer chat client
#
# Installs Fluxer, a self-hostable chat and community app (voice, video,
# servers), from nixpkgs. Turn it on per host by importing this file in
# hosts/<name>/<name>.nix; remove the import to turn it off.
#
#   pkgs.fluxer-bin  the stable channel, updated with the flake inputs.
# ===========================================================================
{ pkgs, ... }:
{
  environment.systemPackages = [ pkgs.fluxer-bin ];
}
