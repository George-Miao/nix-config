{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}:
let
  cfg = config.services.syncthing;
  secret = osConfig.sops.secrets."syncthing/settings";

  # Home Manager's settings option generates per-device and per-folder store files.
  # Translate the same named settings to Syncthing's REST API only at startup.
  applySettings = pkgs.writeTextFile {
    name = "apply-syncthing-settings";
    executable = true;
    text = ''
      #!${pkgs.python3}/bin/python3 -I
      # Reload the oneshot job when the encrypted input changes: ${secret.sopsFile}
      import json
      import os
      import sys
      import time
      from contextlib import closing
      from http.client import HTTPConnection
      from pathlib import Path
      from urllib.parse import quote
      from xml.etree import ElementTree


      def report_error(kind, error, trace):
          # Exception messages can contain settings, paths or response bodies.
          sys.stderr.write(f"Syncthing settings: {kind.__name__} at line {trace.tb_lineno}\n")


      sys.excepthook = report_error
      settings = json.loads(Path(${builtins.toJSON secret.path}).read_bytes())
      devices = settings.pop("devices", {})
      for name, device in devices.items():
          device["deviceID"] = device.pop("id")
          device.setdefault("name", name)
          device.setdefault("autoAcceptFolders", False)


      def folder_device(ref):
          if isinstance(ref, str):
              ref = {"name": ref}
          ref["deviceID"] = devices[ref.pop("name")]["deviceID"]
          password = ref.pop("encryptionPasswordFile", None)
          if password is not None:
              ref["encryptionPassword"] = Path(password).read_bytes().decode()
          return ref


      folders = []
      ignores = {}
      for name, folder in settings.pop("folders", {}).items():
          if not folder.pop("enable", True):
              continue
          folder.setdefault("id", name)
          folder.setdefault("label", name)
          if not folder.setdefault("path", name).startswith(("/", "~/")):
              sys.exit("Syncthing folder paths must start with / or ~/")
          folder.setdefault("type", "sendreceive")
          folder.setdefault("copyOwnershipFromParent", False)
          folder["devices"] = [folder_device(ref) for ref in folder.get("devices", [])]
          patterns = folder.pop("ignorePatterns", None)
          if patterns is not None:
              ignores[folder["id"]] = patterns
          folders.append(folder)


      def clean(options):
          for key in list(options):
              value = options[key]
              if isinstance(value, dict):
                  clean(value)
              if value is None or value == {}:
                  del options[key]


      clean(settings)
      if not (devices or folders or settings):
          sys.exit(0)

      home = Path.home()
      if sys.platform == "darwin":
          xml = home / "Library/Application Support/Syncthing/config.xml"
      else:
          xml = Path(os.getenv("XDG_STATE_HOME") or home / ".local/state") / "syncthing/config.xml"
          legacy = Path(os.getenv("XDG_CONFIG_HOME") or home / ".config") / "syncthing/config.xml"
          if not xml.exists() and legacy.exists():
              xml = legacy

      headers = {"Content-Type": "application/json"}


      def request(method, endpoint, data=None):
          body = json.dumps(data) if data is not None else None
          with closing(HTTPConnection(${builtins.toJSON cfg.guiAddress}, timeout=30)) as connection:
              connection.request(method, "/rest/" + endpoint, body, headers)
              with connection.getresponse() as response:
                  if not 200 <= response.status < 300:
                      sys.exit(f"Syncthing settings: {method} returned HTTP {response.status}")
                  return response.read()


      def connect():
          # Both launchd and systemd can start the updater before the GUI is ready.
          for _ in range(60):
              try:
                  headers["X-API-Key"] = ElementTree.parse(xml).findtext("gui/apikey")
                  request("GET", "system/ping")
                  return
              except (FileNotFoundError, ConnectionRefusedError):
                  time.sleep(1)
          sys.exit("Timed out waiting for Syncthing's API")


      def apply(section, entries, key, override):
          endpoint = "config/" + section
          for entry in entries:
              request("POST", endpoint, entry)
          if override:
              managed = {entry[key] for entry in entries}
              for existing in json.loads(request("GET", endpoint)):
                  if existing[key] not in managed:
                      request("DELETE", endpoint + "/" + quote(existing[key], safe=""))


      connect()
      apply("devices", devices.values(), "deviceID", ${if cfg.overrideDevices then "True" else "False"})
      apply("folders", folders, "id", ${if cfg.overrideFolders then "True" else "False"})
      for folder_id, patterns in ignores.items():
          request("POST", "db/ignores?folder=" + quote(folder_id, safe=""), {"ignore": patterns})
      for section, options in settings.items():
          request("PUT", "config/" + section, options)
          if section == "gui":
              connect()  # Replacing GUI settings can rotate the local API key.
      if json.loads(request("GET", "config/restart-required"))["requiresRestart"]:
          request("POST", "system/restart")
    '';
  };
in
{
  services.syncthing = {
    enable = true;
    overrideFolders = false;
  };

  systemd.user.services.syncthing-settings = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    Unit = {
      Description = "Apply Syncthing settings";
      Requires = [ "syncthing.service" ];
      After = [ "syncthing.service" ];
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${applySettings}";
      RemainAfterExit = true;
    };
    Install.WantedBy = [ "default.target" ];
  };

  launchd.agents.syncthing-settings = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    config = {
      ProgramArguments = [ "${applySettings}" ];
      ProcessType = "Background";
      RunAtLoad = true;
    };
  };
}
