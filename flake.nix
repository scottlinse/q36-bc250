{
  description = "QuarkStar (q36) for the AMD BC-250";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    q36 = {
      url = "github:Ninnix/q36";
      flake = false;
    };
  };

  outputs = { self, nixpkgs, q36 }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      mkQ36 = p: p.callPackage ./package.nix { src = q36; };
    in
    {
      packages.${system} = rec {
        q36 = mkQ36 pkgs;
        default = q36;
      };

      overlays.default = final: _prev: { q36 = mkQ36 final; };

      nixosModules.default = { lib, pkgs, ... }: {
        imports = [ ./module.nix ];
        services.q36.package = lib.mkDefault (mkQ36 pkgs);
      };
    };
}
