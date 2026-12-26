#!/usr/bin/env bash

# Downloads the gzipped NYSE TAQ files into --csvdir. Run preparePSVs.sh
# afterwards to turn them into PSV files.

set -euo pipefail

script_dir=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=common.sh
source "${script_dir}/common.sh"

readonly URLPREFIX="https://ftp.nyse.com/Historical%20Data%20Samples/DAILY%20TAQ/"

require_commands curl

download_TAQ() {
  local date="$1"
  local letter fname
  local fnames=()

  echo "Downloading gzipped TAQ files for date ${date}"
  mkdir -p "${CSVDIR}"
  pushd "${CSVDIR}" > /dev/null

  for letter in "${LETTERARRAY[@]}"; do
    fnames+=("$(get_filename "SPLITS" "BBO_${letter}" "${date}")")
  done
  fnames+=("$(get_filename "EQY" "TRADE" "${date}")" "$(get_filename "EQY" "REF_MASTER" "${date}")")

  for fname in "${fnames[@]}"; do
    if [[ -f "${fname%.*}" || -f "${fname%.*}.psv" ]]; then
      echo "${fname} was already downloaded and unzipped. Skipping download."
    else
      # -C - resumes an interrupted download of a partial .gz file
      curl -C - -O "${URLPREFIX}${fname}"
    fi
  done

  popd > /dev/null
}

echo "NYSE TAQ download started."
start=$(date +%s)
readonly start

for date in "${DATEARRAY[@]}"; do
  check_date "${date}"
  download_TAQ "${date}"
done

end=$(date +%s)
readonly end
readonly duration=$((end - start))
echo "TAQ download completed in ${duration} seconds."
