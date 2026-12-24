{ lib, pkgs, ... }:
{
  unit = {
    chromium.enabled = lib.mkDefault true;
    bambu-studio.enabled = lib.mkDefault true;
    jlcone.enabled = lib.mkDefault true;
    mailspring.enabled = lib.mkDefault true;
    kooha.enabled = lib.mkDefault true;
    rapidraw.enabled = lib.mkDefault true;
    spotifast.enabled = lib.mkDefault true;
    tern.enabled = lib.mkDefault true;
    zen-browser.enabled = lib.mkDefault true;
    fcitx5.enabled = lib.mkDefault true;
    gtk.enabled = lib.mkDefault true;
  };

  home.packages = with pkgs; [
    slack
    foliate
    openwebstart
    postman
    mpv
    qbittorrent
    teamspeak3
    kicad
    horizon-eda
    appimage-run
    wechat-uos
    yubioath-flutter
    zotero
    libreoffice
    telegram-desktop
    firefox
    pavucontrol
    darktable
  ];
}
