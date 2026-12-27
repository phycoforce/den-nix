{ config, inputs, ... }:
{
  imports = [
    (inputs.flake-file.flakeModules.dendritic or { })
    (inputs.den.flakeModules.dendritic or { })
    # Misspelt aspect, host and user keys fail instead of being dropped.
    (inputs.den.flakeModules.strict or { })
  ];

  # The installed system trusts exactly the caches the flake names.
  den.default.nixos.nix.settings = {
    inherit (config.flake-file.nixConfig) extra-substituters extra-trusted-public-keys;
  };

  flake-file = {
    description = "Den starter for Aaron's NixOS desktop";

    nixConfig = {
      extra-substituters = [
        "https://cache.lantian.pub/lantian"
        "https://nix-community.cachix.org"
        "https://phycoforce.cachix.org"
      ];
      extra-trusted-public-keys = [
        "lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ="
        "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
        "phycoforce.cachix.org-1:a0cdy4WlT8NxyM5n3jrWdjoBXa5Iri3UVnM7VmvpwvY="
      ];
    };

    # Core framework inputs only; concern inputs live in their aspect module.
    inputs = {
      nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

      import-tree.url = "github:denful/import-tree";
      flake-file.url = "github:denful/flake-file";
      den.url = "github:denful/den";

      home-manager = {
        url = "github:nix-community/home-manager/master";
        inputs.nixpkgs.follows = "nixpkgs";
      };
    };
  };
}
