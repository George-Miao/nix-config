{
  dir,
  namespace ? "unit",
  only ? null,
}:
{ config, lib, ... }:
let
  # Only the entry point is a module. Files beside it belong to that unit.
  entry =
    file: type:
    let
      path = dir + "/${file}";
    in
    if type == "regular" && file != "default.nix" && lib.hasSuffix ".nix" file then
      load (lib.removeSuffix ".nix" file) path
    else if type == "directory" && builtins.pathExists (path + "/default.nix") then
      load file (path + "/default.nix")
    else
      [ ];

  load =
    name: path:
    let
      module = import path;
      # Forward the arguments requested by the original module, including _module.args.
      wrap =
        args:
        let
          body = if lib.isFunction module then module args else module;
        in
        {
          _file = toString path;
          imports = body.imports or [ ];
          options = lib.recursiveUpdate (body.options or { }) {
            ${namespace}.${name}.enabled = lib.mkEnableOption "${name} ${namespace}";
          };
          config = lib.mkIf config.${namespace}.${name}.enabled (
            body.config or (removeAttrs body [
              "imports"
              "options"
            ])
          );
        };
    in
    lib.optional (only == null || builtins.elem name only) (
      lib.setFunctionArgs wrap (if lib.isFunction module then lib.functionArgs module else { })
    );
in
{
  imports = lib.concatLists (lib.mapAttrsToList entry (builtins.readDir dir));
}
