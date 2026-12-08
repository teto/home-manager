{ lib, pkgs, ... }:
lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
  dux-calendar-accounts = ./accounts.nix;
  dux-calendar-google = ./google.nix;
}
