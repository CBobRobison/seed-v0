{
  description = "Seed - recursively reconfigurable computing environment";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }: {
    nixosConfigurations = {

      # The immutable Seed that becomes our ISO.
      seed = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";

        modules = [
          ./seed.nix
        ];
      };


      # The recursively reconfigurable live Seed.
      #
      # seed.nix remains the protected base.
      # generated.nix contains capabilities acquired
      # during the current Seed session.
      seed-runtime = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";

        modules = [
          ./seed.nix
          ./generated.nix
        ];
      };
    };
  };
}
