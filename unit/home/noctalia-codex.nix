{ pkgs, util, ... }:
{
  programs.noctalia = {
    extraPackages = [ (util.codex-usage pkgs) ];
    settings = {
      plugins = {
        enabled = [ "pop/codex-usage" ];
        # An explicit source list replaces both built-in catalogs.
        source =
          map
            (name: {
              inherit name;
              kind = "git";
              location = "https://github.com/noctalia-dev/${name}-plugins";
              enabled = true;
            })
            [
              "official"
              "community"
            ]
          ++ [
            {
              name = "nix";
              kind = "path";
              location = "${../../static/noctalia-plugins}";
              enabled = true;
            }
          ];
      };
      widget.codex-usage.type = "pop/codex-usage:usage";
    };
  };
}
