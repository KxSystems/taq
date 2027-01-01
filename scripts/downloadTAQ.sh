#!/usr/bin/env bash

# Downloads the gzipped NYSE TAQ files into --csvdir. Run preparePSVs.sh
# afterwards to turn them into PSV files. NYSE occasionally does not publish the
# quote file of a letter; such a file is skipped with a warning.

set -euo pipefail

# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

readonly URLPREFIX="https://ftp.nyse.com/Historical%20Data%20Samples/DAILY%20TAQ/"

require_commands curl

# Returns 1 if the server does not have the file; other failures are fatal.
download_file() {
  local fname="$1"
  local http_code rc=0

  # -C - resumes an interrupted download of a partial .gz file
  http_code=$(curl --fail --location --retry 3 -C - --output "${CSVDIR}/${fname}" \
    --write-out '%{http_code}' "${URLPREFIX}${fname}") || rc=$?

  if ((rc != 0)) && [[ "$http_code" == 404 ]]; then return 1; fi

  # 416 (range not satisfiable): there is nothing left to resume
  if ((rc != 0)) && [[ "$http_code" != 416 ]]; then
    die "Downloading ${URLPREFIX}${fname} failed (curl exit code ${rc}, HTTP status ${http_code})"
  fi
}

is_downloaded() {
  local base="$1"
  if [[ -f "${CSVDIR}/${base}" || -f "${CSVDIR}/${base}.psv" ]]; then
    echo "${base}.gz was already downloaded and unzipped. Skipping download."
  else
    return 1
  fi
}

download_TAQ() {
  local date="$1"
  local letter base found=0
  local missing=()

  echo "Downloading gzipped TAQ files for date ${date}"

  for letter in "${LETTERARRAY[@]}"; do
    base=$(get_basename SPLITS "BBO_${letter}" "$date")
    if is_downloaded "$base" || download_file "${base}.gz"; then
      found=$((found + 1))
    elif [[ -f "${CSVDIR}/${base}.gz" ]]; then
      echo "WARNING: ${base}.gz is not on the server, keeping the local file" >&2
      found=$((found + 1))
    else
      missing+=("$letter")
    fi
  done
  ((found > 0)) || die "The server has no quote file for date ${date}, check the date"
  if ((${#missing[@]} > 0)); then
    echo "WARNING: the server has no quote file for date ${date} and letters: ${missing[*]}" >&2
  fi

  # Downloaded last: preparePSVs.sh requires these two, so it rejects an
  # interrupted download instead of taking the remaining quote files as missing.
  for base in "$(get_basename EQY TRADE "$date")" "$(get_basename EQY REF_MASTER "$date")"; do
    is_downloaded "$base" || download_file "${base}.gz" \
      || die "${URLPREFIX}${base}.gz not found on the server"
  done
}

echo "NYSE TAQ download started."
mkdir -p "$CSVDIR"

for date in "${DATEARRAY[@]}"; do
  download_TAQ "$date"
done

echo "TAQ download completed in ${SECONDS} seconds."
