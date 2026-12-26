# lib/default.nix
_inputs: [
  (final: _prev: {
    inherit (import ./import-dir.nix { lib = final; }) importDir';
    nixgl = import ./nixgl-wrapper.nix { lib = final; };
  })
]
