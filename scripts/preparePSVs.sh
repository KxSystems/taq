#!/usr/bin/env bash

# Turns the gzipped NYSE TAQ files in --csvdir (fetched by downloadTAQ.sh or
# copied from elsewhere, e.g. an S3 bucket) into PSV files.

# '$d' below is a sed script (delete the last line), not a shell variable, so
# it is intentionally single-quoted.
# shellcheck disable=SC2016

set -euo pipefail

script_dir=$(dirname "${BASH_SOURCE[0]}")
# shellcheck source=common.sh
source "${script_dir}/common.sh"

# gawk is required for the in-place letter filtering (`gawk -i inplace`); the
# default macOS awk does not support it.
require_commands gunzip gawk

prepare_PSVs() {
  local date="$1"
  local letter fname tfname mfname letters pid
  local fnames=() gunzip_pids=()

  echo "Preparing PSV files for date ${date}"
  [[ -d "${CSVDIR}" ]] || die "Directory ${CSVDIR} does not exist" 1
  pushd "${CSVDIR}" > /dev/null

  for letter in "${LETTERARRAY[@]}"; do
    fnames+=("$(get_filename "SPLITS" "BBO_${letter}" "${date}")")
  done
  tfname=$(get_filename "EQY" "TRADE" "${date}")
  mfname=$(get_filename "EQY" "REF_MASTER" "${date}")
  fnames+=("${tfname}" "${mfname}")

  for fname in "${fnames[@]}"; do
    if [[ -f "${fname%.*}" || -f "${fname%.*}.psv" ]]; then
      echo "${fname} was already unzipped. Skipping."
    elif [[ -f "${fname}" ]]; then
      echo "Unzipping ${fname} in the background"
      gunzip "${fname}" &
      gunzip_pids+=("$!")
    else
      die "${fname} not found in ${CSVDIR}. Run downloadTAQ.sh first." 1
    fi
  done

  # A bare `wait` always returns 0, so a failed background gunzip would slip
  # past `set -e`; wait on each PID individually and abort on any failure.
  for pid in "${gunzip_pids[@]}"; do
    wait "${pid}" || die "A background gunzip failed while preparing ${date}" 1
  done

  # TODO: add check if last line starts with 'END'
  # Only freshly unzipped files lack the .psv extension; skip any that already
  # have a .psv from a previous run.
  echo "Removing last lines and adding proper extension"
  for fname in "${fnames[@]}"; do
    [[ -f "${fname%.*}" ]] && "${SED_INPLACE[@]}" '$d' "${fname%.*}" && mv "${fname%.*}" "${fname%.*}.psv"
  done

  letters=$(IFS=''; printf '%s' "${LETTERARRAY[@]}")
  if [[ ${#letters} -lt 26 ]]; then
    echo "Filtering master file for letters ${letters}"
    # in master file the Symbol is the first column
    gawk -i inplace -F'|' -v pat="^[$letters]" 'NR==1 || substr($1,1,1) ~ pat' "${mfname%.*}.psv"
    # in trade file the Symbol is the third column
    echo "Filtering trade file for letters ${letters}"
    gawk -i inplace -F'|' -v pat="^[$letters]" 'NR==1 || substr($3,1,1) ~ pat' "${tfname%.*}.psv"
  fi

  popd > /dev/null
}

echo "NYSE TAQ PSV preparation started."
start=$(date +%s)
readonly start

for date in "${DATEARRAY[@]}"; do
  check_date "${date}"
  prepare_PSVs "${date}"
done

end=$(date +%s)
readonly end
readonly duration=$((end - start))
echo "TAQ PSV preparation completed in ${duration} seconds."
