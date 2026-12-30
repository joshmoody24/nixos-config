# Everything that customises nixpkgs itself. The standalone home-manager hosts
# and unit build their package sets by separate routes, so both import this and
# `pkgs` means the same thing on every machine.
{
  config.allowUnfree = true;

  overlays = [
    (final: prev: {
      claude-move = final.callPackage ./pkgs/claude-move.nix { };
      deque = final.callPackage ./pkgs/deque.nix { };
      dusklight = final.callPackage ./pkgs/dusklight.nix { };
      hints = final.callPackage ./pkgs/hints.nix { };
      morse-mouse = final.callPackage ./pkgs/morse-mouse.nix { };
      t3code = final.callPackage ./pkgs/t3code.nix { };
      tsrs = final.callPackage ./pkgs/tsrs.nix { };
    })
  ];
}
