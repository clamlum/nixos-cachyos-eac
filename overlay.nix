{ nix-cachyos-kernel }:
final: prev:
let
  inherit (prev) lib;

  pinnedPkgs = import nix-cachyos-kernel.inputs.nixpkgs {
    system = prev.stdenv.hostPlatform.system;
    config = {
      allowUnfree = true;
      allowInsecurePredicate = _: true;
    };
  };

  mirrorPrefix = "https://mirror.cachyos.org/repo/x86_64/cachyos/";
  cdnPrefix = "https://cdn77.cachyos.org/repo/x86_64/cachyos/";
  archivePrefix = "https://archive.cachyos.org/archive/cachyos/";

  # mirror.cachyos.org returns HTTP 200 HTML placeholder pages on missing/rotated
  # packages instead of 404, causing Nix fetchurl hash mismatches before any
  # fallback URL is tried. Rewrite it to use archive.cachyos.org (immutable
  # archive for rotated kernel packages) and cdn77.cachyos.org (live rolling
  # repo with proper 404).
  rewriteCachyosUrl =
    url:
    if lib.hasPrefix mirrorPrefix url then
      let
        filename = lib.removePrefix mirrorPrefix url;
      in
      if lib.hasPrefix "linux-cachyos-eac" filename then
        [
          "${archivePrefix}${filename}"
          "${cdnPrefix}${filename}"
        ]
      else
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
        url
        "${cdnPrefix}${filename}"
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
