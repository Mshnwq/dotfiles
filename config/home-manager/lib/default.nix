# lib/default.nix
inputs: [
  (final: prev: {
    inherit (import ./import-dir.nix { lib = final; }) importDir';
    nixgl = import ./nixgl-wrapper.nix { lib = final; };
  })
]
