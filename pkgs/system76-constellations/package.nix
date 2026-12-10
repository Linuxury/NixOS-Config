# System76 Constellations: the COSMIC theme bundles (theme, wallpaper) that
# Pop!_OS ships and nixpkgs does not. Settings > Appearance finds them under
# share/cosmic. Wallpapers are stored in Git LFS.
{ lib, stdenvNoCC, fetchFromGitHub }:

stdenvNoCC.mkDerivation {
  pname   = "system76-constellations";
  version = "0-unstable-bc75c67";

  src = fetchFromGitHub {
    owner    = "pop-os";
    repo     = "system76-constellations";
    rev      = "bc75c67a9d322a038221db475b27042cfe0f978d";
    fetchLFS = true;
    hash     = "sha256-IBsv2RAC3Fr5yAqk/rHhbGBr5ottg5GMHWdc47mdh4Q=";
  };

  # Settings identifies themes by name. Upstream names the Red themes like the
  # Blue ones, and Underwater like COSMIC's own default, so they collide.
  postPatch = ''
    grep -rlF '"COSMIC Dark"' */underwater-dark/config \
      | xargs sed -i 's/"COSMIC Dark"/"Underwater Dark"/g'
    for mode in Dark Light; do
      grep -rlF "\"Mirror Grove $mode\"" */mirror-grove-red-''${mode,,}/config \
        | xargs sed -i "s/\"Mirror Grove $mode\"/\"Mirror Grove Red $mode\"/g"
    done
  '';

  # Wallpaper paths are relative to the repo ("data/..."), which cosmic-bg
  # cannot open. Point them at the system profile: stable across updates.
  preInstall = ''
    grep -rlF 'Path("data/' */*/config \
      | xargs sed -i 's|Path("data/|Path("/run/current-system/sw/share/|g'
  '';

  # Layout per bundle: <artist>/<slug>/{config,data,*.metainfo.xml}
  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/metainfo
    for bundle in */*/; do
      cp -r "$bundle"config/cosmic "$bundle"data/. $out/share/
      cp "$bundle"*.metainfo.xml $out/share/metainfo/
    done
    runHook postInstall
  '';

  meta = {
    description = "System76 theme bundles for COSMIC";
    homepage    = "https://github.com/pop-os/system76-constellations";
    license     = with lib.licenses; [ gpl3Plus cc-by-sa-40 ];
    platforms   = lib.platforms.linux;
  };
}
