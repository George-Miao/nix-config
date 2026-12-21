{ lib, pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) system isDarwin;
  version = "1.0.1";
  build = "20261220-234644-5803524";
  # SHA-256 values from the release's tern-build-manifest.txt.
  hashes = {
    x86_64-linux = "a9f4557a71b31d804125197492a7bf7c884b9b7b59ec417e95fae371815fdb71";
    aarch64-linux = "65a860b824bb02278528987952500bbce7a1e9ede0b2391d117f3affbe7ef4f6";
    aarch64-darwin = "ce92d920a8ad2b68d91c1faa231eeb805fcf8d3c50da1dfa2988269df9cca463";
  };
  arch = if pkgs.stdenv.hostPlatform.isAarch64 then "arm64" else "x86_64";
  archive = if isDarwin then "macos-${arch}.zip" else "linux-${arch}.tar.gz";
  tern = pkgs.stdenvNoCC.mkDerivation {
    pname = "tern-terminal";
    inherit version;
    src = pkgs.fetchurl {
      url = "https://build.stencil.so/d/tern/${build}/Tern-${version}-${archive}";
      sha256 = hashes.${system};
    };
    sourceRoot = ".";
    dontStrip = true;
    nativeBuildInputs =
      if isDarwin then
        [ pkgs.unzip ]
      else
        [
          pkgs.autoPatchelfHook
          pkgs.copyDesktopItems
        ];
    buildInputs = lib.optional (!isDarwin) pkgs.stdenv.cc.cc.lib;
    # These libraries are opened at runtime rather than linked by the binary.
    runtimeDependencies = lib.optionals (!isDarwin) (
      with pkgs;
      [
        wayland
        libxkbcommon
        libxcb
        vulkan-loader
        libglvnd
        pipewire
        libpulseaudio
        pam
        webkitgtk_4_1
      ]
    );
    desktopItems = lib.optional (!isDarwin) (
      pkgs.makeDesktopItem {
        name = "so.stencil.tern";
        desktopName = "Tern";
        exec = "tern";
        icon = "utilities-terminal";
        categories = [
          "System"
          "TerminalEmulator"
        ];
      }
    );
    installPhase =
      if isDarwin then
        ''
          mkdir -p "$out/Applications" "$out/bin"
          mv Tern.app "$out/Applications/"
          ln -s "$out/Applications/Tern.app/Contents/MacOS/tern" "$out/bin/tern"
        ''
      else
        ''
          runHook preInstall
          install -Dm755 tern/tern "$out/bin/tern"
          install -Dm644 -t "$out/share/doc/tern" tern/LICENSE tern/THIRD-PARTY-NOTICES.txt
          runHook postInstall
        '';
    meta = {
      description = "Stencil terminal and development workspace";
      homepage = "https://github.com/stencil-hq/tern";
      license = lib.licenses.mit;
      platforms = builtins.attrNames hashes;
      mainProgram = "tern";
    };
  };
in
{
  home.packages = lib.optional (hashes ? ${system}) tern;
}
