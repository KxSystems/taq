#!/usr/bin/env bash

# Downloads the gzipped NYSE TAQ files into --csvdir. Run preparePSVs.sh
# afterwards to turn them into PSV files.

set -euo pipefail

# shellcheck source=common.sh
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

readonly URLPREFIX="https://ftp.nyse.com/Historical%20Data%20Samples/DAILY%20TAQ/"

require_commands curl

download_file() {
  local fname="$1"
  local http_code rc=0

  # -C - resumes an interrupted download of a partial .gz file
  http_code=$(curl --fail --location --retry 3 -C - --output "${CSVDIR}/${fname}" \
    --write-out '%{http_code}' "${URLPREFIX}${fname}") || rc=$?

  # 416 (range not satisfiable): there is nothing left to resume
  if ((rc != 0)) && [[ "$http_code" != 416 ]]; then
    die "Downloading ${URLPREFIX}${fname} failed (curl exit code ${rc}, HTTP status ${http_code})"
  fi
}

download_TAQ() {
  local date="$1"
  local letter base
  local bases=()

  echo "Downloading gzipped TAQ files for date ${date}"

  for letter in "${LETTERARRAY[@]}"; do
    bases+=("$(get_basename SPLITS "BBO_${letter}" "$date")")
  done
  bases+=("$(get_basename EQY TRADE "$date")" "$(get_basename EQY REF_MASTER "$date")")

  for base in "${bases[@]}"; do
    if [[ -f "${CSVDIR}/${base}" || -f "${CSVDIR}/${base}.psv" ]]; then
      echo "${base}.gz was already downloaded and unzipped. Skipping download."
    else
      download_file "${base}.gz"
    fi
  done
}

echo "NYSE TAQ download started."
mkdir -p "$CSVDIR"

for date in "${DATEARRAY[@]}"; do
  download_TAQ "$date"
done

echo "TAQ download completed in ${SECONDS} seconds."
