{
  config,
  lib,
  nix-cachyos-kernel,
  ...
}:
{
  imports = [
    ./bootloader.nix
    ./kernel.nix
    ./service.nix
  ];

  config = lib.mkIf (config.cachyosEac.kernel.enable || config.cachyosEac.bootloader.enable) {
    nixpkgs.overlays = [
      (import ../overlay.nix { inherit nix-cachyos-kernel; })
    ];
  };
}
