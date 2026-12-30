{ nix-cachyos-kernel }:
final: prev:
let
  inherit (prev) lib;

  pinnedPkgs = import nix-cachyos-kernel.inputs.nixpkgs {
    system = prev.stdenv.hostPlatform.system;
    config = {
      allowUnfree = true;
    };
  };

  mirrorPrefix = "https://mirror.cachyos.org/repo/x86_64/cachyos/";
  cdnPrefix = "https://cdn77.cachyos.org/repo/x86_64/cachyos/";
  archivePrefix = "https://archive.cachyos.org/archive/cachyos/";

  # mirror.cachyos.org (and currently archive.cachyos.org) can return HTTP 200
  # HTML placeholder pages on missing/rotated packages or outages instead of
  # 404, causing Nix fetchurl hash mismatches before any fallback URL is tried.
  # Always try cdn77.cachyos.org first (live rolling repo with proper 404) and
  # fall back to archive.cachyos.org (archive for rotated kernel packages).
  rewriteCachyosUrl =
    url:
    if lib.hasPrefix mirrorPrefix url then
      let
        filename = lib.removePrefix mirrorPrefix url;
      in
      [
        "${cdnPrefix}${filename}"
        "${archivePrefix}${filename}"
      ]
    else if lib.hasPrefix cdnPrefix url then
      let
        filename = lib.removePrefix cdnPrefix url;
      in
      [
        url
        "${archivePrefix}${filename}"
      ]
    else if lib.hasPrefix archivePrefix url then
      let
        filename = lib.removePrefix archivePrefix url;
      in
      [
        "${cdnPrefix}${filename}"
        url
      ]
    else
      [ url ];

  patchedFetchurl =
    args:
    let
      origUrls =
        if args ? urls then
          args.urls
        else if args ? url then
          [ args.url ]
        else
          [ ];
    in
    if origUrls == [ ] then
      pinnedPkgs.fetchurl args
    else
      pinnedPkgs.fetchurl (
        (removeAttrs args [
          "url"
          "urls"
        ])
        // {
          urls = lib.unique (lib.concatMap rewriteCachyosUrl origUrls);
        }
      );

  patchedCallPackage = pinnedPkgs.lib.callPackageWith (
    pinnedPkgs
    // {
      fetchurl = patchedFetchurl;
      callPackage = patchedCallPackage;
    }
  );

  patchedEac = lib.removeAttrs (patchedCallPackage "${nix-cachyos-kernel}/eac" {
    inputs = nix-cachyos-kernel.inputs;
  }) [
    "override"
    "overrideDerivation"
  ];

  baseCachyosKernels = (nix-cachyos-kernel.overlays.pinned final prev).cachyosKernels;
in
{
  cachyosKernels =
    baseCachyosKernels
    // patchedEac
    // {
      # powerManagement.cpuFreqGovernor reads kernelPackages.cpupower, which fails
      # to unpack from the prebuilt CachyOS .pkg.tar.zst kernel archive.
      linuxPackages-cachyos-eac = patchedEac.linuxPackages-cachyos-eac.extend (
        _: _: {
          inherit (prev.linuxPackages_latest) cpupower;
        }
      );
    };
}
