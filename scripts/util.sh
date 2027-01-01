#!/usr/bin/env bash
# shellcheck shell=bash

# Helper functions. This file is meant to be sourced.

# Prints an error message and exits. In a command substitution only the
# subshell exits, so the caller has to check its status.
die() {
  echo "ERROR: $1" >&2
  exit "${2:-1}"
}

# "${array[@]}" of an empty array is an error under `set -u` before bash 4.4.
# Stock macOS has bash 3.2.
if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 404)); then
  die "bash 4.4 or later is required, this is ${BASH_VERSION}"
fi

# Prints the symbol range (<first letter>-<last letter>) of a --size value.
get_letters() {
  case "$1" in
    full)   echo 'A-Z' ;;
    xlarge) echo 'I-Z' ;;
    large)  echo 'P-Z' ;;
    medium) echo 'T-Z' ;;
    small)  echo 'X-Z' ;;
    tiny)   echo 'Z-Z' ;;
    *) die "Unknown SIZE: '$1'. Valid options are: tiny small medium large xlarge full" ;;
  esac
}

check_date() {
  [[ "$1" =~ ^[0-9]{4}(0[1-9]|1[0-2])(0[1-9]|[12][0-9]|3[01])$ ]] \
    || die "DATE must be in YYYYMMDD format. Got: '$1'"
}

# Prints the name of a TAQ file without extension.
get_basename() {
  local type="$1" content="$2" date="$3"
  echo "${type}_US_ALL_${content}_${date}"
}

# Abort unless every named command is available on PATH.
require_commands() {
  local cmd missing=()
  for cmd in "$@"; do
    command -v "$cmd" > /dev/null 2>&1 || missing+=("$cmd")
  done
  if ((${#missing[@]} > 0)); then
    die "Required command(s) not found on PATH: ${missing[*]}"
  fi
}
