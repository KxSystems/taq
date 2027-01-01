#!/usr/bin/env bash

# Sorts the PSV files in --csvdir by time and merges the quote files into one.
# The split quote files are removed only after the merge is complete, so an
# interrupted run can be repeated.

set -euo pipefail

# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

require_commands head tail sort

# Time is the first column. -s keeps the original (sequence) order of records
# with the same time; without it, sort falls back to comparing whole lines.
readonly SORT=(sort -s -t '|' -k '1,1')

# Sorts a PSV file in place, keeping its header.
sort_file() {
  local file="$1"
  TMPFILES+=("${file}.tmp")
  {
    head -n 1 "$file"
    tail -n +2 "$file" | "${SORT[@]}"
  } > "${file}.tmp"
  mv "${file}.tmp" "$file"
}

merge_quotes() {
  local merged="$1"
  shift
  local file fd
  local inputs=()

  TMPFILES+=("${merged}.tmp")
  # skip the headers without writing another copy of the files to disk
  for file in "$@"; do
    exec {fd}< <(tail -n +2 "$file")
    inputs+=("/dev/fd/${fd}")
  done
  {
    head -n 1 "$1"
    # by default at most 16 files are merged at once, via temporary files
    "${SORT[@]}" -m --batch-size=32 "${inputs[@]}"
  } > "${merged}.tmp"
  for file in "${inputs[@]}"; do
    fd="${file##*/}"
    exec {fd}<&-
  done
  mv "${merged}.tmp" "$merged"
}

sort_by_time() {
  local date="$1"
  local trade merged letter file
  local quotes=() missing=()

  trade="${CSVDIR}/$(get_basename EQY TRADE "$date").psv"
  merged="${CSVDIR}/$(get_basename EQY BBO "$date").psv"
  [[ -f "$trade" ]] || die "${trade} not found. Run preparePSVs.sh first."

  for letter in "${LETTERARRAY[@]}"; do
    file="${CSVDIR}/$(get_basename SPLITS "BBO_${letter}" "$date").psv"
    if [[ -f "$file" ]]; then quotes+=("$file"); else missing+=("$letter"); fi
  done

  if ((${#quotes[@]} == 0)); then
    [[ -f "$merged" ]] || die "No quote files found for date ${date} in ${CSVDIR}"
  elif ((${#missing[@]} > 0)); then
    # Overwriting the merged file could lose the quotes of the missing letters.
    [[ ! -f "$merged" ]] \
      || die "${merged} exists, but the quote files of these letters are missing: ${missing[*]}. Delete the merged file if it is not needed, or restore the missing files."
    echo "WARNING: no quote file for letters: ${missing[*]}" >&2
  fi

  echo "Sorting trade file by time: ${trade}"
  sort_file "$trade"

  if ((${#quotes[@]} == 0)); then
    echo "Quote files were already merged into ${merged}. Skipping."
    return
  fi

  for file in "${quotes[@]}"; do
    echo "Sorting quote file by time: ${file}"
    sort_file "$file"
  done

  echo "Merging quote files into: ${merged}"
  merge_quotes "$merged" "${quotes[@]}"
  rm -f "${quotes[@]}"
}

echo "NYSE TAQ PSV sort by time started."
[[ -d "$CSVDIR" ]] || die "Directory ${CSVDIR} does not exist"

for date in "${DATEARRAY[@]}"; do
  sort_by_time "$date"
done

echo "TAQ data sort by time completed in ${SECONDS} seconds."
