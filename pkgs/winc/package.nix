{ appimageTools, fetchurl }:
# Winc code editor. Upstream ships only AppImage/deb/rpm; bump version + hash
# from https://winc.si/releases/SHA256SUMS.
let
  pname = "winc";
  version = "0.3.601";
  src = fetchurl {
    url = "https://winc.si/releases/Winc-${version}-linux-x64.AppImage";
    hash = "sha256-hJTBQgGfAkq3OkqkYCHp2MG5sPwMATDyoe6+mQy7L0o=";
  };
  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;

  # The bundled .desktop already has Exec=winc and Icon=winc.
  extraInstallCommands = ''
    install -Dm444 ${contents}/winc.desktop $out/share/applications/winc.desktop
    cp -r ${contents}/usr/share/icons $out/share/icons
  '';

  meta = {
    description = "Lightweight desktop code editor";
    homepage = "https://winc.si";
    platforms = [ "x86_64-linux" ];
    mainProgram = "winc";
  };
}
