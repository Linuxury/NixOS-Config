{ appimageTools, fetchurl, lib }:
# Nowted notes app. Upstream ships only AppImage/deb/rpm; the release URL is
# public and versioned, so bump with scripts/nowted-bump (reads nowted.com/changelog).
let
  pname = "nowted";
  version = "0.2.7";
  src = fetchurl {
    url = "https://updates.nowted.com/releases/${version}/Nowted_${version}_amd64.AppImage";
    hash = "sha256-74r+QGLXqsvyaJm/1hXOlV8yFpKLyi3kToWEtIERF5c=";
  };
  # The bundled libwayland-client is older than the host Mesa expects: WebKit
  # then fails with "Could not create default EGL display" and the window
  # stays blank. Drop it so the FHS env's copy is used.
  contents = appimageTools.extract {
    inherit pname version src;
    postExtract = "rm -f $out/usr/lib/libwayland-client.so.0";
  };
in
appimageTools.wrapAppImage {
  inherit pname version;
  src = contents;

  # The bundled .desktop already has Exec=nowted and Icon=nowted.
  extraInstallCommands = ''
    install -Dm444 ${contents}/Nowted.desktop $out/share/applications/nowted.desktop
    cp -r ${contents}/usr/share/icons $out/share/icons
  '';

  meta = {
    description = "Private, offline notes app";
    homepage = "https://nowted.com";
    platforms = [ "x86_64-linux" ];
    mainProgram = "nowted";
  };
}
