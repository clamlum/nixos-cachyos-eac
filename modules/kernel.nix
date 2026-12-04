{ pkgs, lib, config, ... }:
let
  cfg = config.cachyosEac.kernel;
in
{
  options.cachyosEac.kernel = {
    enable = lib.mkEnableOption "Enable CachyOS Kernel";
  };

  config = lib.mkIf cfg.enable {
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
