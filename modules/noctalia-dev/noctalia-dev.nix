# ===========================================================================
# modules/noctalia-dev/noctalia-dev.nix — the full noctalia-dev package
#
# noctalia.dev's projects, all from nixpkgs (cached binaries, no local
# compile): Noctalia shell, Umbriel compositor, Noctalia greeter, Luciole
# file manager.
#
#   noctalia-dev.enable = true;   turns on all four parts
#
# Each part is its own module with its own switch, so a host can also use
# one alone (import only that file and set its switch):
#   noctalia-dev.shell.enable     shells/noctalia/shell-noctalia.nix
#   noctalia-dev.umbriel.enable   compositors/umbriel/umbriel.nix
#   noctalia-dev.greeter.enable   greeters/greeter-noctalia.nix
#   noctalia-dev.luciole.enable   system/graphical/luciole.nix
# The group sets them with mkDefault, so one part can be switched off with
# e.g. noctalia-dev.luciole.enable = false;
# ===========================================================================

{ config, lib, ... }:

{
  imports = [
    ../shells/noctalia/shell-noctalia.nix
    ../compositors/umbriel/umbriel.nix
    ../greeters/greeter-noctalia.nix
    ../system/graphical/luciole.nix
  ];

  options.noctalia-dev.enable = lib.mkEnableOption "the full noctalia-dev package (shell, Umbriel, greeter, Luciole)";

  config = lib.mkIf config.noctalia-dev.enable {
    noctalia-dev = {
      shell.enable   = lib.mkDefault true;
      umbriel.enable = lib.mkDefault true;
      greeter.enable = lib.mkDefault true;
      luciole.enable = lib.mkDefault true;
    };
  };
}
