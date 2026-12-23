{
  inputs,
  lib,
  pkgs,
  util,
  ...
}:
{
  profile.core.enabled = true;

  unit = {
    zellij.enabled = lib.mkDefault true;
    alacritty.enabled = lib.mkDefault true;
    ghostty.enabled = lib.mkDefault true;
    zed.enabled = lib.mkDefault true;
    forgejo-cli.enabled = lib.mkDefault true;
    agent.enabled = lib.mkDefault true;
    claude-code.enabled = lib.mkDefault true;
    ccusage.enabled = lib.mkDefault true;
    codex.enabled = lib.mkDefault true;
    opencode.enabled = lib.mkDefault true;
    oh-my-pi.enabled = lib.mkDefault true;
    rtk.enabled = lib.mkDefault true;
    copilot-cli.enabled = lib.mkDefault true;
    agent-skills.enabled = lib.mkDefault true;
    clashx-meta.enabled = lib.mkDefault true;
    syncthing.enabled = lib.mkDefault true;
    headscale.enabled = lib.mkDefault true;
    rbw.enabled = lib.mkDefault true;
    typst.enabled = lib.mkDefault true;
    gpg-agent.enabled = lib.mkDefault true;
    kubespy.enabled = lib.mkDefault true;
  };

  home.file."hushlogin" = {
    target = ".hushlogin";
    text = "";
  };

  home.packages = with pkgs; [
    (util.age-plugin-yubikey pkgs)
    inputs.tamesu.packages.${pkgs.stdenv.hostPlatform.system}.tamesu
    antigravity-cli
    colima
    bitwarden-cli
    nmap
    devbox
    nixfmt
    lean4
    bacon
    nixfmt-tree
    uv
    unrar
    devenv
    cargo-feature
    discord
    nix-search-cli
    arp-scan
    deploy-rs
    libiconv
    cargo-release
    tokei
    dua
    websocat
    jq
    jless
    rclone
    nil
    gcc
    pkg-config
  ];
}
