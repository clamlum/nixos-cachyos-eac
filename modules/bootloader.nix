{ pkgs, lib, config, ... }:
let
  cfg = config.cachyosEac.bootloader;
  esp = config.boot.loader.efi.efiSysMountPoint;
  bootMountPoint =
    if config.boot.loader.systemd-boot.xbootldrMountPoint != null then
      config.boot.loader.systemd-boot.xbootldrMountPoint
    else
      esp;
  signedBootloader = "${pkgs.cachyosKernels.systemd-boot-cachyos-signed}/systemd-bootx64.efi";
in
{
  options.cachyosEac.bootloader = {
    enable = lib.mkEnableOption "Enable CachyOS Bootloader";
    defaultToEac = lib.mkEnableOption "setting the default systemd-boot entry to the EAC specialisation";
  };

  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = config.boot.loader.systemd-boot.enable;
          message = "cachyosEac.bootloader.enable requires boot.loader.systemd-boot.enable to be true.";
        }
        {
          assertion = pkgs.stdenv.hostPlatform.isx86_64;
          message = "cachyosEac.bootloader.enable is only supported on x86_64-linux.";
        }
      ];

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

        for kernel in "${bootMountPoint}"/EFI/nixos/*-bzImage.efi; do
          [ -e "$kernel" ] || continue
          if ${pkgs.sbctl}/bin/sbctl verify "$kernel" >/dev/null 2>&1; then
            continue
          fi
          sig_info=$(${pkgs.sbsigntool}/bin/sbverify --list "$kernel" 2>&1 || true)
          case "$sig_info" in
            *CachyOS*)
              ;;
            *)
              ${pkgs.sbctl}/bin/sbctl sign "$kernel"
              ;;
          esac
        done

        ${pkgs.coreutils}/bin/sync -f "${esp}"
      '' + lib.optionalString (bootMountPoint != esp) ''
        ${pkgs.coreutils}/bin/sync -f "${bootMountPoint}"
      '';
    })

    (lib.mkIf cfg.defaultToEac {
      assertions = [
        {
          assertion = config.cachyosEac.kernel.enable;
          message = "cachyosEac.bootloader.defaultToEac requires cachyosEac.kernel.enable to be true.";
        }
        {
          assertion = config.boot.loader.systemd-boot.enable;
          message = "cachyosEac.bootloader.defaultToEac requires boot.loader.systemd-boot.enable to be true.";
        }
      ];

      # Point systemd-boot's default (or preferred, when bootCounting is enabled)
      # entry at the EAC specialisation while keeping both mainline and EAC entries
      # in the boot menu.
      boot.loader.systemd-boot.extraInstallCommands = lib.mkAfter ''
        (
          if [ -n "''${1:-}" ] && [ -e "$1/specialisation/eac" ]; then
            eac_toplevel="$(${pkgs.coreutils}/bin/readlink -f "$1/specialisation/eac")"
            target_init="init=''${eac_toplevel}/init"
            best_version=-1
            best_entry=""

            for entry in "${bootMountPoint}"/loader/entries/nixos-*.conf; do
              [ -f "$entry" ] || continue
              ver=""
              matched=0
              while IFS= read -r line || [ -n "$line" ]; do
                case "$line" in
                  "version "*)
                    ver="''${line#version }"
                    ;;
                  "options "*)
                    case " ''${line#options } " in
                      *" ''${target_init} "*)
                        matched=1
                        ;;
                    esac
                    ;;
                esac
              done < "$entry"

              if [ "$matched" -eq 1 ]; then
                case "$ver" in
                  ""|*[!0-9]*) ver=0 ;;
                esac
                if [ "$ver" -gt "$best_version" ]; then
                  best_version="$ver"
                  best_entry="$entry"
                fi
              fi
            done

            if [ -n "$best_entry" ]; then
              eac_entry_id="$(printf '%s\n' "''${best_entry##*/}" | ${pkgs.gnused}/bin/sed -E 's/\+[0-9]+(-[0-9]+)?\.conf$/.conf/')"
              # loader.conf is always stored on the ESP per systemd-boot-builder.py
              loader_conf="${esp}/loader/loader.conf"
              if [ -f "$loader_conf" ]; then
                if ${pkgs.gnugrep}/bin/grep -q '^preferred[[:space:]]' "$loader_conf"; then
                  key="preferred"
                else
                  key="default"
                fi
                ${pkgs.gawk}/bin/awk -v key="$key" -v val="$eac_entry_id" '
                  $1 == key && !replaced { print key " " val; replaced = 1; next }
                  { print }
                  END { if (!replaced) print key " " val }
                ' "$loader_conf" > "''${loader_conf}.tmp"
                ${pkgs.coreutils}/bin/sync "''${loader_conf}.tmp"
                ${pkgs.coreutils}/bin/mv -f "''${loader_conf}.tmp" "$loader_conf"
                ${pkgs.coreutils}/bin/sync -f "${esp}"
              fi
            else
              echo "warning: could not find systemd-boot entry for eac specialisation ($eac_toplevel)" >&2
            fi
          fi
        )
      '';
    })
  ];
}
