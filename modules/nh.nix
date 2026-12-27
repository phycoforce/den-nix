{ den, ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      formatter = pkgs.nixfmt-tree;

      packages = den.lib.nh.denPackages { fromFlake = true; } pkgs;
    };
}
