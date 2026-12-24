{ lib, util, ... }:
{
  options.unit.niri = util.panel-options lib // {
    useNoctalia = lib.mkEnableOption "Noctalia instead of Waybar and greetd";
    hdrFork = lib.mkEnableOption "the experimental Niri HDR fork";
    macbookTouchpad = lib.mkEnableOption "MacBook-style touchpad input";
    swapCaps = lib.mkEnableOption "swapping Caps Lock and Control";
    threeFingerDrag = lib.mkEnableOption "three-finger dragging";
    gestureSwipeFingers = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.positive;
      default = null;
    };
    gaps = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 10;
    };
    radius = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 10;
    };
    display = lib.mkOption {
      type = lib.types.listOf lib.types.raw;
      default = [ ];
    };
    extraKeybinds = lib.mkOption {
      type = lib.types.listOf lib.types.raw;
      default = [ ];
    };
  };
}
