#!/usr/bin/env bash

# Turns the gzipped NYSE TAQ files in --csvdir (fetched by downloadTAQ.sh or
# copied from elsewhere, e.g. an S3 bucket) into PSV files. Each .gz file is
# removed once its PSV file is complete, so an interrupted run can be repeated.
# Missing quote files of some letters are skipped with a warning.

set -euo pipefail

# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

require_commands gunzip sed awk

# Keeps the header and the rows whose Symbol (column $1) is in the --size range.
filter_letters() {
  awk -F'|' -v col="$1" -v pat="^[${LETTERS}]" 'NR == 1 || $col ~ pat'
}

# Converts one file. symcol is the position of the Symbol column, or 0 if all
# rows are needed.
convert_file() {
  local path="$1" symcol="$2"
  local filter=(cat) unzip=(gunzip -c "${path}.gz")

  # Without a .gz file, the unzipped file is the source.
  if [[ ! -f "${path}.gz" ]]; then unzip=(cat "$path"); fi
  if ((symcol > 0)) && [[ "$LETTERS" != "A-Z" ]]; then filter=(filter_letters "$symcol"); fi

  # the last line of the original files starts with END, it is not a record
  "${unzip[@]}" | sed -e '${' -e '/^END/d' -e '}' | "${filter[@]}" > "${path}.psv.tmp"
  mv "${path}.psv.tmp" "${path}.psv"
  rm -f "${path}.gz" "$path"
}

# A PSV file from a previous run may have been filtered to a different --size.
# Restricts it to the current range; fails if it was prepared for a smaller one.
# All ranges end with Z, so it is enough to look for the first letter.
refilter_file() {
  local path="$1" symcol="$2"
  local first="${LETTERARRAY[0]}" rc=0

  if [[ "$LETTERS" == "A-Z" ]]; then
    awk -F'|' -v col="$symcol" -v first="$first" '
      NR > 1 && substr($col, 1, 1) == first { found = 1; exit }
      END { exit found ? 0 : 3 }' "${path}.psv" || rc=$?
  else
    TMPFILES+=("${path}.psv.tmp")
    awk -F'|' -v col="$symcol" -v first="$first" -v pat="^[${LETTERS}]" '
      NR == 1 { print; next }
      $col ~ pat { print; if (substr($col, 1, 1) == first) found = 1 }
      END { exit found ? 0 : 3 }' "${path}.psv" > "${path}.psv.tmp" || rc=$?
  fi

  if ((rc == 3)); then
    die "${path}.psv has no symbol starting with ${first}, it was probably prepared with a smaller --size. Delete it, then run downloadTAQ.sh and preparePSVs.sh again."
  elif ((rc != 0)); then
    die "Filtering ${path}.psv failed"
  fi
  if [[ "$LETTERS" != "A-Z" ]]; then mv "${path}.psv.tmp" "${path}.psv"; fi
}

# True if the file is there in any of the forms it can be converted from.
is_available() {
  [[ -f "$1.psv" || -f "$1.gz" || -f "$1" ]]
}

prepare_PSVs() {
  local date="$1"
  local letter path pid trade master
  local paths=() pids=() missing=()
  local -A symcol=()

  echo "Preparing PSV files for date ${date}"

  trade="${CSVDIR}/$(get_basename EQY TRADE "$date")"
  master="${CSVDIR}/$(get_basename EQY REF_MASTER "$date")"
  symcol["$trade"]=3
  symcol["$master"]=1
  # Check everything before starting any work. gunzip removes the .gz file when
  # it is done, hence an unzipped file without a .gz file is complete.
  for letter in "${LETTERARRAY[@]}"; do
    path="${CSVDIR}/$(get_basename SPLITS "BBO_${letter}" "$date")"
    if is_available "$path"; then paths+=("$path"); else missing+=("$letter"); fi
  done
  ((${#paths[@]} > 0)) \
    || die "No quote files found for date ${date} in ${CSVDIR}. Run downloadTAQ.sh first."
  for path in "$trade" "$master"; do
    is_available "$path" || die "${path}.gz not found. Run downloadTAQ.sh first."
    paths+=("$path")
  done
  if ((${#missing[@]} > 0)); then
    echo "WARNING: no quote file for letters: ${missing[*]}" >&2
  fi

  for path in "${paths[@]}"; do
    if [[ ! -f "${path}.psv" ]]; then
      echo "Converting ${path} in the background"
      TMPFILES+=("${path}.psv.tmp")
      convert_file "$path" "${symcol[$path]:-0}" &
      pids+=("$!")
    elif [[ -n "${symcol[$path]:-}" ]]; then
      echo "${path}.psv already exists. Checking its symbol range."
      refilter_file "$path" "${symcol[$path]}"
    else
      echo "${path}.psv already exists. Skipping."
    fi
  done

  # A bare `wait` always returns 0, so wait for each job individually.
  for pid in "${pids[@]}"; do
    wait "$pid" || die "A background conversion failed while preparing ${date}"
  done
}

echo "NYSE TAQ PSV preparation started."
[[ -d "$CSVDIR" ]] || die "Directory ${CSVDIR} does not exist"

for date in "${DATEARRAY[@]}"; do
  prepare_PSVs "$date"
done

echo "TAQ PSV preparation completed in ${SECONDS} seconds."
