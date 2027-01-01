{
  description = "NixOS configuration for the desktop";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    }; # home-manager

    glide-browser.url = "github:glide-browser/glide.nix";

    spicetify-nix = {
      url = "github:Gerg-L/spicetify-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixcord = {
      url = "github:kaylorben/nixcord";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # blud, a native app for T3 Code; fork until OneNoted/blud#6 is merged.
    blud = {
      url = "github:AfkaraLP/blud/nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

  }; # inputs

  outputs = { nixpkgs, home-manager, ... }@inputs:

    let
      system = "x86_64-linux";
    in {

      nixosConfigurations = {

        nixos = nixpkgs.lib.nixosSystem {

          inherit system;
          specialArgs = {
            inherit inputs;
          };

          modules = [
            ./configuration.nix
            ./.hidden/boot_options.nix

            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.backupFileExtension = "backup";

              home-manager.users.afkara.imports =
                [
                  ./home.nix
                  inputs.spicetify-nix.homeManagerModules.default
                  inputs.nixcord.homeModules.nixcord
                ];
              home-manager.extraSpecialArgs = { inherit inputs; };

            }
          ]; # modules

        }; # nixpkgs.lib.nixosSystem

      }; # nixosConfigurations

    }; # outputs
}
