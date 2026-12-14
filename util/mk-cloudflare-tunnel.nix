{
  pkgs,
  tunnelName,
  hostname,
  zoneName,
  origin,
  userCredential ? false,
  api ? "https://api.cloudflare.com/client/v4",
}:
pkgs.writeShellApplication {
  name = "setup-${tunnelName}-cloudflare-tunnel";
  runtimeInputs =
    with pkgs;
    [
      coreutils
      curl
      jq
    ]
    ++ lib.optional userCredential systemd;
  text = ''
    umask 077
    api=${pkgs.lib.escapeShellArg api}
    account=$(< "$CREDENTIALS_DIRECTORY/account_id")
    auth="Authorization: Bearer $(< "$CREDENTIALS_DIRECTORY/token")"
    host=${pkgs.lib.escapeShellArg hostname}
    name=${pkgs.lib.escapeShellArg tunnelName}

    request() {
      local path=$1
      shift
      curl --silent --show-error --fail-with-body --header @- "$api/$path" "$@" <<< "$auth" |
        jq -e 'if .success then .result else error(.errors | map(.message) | join("; ")) end'
    }

    zone=$(request "zones?name=${zoneName}&account.id=$account" | jq -er 'select(length == 1) | .[0].id')
    records="zones/$zone/dns_records"
    existing=$(request "$records?name=$host")
    tunnels="accounts/$account/cfd_tunnel"
    id=$(request "$tunnels?name=$name&is_deleted=false" | jq -r 'if length > 1 then error("Ambiguous tunnel") else .[0].id // empty end')
    if [[ $existing != '[]' ]]; then
      jq -e --arg target "$id.cfargotunnel.com" 'length == 1 and .[0].type == "CNAME" and .[0].content == $target and .[0].proxied' <<< "$existing" >/dev/null || {
        echo "Refusing to replace a different DNS record for $host" >&2
        exit 1
      }
    fi
    if [[ -z $id ]]; then
      id=$(request "$tunnels" --json "$(jq -cn --arg name "$name" '{name:$name,config_src:"cloudflare"}')" | jq -er '.id')
    fi

    config=$(jq -cn --arg host "$host" --arg origin ${pkgs.lib.escapeShellArg origin} \
      '{config:{ingress:[{hostname:$host,service:$origin},{service:"http_status:404"}]}}')
    request "$tunnels/$id/configurations" -X PUT --json "$config" >/dev/null
    ${
      if userCredential then
        ''
          dest="$HOME/.config/credstore.encrypted/$host"
          mkdir -p "$(dirname "$dest")"
        ''
      else
        ''
          dest="$RUNTIME_DIRECTORY/token"
        ''
    }
    tmp=$(mktemp "$dest.XXXXXX")
    trap 'rm -f "$tmp"' EXIT
    request "$tunnels/$id/token" | jq -ej 'select(type == "string" and length > 0)' \
      ${pkgs.lib.optionalString userCredential "| systemd-creds encrypt --user --name=tunnel - -"} > "$tmp"
    mv "$tmp" "$dest"
    if [[ $existing == '[]' ]]; then
      record=$(jq -cn --arg host "$host" --arg target "$id.cfargotunnel.com" \
        '{type:"CNAME",name:$host,content:$target,proxied:true}')
      request "$records" --json "$record" >/dev/null
    fi
    echo "Provisioned https://$host"
  '';
}
