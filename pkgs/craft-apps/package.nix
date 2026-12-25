{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  alsa-lib,
  dbus,
  libGL,
  libx11,
  libxcursor,
  libxi,
  libxrandr,
  libxkbcommon,
  vulkan-loader,
  wayland,
  wrapGAppsHook3,
  gtk3,
  webkitgtk_4_1,
  libsoup_3,
}:
# storytold Craft apps (https://getartcraft.com/apps) — prebuilt Linux release tarballs.
#
# Returns an attrset of derivations (pkgs.craft-apps.photocraft, …).
# Each tarball is a plain FHS tree (bin/, share/{applications,icons,mime,metainfo}),
# so copying it to $out gives the menu entry, icons and file associations.
#
# nru bumps these on Ryzen5900x (_nru_update_craft_apps in the ZSH repo).
# Manual bump: edit version + hash below. Hashes come from upstream's SHA256SUMS.txt:
#   curl -sL https://github.com/storytold/<app>/releases/download/v<ver>/SHA256SUMS.txt \
#     | grep linux-x86_64.tar.gz   # then: nix hash convert --hash-algo sha256 --to sri <hex>
#
# Drop an app from here once it lands in nixpkgs.
let
  apps = {
    photocraft  = { version = "0.24.6"; hash = "sha256-tP4llN8UgaPCQ0js+qsmEehZT3Vzc7cJdfWAJjWieFk="; description = "Image editor"; };
    pdfcraft    = { version = "0.23.2"; hash = "sha256-gihdRb2cpFCsRTEyjUW7JfGmBjzpqO8+gMp2V46khX4="; description = "PDF workbench"; };
    lightcraft  = { version = "0.24.0"; hash = "sha256-01AVS4DZ8osD8/ffPT0lLEJaWTQAX87iOu1tFglzn4c="; description = "Photo library and raw developer"; };
    vectorcraft = { version = "0.27.0"; hash = "sha256-HRvqo2+3AcUDorSXO9nZpALzVXeba2iON1WoSDouGPc="; description = "Vector illustration"; };
    filmcraft   = { version = "0.21.1"; hash = "sha256-iZ6ILgsJ7Lt/OQOzurxh53T7nFFwdOPwxHr7G5G5oXI="; description = "Video editor"; };
    effectcraft = { version = "0.27.0"; hash = "sha256-3JN0pwzBUaSgDO6i2/oOkBgcb6iddNERiQeUpiwMsoU="; description = "Motion graphics and VFX"; };
    designcraft = { version = "0.23.0"; hash = "sha256-Vx+6rEd8q6+PTWWpoD4A0U/TVdusy9VBB8nFbe1PXBQ="; description = "Page layout and publishing"; };
    wordcraft   = { version = "0.22.0"; hash = "sha256-ROYZwQk5rzjclLEKUJLz1CeJmx2vrWEZpbgq6oANYpM="; description = "Word processor"; };
    gridcraft   = { version = "0.20.0"; hash = "sha256-yZC7gRaNUDgqxRlLCcuT20zTeiHM1RfBkPVVf1cjMWU="; description = "Spreadsheet"; };
    deckcraft   = { version = "0.21.0"; hash = "sha256-3Ihtn65ghZZ7FyLIOygBo7xr0WIs2Dqo4/SF9Ix44m4="; description = "Presentations"; };
    soundcraft  = { version = "0.21.0"; hash = "sha256-hlwAQwX4cE/FVouUoo229s5cKAmgo840oC9iwH/az5g="; description = "Digital audio workstation"; };
    cadcraft    = { version = "0.22.1"; hash = "sha256-WRofgEHDFCyr0lhJ4ncYI7qUkLb2pIWxjrhZXlw2zSs="; description = "CAD and drafting"; };
    figcraft    = { version = "0.21.0"; hash = "sha256-ie/h7jz90duZr+MZQoBFBBUJod7B5krdzdPgZmLlZ7c="; description = "Interface design and prototyping"; };
    fontcraft   = { version = "0.2.0"; hash = "sha256-ggyQK5hxRSsb4XpqBtHi01g6kuj3O9SXaDzTe8fKwvQ="; description = "Font manager"; };
    stencilcraft = { version = "0.1.1"; hash = "sha256-SqmU+Ndn8mIbUANdEo+tnUJLAJRbFZHiEyE2RB1gTTY="; libs = [ dbus ]; description = "Cutting prep tool (early development)"; };
    texturecraft = { version = "0.7.4"; hash = "sha256-enx7/bWs1DK/mO+AWblYcA5apfpoYKImrCkCEn9GwzI="; description = "Procedural texture designer"; };
    materialcraft = { version = "0.5.0"; hash = "sha256-96Ptx0n7ZQ4FBNclYBnZ9U+59ia0IPKclLj4Il/wPzk="; description = "Material and shader authoring"; };
    anicraft    = { version = "0.4.0"; hash = "sha256-7g3ljfSsgYi8PE25w7ZSCe7XH5E7DgRIbNLNxwhiWGU="; description = "2D vector animation studio"; };
    # Tags are artcraft-v<ver> (the repo also carries artcraft-windows-v* tags).
    artcraft    = { version = "0.41.1"; hash = "sha256-FJ+XSOozVTF3wCHhreR6GV+tJbiBEp1BeP5b2SKpTrQ="; tagPrefix = "artcraft-"; tauri = true; description = "AI art and film studio"; };
    craft-anything = { version = "0.7.0"; hash = "sha256-hB6ZZxZt+DQT8DZCw2dxb9Pw8BddWz3IYX1eeVArnfU="; description = "AI clean-room app re-creator (early alpha)"; };
  };

  mk = pname: app: stdenv.mkDerivation {
    inherit pname;
    inherit (app) version;

    src = fetchurl {
      url = "https://github.com/storytold/${pname}/releases/download/${app.tagPrefix or ""}v${app.version}/${pname}-${app.version}-linux-x86_64.tar.gz";
      inherit (app) hash;
    };

    # tauri = GTK3/WebKitGTK webview app (ArtCraft): needs those libs linked, and
    # wrapGAppsHook3 for GSettings schemas + GIO modules (file chooser, TLS).
    nativeBuildInputs = [ autoPatchelfHook ] ++ lib.optional (app.tauri or false) wrapGAppsHook3;
    buildInputs = [ stdenv.cc.cc.lib alsa-lib ]
      ++ lib.optionals (app.tauri or false) [ gtk3 webkitgtk_4_1 libsoup_3 dbus ]
      ++ app.libs or [ ];   # libraries only this app links directly

    # dlopen'd at runtime, invisible to autoPatchelf's link scan. X11 libs: DesignCraft
    # forces winit's X11 backend (file drag-and-drop), so it runs under XWayland.
    # dbus.lib (the library lives in the `lib` output, not `out`): rfd dlopens
    # libdbus-1.so for the xdg file-chooser portal; without it
    # "Open" silently does nothing (falls back to zenity, which isn't installed).
    runtimeDependencies = [ libGL libxkbcommon vulkan-loader wayland libx11 libxcursor libxi libxrandr dbus.lib ];

    installPhase = ''
      runHook preInstall
      cp -r . "$out"
      runHook postInstall
    '';

    # Nothing is compiled here — untar a prebuilt tree, then autoPatchelf it.
    # Without this, a remote builder gets picked and the transfer dwarfs the
    # work: ~60-106 MB tarball up, ~127-195 MB output back, per app — minutes
    # instead of seconds on a wifi host.
    preferLocalBuild = true;

    meta = {
      description = "${app.description} (storytold Craft app)";
      homepage = "https://github.com/storytold/${pname}";
      license = lib.licenses.asl20;
      platforms = [ "x86_64-linux" ];
      mainProgram = pname;
    };
  };
in
lib.mapAttrs mk apps
