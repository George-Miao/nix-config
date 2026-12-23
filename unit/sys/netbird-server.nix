{ config, lib, ... }:
let
  inherit (config.unit.netbird-server)
    domain
    oidc_config
    dns_domain
    oidc_authority
    client_id
    ;
  inherit (config.sops) secrets;
  turn_password = secrets."netbird/coturn_password".path;
in
{
  options.unit.netbird-server = {
    domain = lib.mkOption { type = lib.types.str; };
    oidc_config = lib.mkOption { type = lib.types.str; };
    dns_domain = lib.mkOption { type = lib.types.str; };
    oidc_authority = lib.mkOption { type = lib.types.str; };
    client_id = lib.mkOption { type = lib.types.str; };
  };

  config = {
    unit.acme.enabled = true;
    sops.secrets =
      lib.genAttrs
        [
          "netbird/coturn_password"
          "netbird/relay_password"
          "netbird/datastore_key"
          "netbird/turn_secret"
          "netbird/client_secret"
        ]
        (_: {
          sopsFile = ../../sops/other.json;
        });
    networking.firewall = {
      allowedTCPPorts = [
        80
        443
        33073
        10000
        33080
      ];
      allowedUDPPorts = [ 3478 ];
      allowedUDPPortRanges = [
        {
          from = 49152;
          to = 65535;
        }
      ];
    };
    services.nginx.virtualHosts.${domain} = {
      enableACME = true;
      forceSSL = true;
    };

    services.netbird.server = {
      inherit domain;
      enable = true;
      enableNginx = true;

      coturn = {
        enable = true;
        passwordFile = turn_password;
      };

      management = {
        oidcConfigEndpoint = oidc_config;
        dnsDomain = dns_domain;
        settings = {
          DataStoreEncryptionKey._secret = secrets."netbird/datastore_key".path;
          TURNConfig = {
            Secret._secret = secrets."netbird/turn_secret".path;
            Turns = [
              {
                Proto = "udp";
                URI = "turn:${domain}:3478";
                Username = "netbird";
                Password._secret = turn_password;
              }
            ];
          };
          Relay = {
            Addresses = [
              "rel://${domain}:443"
            ];
            Secret._secret = secrets."netbird/relay_password".path;
          };
          Signal.URI = "${domain}:443";
          IdpManagerConfig = {
            ManagerType = "zitadel";
            ClientConfig = {
              Issuer = oidc_authority;
              TokenEndpoint = "${oidc_authority}/oauth/v2/token";
              ClientID = "netbird";
              ClientSecret._secret = secrets."netbird/client_secret".path;
              GrantType = "client_credentials";
            };
            ExtraConfig = {
              ManagementEndpoint = "${oidc_authority}/management/v1";
            };
          };
          HttpConfig = {
            AuthIssuer = oidc_authority;
            AuthAudience = client_id;
            AuthKeysLocation = "${oidc_authority}/oauth/v2/keys";
            oidcConfigEndpoint = oidc_config;
          };
          DeviceAuthorizationFlow = {
            Provider = "hosted";
            ProviderConfig = {
              Audience = client_id;
              ClientID = client_id;
              TokenEndpoint = "${oidc_authority}/oauth/v2/token";
              DeviceAuthEndpoint = "${oidc_authority}/oauth/v2/device_authorization";
              Scope = "openid";
            };
          };
          PKCEAuthorizationFlow.ProviderConfig = {
            ClientID = client_id;
            ClientSecret = "";
            Audience = client_id;
            AuthorizationEndpoint = "${oidc_authority}/oauth/v2/authorize";
            TokenEndpoint = "${oidc_authority}/oauth/v2/token";
            DeviceAuthEndpoint = "";
            Scopes = "openid profile email offline_access api";
            UseIDToken = false;
            RedirectURI = [
              "https://${domain}/peer"
              "https://${domain}/peers"
              "http://localhost:53000/"
            ];
          };
        };
      };
      dashboard = {
        settings = {
          AUTH_AUTHORITY = oidc_authority;
          AUTH_SUPPORTED_SCOPES = "openid profile email offline_access api";
          AUTH_AUDIENCE = client_id;
          AUTH_CLIENT_ID = client_id;
          USE_AUTH0 = false;
          AUTH_REDIRECT_URI = "/peer";
          AUTH_SILENT_REDIRECT_URI = "/peers";
          NETBIRD_TOKEN_SOURCE = "accessToken";
          NGINX_SSL_PORT = "443";
        };
      };
    };
  };
}
