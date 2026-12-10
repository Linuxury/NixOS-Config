# ===========================================================================
# modules/system/graphical/mailcraft.nix — MailCraft mail/calendar client
#
# Installs MailCraft, a mail and calendar client that supports Microsoft
# accounts, and makes it the default mail, calendar and contacts handler. Turn
# it on by importing this file from a host; remove the import to turn it off.
#
# The package is built in pkgs/mailcraft from the upstream release tarball.
# Its version and hash live in mailcraft.json and are bumped by
# scripts/mailcraft-bump (run from nru).
#
# The accent follows the wallpaper: Noctalia (shell-noctalia.nix) and matugen
# (wallpaper-slideshow.nix) add a template that calls mailcraft-accent when
# this file is imported. The control port it uses is agents-only, so a program
# holding the key still can't send or delete mail without an on-screen yes.
#
#   nixpkgs.overlays             adds pkgs.mailcraft and pkgs.mailcraft-accent;
#                                kept in this file so only hosts that import it
#                                build them
#   environment.sessionVariables turns on MailCraft's local control port
#   environment.systemPackages   puts mailcraft on PATH with its .desktop entry
#   home-manager.sharedModules   MIME defaults, so they exist only on hosts
#                                that install the package
# ===========================================================================

{ pkgs, ... }:

{
  nixpkgs.overlays = [
    (final: prev: {
      mailcraft = prev.callPackage ../../../pkgs/mailcraft/package.nix {};
      mailcraft-accent = prev.writers.writePython3Bin "mailcraft-accent"
        { flakeIgnore = [ "E501" ]; } (builtins.readFile ./mailcraft-accent.py);
    })
  ];

  environment.systemPackages = [ pkgs.mailcraft pkgs.mailcraft-accent ];

  environment.sessionVariables = {
    MAILCRAFT_CONTROL_PORT        = "7991";
    MAILCRAFT_CONTROL_AGENTS_ONLY = "1";
  };

  home-manager.sharedModules = [{
    xdg.mimeApps.defaultApplications =
      let app = "io.github.billsecond.mailcraft.desktop";
      in {
        "x-scheme-handler/mailto" = app;  # mailto: links
        "message/rfc822"          = app;  # .eml files
        "application/mbox"        = app;  # .mbox archives
        "text/calendar"           = app;  # .ics files
        "text/vcard"              = app;  # .vcf contact cards
      };
  }];
}
