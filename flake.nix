{
  description = "A flake to setup the cachyos kernel and bootloader for EACv2 support on NixOS";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nix-cachyos-kernel.url = "github:xddxdd/nix-cachyos-kernel/release";
  };

  outputs = { self, nix-cachyos-kernel, ... }: {
    overlays.default = import ./overlay.nix { inherit nix-cachyos-kernel; };

    nixosModules = {
      cachyosEac = {
        imports = [ ./modules/default.nix ];
        _module.args.nix-cachyos-kernel = nix-cachyos-kernel;
      };
      default = self.nixosModules.cachyosEac;
    };
  };
}
