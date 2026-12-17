{ ... }:
{
  services.gnome = {
    gnome-keyring.enable = true;
    gcr-ssh-agent.enable = false;
  };
  programs.seahorse.enable = true;
}
