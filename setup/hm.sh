#!/usr/bin/env bash
export NIXPKGS_ALLOW_UNFREE=1
export ENABLE_SOPS=true
export HM_PROFILE="full"
home-manager switch --impure "$@"
