{
  config,
  pkgs,
  ...
}:
let
  inherit (config.boot.kernelPackages) kernel kernelModuleMakeFlags stdenv;
  upstream =
    rev: hash:
    pkgs.fetchpatch2 {
      url = "https://github.com/torvalds/linux/commit/${rev}.patch";
      inherit hash;
    };
in
{
  boot.extraModulePackages = [ config.system.build.xe-reclaim ];
  boot.initrd.availableKernelModules = [ "xe" ];

  system.build.xe-reclaim = stdenv.mkDerivation {
    pname = "xe-reclaim";
    inherit (kernel) version src;
    nativeBuildInputs = kernel.moduleBuildDependencies;
    enableParallelBuilding = true;

    # Xe shares display sources with i915, but only xe.ko is built.
    unpackPhase = ''
      runHook preUnpack
      tar -xf "$src" --strip-components=1 linux-${kernel.version}/drivers/gpu/drm/{xe,i915}
      runHook postUnpack
    '';

    patches = [
      # Count populated objects, split purge from backup, then size backup batches.
      (upstream "2830e59a9268b2fdd11c9b920956edcb3a1361dd" "sha256-ruE2IZ3zRDBpT+Whj3Oe5kULnxBg9JVb26xZq1syFNc=")
      (upstream "4ab4fb32bfbbb20459413cfc15c880d7313546a9" "sha256-mIZlLIR0IIK7J1gMXA2bWI1YrXhhDPu1aOShIhKfq3o=")
      (upstream "f4e86e1f5ab5bc4edb368a6d3e21bcd0f3922c54" "sha256-JsVembbvtPj0sRXPwI8jwi0wZujlInF4NfQwuWHMt3I=")
      # Walk DONTNEED buffers before the active working set.
      (upstream "deaef39cb41a602c03c86e6b5a01e4a3b4934f48" "sha256-jbnrrxJ2FPIK5nAWO15hwmn8cSpdsPfDAHENOY7jK+w=")
    ];

    # External Kbuild's srctree contains headers, not the driver sources.
    postPatch = ''
      substituteInPlace drivers/gpu/drm/xe/Makefile \
        --replace-fail '$(srctree)/drivers/gpu/drm/i915/display' '$(src)/../i915/display'
      sed -i 's/^#define TRACE_INCLUDE_PATH .*/#define TRACE_INCLUDE_PATH ./' \
        drivers/gpu/drm/{xe/xe_trace*.h,i915/display/intel_display_trace.h}
    '';

    makeFlags = kernelModuleMakeFlags ++ [
      "-C"
      "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
      "M=$(PWD)/drivers/gpu/drm/xe"
      # Use the upstream default without changing the stock kernel's Kconfig.
      "KCFLAGS=-DCONFIG_DRM_XE_SHRINKER_NON_PURGEABLE_SEEKS=8"
      "INSTALL_MOD_PATH=${placeholder "out"}"
      "INSTALL_MOD_DIR=updates"
    ];
    buildFlags = [ "modules" ];
    installTargets = [ "modules_install" ];
  };
}
