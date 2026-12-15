{ ... }:
{
  services.fail2ban.enable = true;

  services.openssh = {
    enable = true;
    ports = [ 2222 ];
    settings = {
      PasswordAuthentication = false;
      UsePAM = true;
      KbdInteractiveAuthentication = true;
    };
  };
}
