#!/usr/bin/env bash
# shellcheck shell=bash
# CSVDIR, DATEARRAY, LETTERS and LETTERARRAY are consumed by the scripts that
# source this file, so they read as "unused" here.
# shellcheck disable=SC2034

# Argument parsing and cleanup shared by the scripts. This file is meant to be
# sourced; it processes the arguments of the sourcing script.

# shellcheck source=util.sh
source "$(dirname "${BASH_SOURCE[0]}")/util.sh"

# Byte-wise processing is all we need. It is faster than UTF-8 aware processing
# and makes sort order and letter ranges independent of the user's locale.
export LC_ALL=C

CSVDIR=""
DATES_RAW=""
SIZE="full"

usage() {
  echo "Usage: $0 --csvdir <dir> --dates <yyyymmdd1,yyyymmdd2,...> [--size tiny|small|medium|large|xlarge|full]"
}

usage_error() {
  echo "ERROR: $1" >&2
  usage >&2
  exit 1
}

while (($# > 0)); do
  case "$1" in
    --help|-h) usage; exit 0 ;;
    --csvdir|-c|--dates|-d|--size|-s)
      (($# > 1)) || usage_error "$1 requires a value"
      case "$1" in
        --csvdir|-c) CSVDIR="$2" ;;
        --dates|-d)  DATES_RAW="$2" ;;
        --size|-s)   SIZE="$2" ;;
      esac
      shift 2 ;;
    *) usage_error "Unknown option: $1" ;;
  esac
done

[[ -n "$CSVDIR" ]]    || usage_error "--csvdir is required"
[[ -n "$DATES_RAW" ]] || usage_error "--dates is required"

# Validate all dates before any of them is processed.
IFS=',' read -r -a DATEARRAY <<< "$DATES_RAW"
for date in "${DATEARRAY[@]}"; do
  check_date "$date"
done

LETTERS=$(get_letters "$SIZE") || exit

# Expand the range to an array of single letters.
LETTERARRAY=()
for letter in {A..Z}; do
  # shellcheck disable=SC2053  # the right-hand side is a pattern on purpose
  if [[ "$letter" == [$LETTERS] ]]; then LETTERARRAY+=("$letter"); fi
done

# Results are written to temporary files, which are renamed once complete. The
# scripts register them here to have them removed if they fail or are stopped.
TMPFILES=()

cleanup() {
  local pid
  for pid in $(jobs -p); do
    # stop the members of the job's pipeline too, not only its subshell
    pkill -P "$pid" 2> /dev/null || true
    kill "$pid" 2> /dev/null || true
  done
  wait
  rm -f "${TMPFILES[@]}"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
