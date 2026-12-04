{ pkgs, lib, config, nix-cachyos-kernel, ... }:
let
  cfg = config.cachyosEac.kernel;
in
{
  options.cachyosEac.kernel = {
    enable = lib.mkEnableOption "Enable CachyOS Kernel";
  };

  config = lib.mkIf cfg.enable {
    nixpkgs.overlays = [
      nix-cachyos-kernel.overlays.pinned
      (_final: prev: {
        cachyosKernels = prev.cachyosKernels // {
          # powerManagement.cpuFreqGovernor reads kernelPackages.cpupower, which fails
          # to unpack from the prebuilt CachyOS .pkg.tar.zst kernel archive.
          linuxPackages-cachyos-eac = prev.cachyosKernels.linuxPackages-cachyos-eac.extend (
            _: _: {
              inherit (prev.linuxPackages_latest) cpupower;
            }
          );
        };
      })
    ];

    specialisation.eac.configuration = {
      boot.kernelPackages = lib.mkForce pkgs.cachyosKernels.linuxPackages-cachyos-eac;
      boot.kernelPatches = lib.mkForce [ ];
      boot.extraModulePackages = lib.mkForce [ ];
      boot.kernelParams = lib.mkAfter [
        "lockdown=integrity"
        "lsm=landlock,lockdown,yama,integrity,bpf"
        "iommu.passthrough=0"
        "intel_iommu=on"
        "amd_iommu=on"
        "module.sig_enforce=1"
        "sysctl.kernel.kexec_load_disabled=1"
      ];
      boot.kernel.sysctl."kernel.kexec_load_disabled" = 1;
    };
  };
}
