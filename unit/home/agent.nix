{ lib, ... }:
{
  options.agent = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = { };
    description = "Shared AI agent configuration.";
  };

  config.agent.context = lib.mkDefault "Never add description or Co-Author in git commit. Only write very brief sentence of description when making PR. Never use dash other than `-` (e.g., —).";
}
