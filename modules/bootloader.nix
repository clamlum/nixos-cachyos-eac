{ pkgs, lib, config, ... }:
let
  cfg = config.cachyosEac.bootloader;
  esp = config.boot.loader.efi.efiSysMountPoint;
  signedBootloader = "${pkgs.cachyosKernels.systemd-boot-cachyos-signed}/systemd-bootx64.efi";
in
{
  options.cachyosEac.bootloader = {
    enable = lib.mkEnableOption "Enable CachyOS Bootloader";
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      pkgs.sbctl
    ];

    # Replace systemd-boot with CachyOS's signed bootloader (required for EAC v2)
    # and sign any unsigned NixOS kernels (e.g. mainline linuxPackages_latest) with
    # the enrolled sbctl key so both mainline and the EAC specialisation boot under
    # Secure Boot from a single menu.
    boot.loader.systemd-boot.extraInstallCommands = ''
      for dst in "${esp}/EFI/systemd/systemd-bootx64.efi" "${esp}/EFI/BOOT/BOOTX64.EFI"; do
        ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$dst")"
        if ! ${pkgs.diffutils}/bin/cmp -s "${signedBootloader}" "$dst" 2>/dev/null; then
          ${pkgs.coreutils}/bin/cp --no-preserve=mode,ownership "${signedBootloader}" "$dst.tmp"
          ${pkgs.coreutils}/bin/mv -f "$dst.tmp" "$dst"
        fi
      done

      for kernel in "${esp}"/EFI/nixos/*-bzImage.efi; do
        [ -e "$kernel" ] || continue
        sig_info=$(${pkgs.sbsigntool}/bin/sbverify --list "$kernel" 2>&1 || true)
        case "$sig_info" in
          *"No signature table present"*)
            ${pkgs.sbctl}/bin/sbctl sign "$kernel"
            ;;
        esac
      done

      ${pkgs.coreutils}/bin/sync -f "${esp}"
    '';
  };
}
