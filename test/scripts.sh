#!/usr/bin/env bash

# Tests the shell scripts in ../scripts on small generated files. It needs no
# network access: curl is replaced by a stub.
# Usage: ./test/scripts.sh

set -uo pipefail

SCRIPTS=$(cd "$(dirname "${BASH_SOURCE[0]}")/../scripts" && pwd) || exit 1
readonly SCRIPTS DATE=20260401
readonly TRADE="EQY_US_ALL_TRADE_${DATE}" MASTER="EQY_US_ALL_REF_MASTER_${DATE}" BBO="SPLITS_US_ALL_BBO"
readonly MERGED="EQY_US_ALL_BBO_${DATE}.psv"

workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT
cd "$workdir" || exit 1
mkdir bin
passed=0
failed=0

# check <name> <expected> <actual>
check() {
  if [[ "$2" == "$3" ]]; then
    passed=$((passed + 1))
  else
    failed=$((failed + 1))
    printf 'FAILED: %s\n  expected: %q\n  actual:   %q\n' "$1" "$2" "$3" >&2
  fi
}

# run <script> <args...>: sets rc; the output goes to the file "log"
run() {
  local script="$1"
  shift
  PATH="${workdir}/bin:${PATH}" "${SCRIPTS}/${script}" "$@" > log 2>&1
  rc=$?
}

# stub <command>: replaces a command with the script read from stdin
stub() { rm -f "bin/$1"; { echo '#!/usr/bin/env bash'; echo "REAL=$(command -v "$1")"; cat; } > "bin/$1"; chmod +x "bin/$1"; }

# Creates the directory "data" with gzipped files of symbols XA, YA and ZA.
# Within each symbol the records are ordered by time, then by sequence number;
# ordering by the whole line would swap the two records at time 2.
new_data() {
  local sym rows='2|Z|%s|1\n2|A|%s|2\n3|A|%s|3\n'
  rm -rf data bin/*
  mkdir data
  for sym in XA YA ZA; do
    # shellcheck disable=SC2059
    { echo 'Time|Exchange|Symbol|Seq'; printf "$rows" $sym $sym $sym; echo 'END|20260401|3'; } \
      | gzip > "data/${BBO}_${sym:0:1}_${DATE}.gz"
  done
  # shellcheck disable=SC2059
  { echo 'Time|Exchange|Symbol|Seq'; for sym in XA YA ZA; do printf "$rows" $sym $sym $sym; done; echo 'END|20260401|9'; } \
    | gzip > "data/${TRADE}.gz"
  printf 'Symbol|Name\nXA|x\nYA|y\nZA|z\nEND|3\n' | gzip > "data/${MASTER}.gz"
}

rows() { tail -n +2 "$1" | wc -l | tr -d ' '; }
symbols() { tail -n +2 "$1" | cut -d'|' -f"$2" | sort -u | paste -sd, -; }
seqs() { tail -n +2 "$1" | awk -F'|' -v s="$2" '$3 == s { printf "%s", $4 }'; }
leftovers() { find data \( -name '*.tmp*' -o -name '*.gz' \) | wc -l | tr -d ' '; }

### arguments
run sort.sh --help;                                check "help exits with 0" 0 "$rc"
run sort.sh --csvdir;                              check "missing value" "ERROR: --csvdir requires a value" "$(head -n 1 log)"
run sort.sh --dates "$DATE";                       check "missing csvdir" "ERROR: --csvdir is required" "$(head -n 1 log)"
# shellcheck disable=SC2016
run sort.sh -c . -d "$DATE" -s '$(touch injected)'; check "invalid size is rejected" 1 "$rc"
check "size is not evaluated" "" "$(ls injected 2> /dev/null)"
new_data
run preparePSVs.sh -c data -d "${DATE},2026-04-02" -s small
check "invalid second date is rejected" 1 "$rc"
check "nothing is processed if a date is invalid" "" "$(ls data/*.psv 2> /dev/null)"

### preparePSVs.sh
new_data
run preparePSVs.sh -c data -d "$DATE" -s small
check "prepare succeeds" 0 "$rc"
check "prepare keeps all trades and drops END" 9 "$(rows "data/${TRADE}.psv")"
check "prepare keeps all quotes" 3 "$(rows "data/${BBO}_Y_${DATE}.psv")"
check "prepare leaves no temporary or gz file" 0 "$(leftovers)"
run preparePSVs.sh -c data -d "$DATE" -s small
check "prepare can be repeated" "0 9" "$rc $(rows "data/${TRADE}.psv")"
run preparePSVs.sh -c data -d "$DATE" -s tiny
check "prepare restricts trades to a smaller size" "0 ZA" "$rc $(symbols "data/${TRADE}.psv" 3)"
check "prepare restricts master to a smaller size" ZA "$(symbols "data/${MASTER}.psv" 1)"
run preparePSVs.sh -c data -d "$DATE" -s small
check "prepare rejects a larger size than before" 1 "$rc"
check "rejected file is unchanged" 3 "$(rows "data/${TRADE}.psv")"

new_data
gunzip -c "data/${TRADE}.gz" | sed '$d' | gzip > t.gz && mv t.gz "data/${TRADE}.gz"
run preparePSVs.sh -c data -d "$DATE" -s small
check "last record is kept if there is no END line" 9 "$(rows "data/${TRADE}.psv")"

new_data
gunzip -c "data/${BBO}_Y_${DATE}.gz" | head -n 2 > "data/${BBO}_Y_${DATE}"
run preparePSVs.sh -c data -d "$DATE" -s small
check "partially unzipped file is ignored" "0 3" "$rc $(rows "data/${BBO}_Y_${DATE}.psv")"

new_data
gunzip "data/${BBO}_Y_${DATE}.gz"
run preparePSVs.sh -c data -d "$DATE" -s small
check "manually unzipped file is accepted" "0 3" "$rc $(rows "data/${BBO}_Y_${DATE}.psv")"

new_data
rm "data/${BBO}_Y_${DATE}.gz"
run preparePSVs.sh -c data -d "$DATE" -s small
check "missing quote file gives a warning" "0 1 9" "$rc $(grep -c 'WARNING: no quote file for letters: Y' log) $(rows "data/${TRADE}.psv")"

new_data
rm data/"${BBO}"_*
run preparePSVs.sh -c data -d "$DATE" -s small
check "no quote file at all is an error" "1 0" "$rc $(find data -name '*.psv*' | wc -l | tr -d ' ')"

new_data
rm "data/${MASTER}.gz"
run preparePSVs.sh -c data -d "$DATE" -s small
check "missing file is reported before any work" "1 0" "$rc $(find data -name '*.psv*' | wc -l | tr -d ' ')"

new_data
head -c 60 "data/${BBO}_Y_${DATE}.gz" > t.gz && mv t.gz "data/${BBO}_Y_${DATE}.gz"
run preparePSVs.sh -c data -d "$DATE" -s small
check "truncated gz file fails" 1 "$rc"
check "truncated gz file gives no PSV file" "" "$(find data -name "${BBO}_Y_*psv*")"

new_data
stub sed <<< 'exit 4'
run preparePSVs.sh -c data -d "$DATE" -s small
check "sed failure is reported" 1 "$rc"
check "gz files are kept on failure" 5 "$(leftovers)"

# a stopped run must not leave background jobs or partial files behind
new_data
# shellcheck disable=SC2016
stub gunzip <<< '"$REAL" "$@" | head -n 2; echo started >> started; exec sleep 20'
rm -f started
PATH="${workdir}/bin:${PATH}" "${SCRIPTS}/preparePSVs.sh" -c data -d "$DATE" -s small > log 2>&1 &
pid=$!
for _ in {1..100}; do [[ "$(wc -l 2> /dev/null < started)" -eq 5 ]] && break; sleep 0.1; done
kill -TERM "$pid"
wait "$pid"
check "stopped run fails" 143 "$?"
check "stopped run leaves only the gz files" 5 "$(find data -type f | wc -l | tr -d ' ')"
rm -f bin/gunzip
run preparePSVs.sh -c data -d "$DATE" -s small
check "stopped run can be repeated" "0 9 3" "$rc $(rows "data/${TRADE}.psv") $(rows "data/${BBO}_Z_${DATE}.psv")"

### sort.sh
prepared() { new_data; run preparePSVs.sh -c data -d "$DATE" -s small; }
# fails the FAIL-th call of sort
failing_sort() {
  rm -f calls
  # shellcheck disable=SC2016
  stub sort <<< 'echo >> calls; [[ $(wc -l < calls) -eq '"$1"' ]] && exit 2; exec "$REAL" "$@"'
}

prepared
run sort.sh -c data -d "$DATE" -s small
check "sort succeeds" 0 "$rc"
check "trades are sorted by time" 222222333 "$(tail -n +2 "data/${TRADE}.psv" | cut -d'|' -f1 | tr -d '\n')"
check "quotes are sorted by time" 222222333 "$(tail -n +2 "data/${MERGED}" | cut -d'|' -f1 | tr -d '\n')"
check "merged file has one header" 1 "$(grep -c '^Time' "data/${MERGED}")"
check "trades of the same time keep their order" 123 "$(seqs "data/${TRADE}.psv" XA)"
check "quotes of the same time keep their order" 123 "$(seqs "data/${MERGED}" YA)"
check "split and temporary files are removed" 3 "$(find data -type f | wc -l | tr -d ' ')"
run sort.sh -c data -d "$DATE" -s small
check "sort can be repeated" "0 9 9" "$rc $(rows "data/${TRADE}.psv") $(rows "data/${MERGED}")"

# calls of sort: 1: trade, 2-4: quotes, 5: merge
for call in {1..5}; do
  prepared
  failing_sort "$call"
  run sort.sh -c data -d "$DATE" -s small
  check "failure of sort call ${call} is reported" 1 "$((rc != 0))"
  check "failure of sort call ${call} leaves no partial file" "0 0" "$(leftovers) $(find data -name "$MERGED" | wc -l | tr -d ' ')"
  rm -f bin/sort
  run sort.sh -c data -d "$DATE" -s small
  check "no quote is lost after failure of sort call ${call}" "0 XA,YA,ZA 9" "$rc $(symbols "data/${MERGED}" 3) $(rows "data/${MERGED}")"
done

prepared
rm "data/${BBO}_X_${DATE}.psv"
run sort.sh -c data -d "$DATE" -s small
check "missing letter gives a warning" "0 1" "$rc $(grep -c 'WARNING: no quote file for letters: X' log)"
prepared
rm "data/${BBO}_X_${DATE}.psv"
echo precious > "data/${MERGED}"
run sort.sh -c data -d "$DATE" -s small
check "merged file is not overwritten if letters are missing" "1 precious" "$rc $(cat "data/${MERGED}")"

# more files than sort merges at once by default
new_data
for letter in {A..W}; do
  gunzip -c "data/${BBO}_X_${DATE}.gz" | sed "s/|XA|/|${letter}A|/" | gzip > "data/${BBO}_${letter}_${DATE}.gz"
done
gunzip -c "data/${TRADE}.gz" | sed 's/|XA|/|AA|/' | gzip > t.gz && mv t.gz "data/${TRADE}.gz"
gunzip -c "data/${MASTER}.gz" | sed 's/^XA|/AA|/' | gzip > t.gz && mv t.gz "data/${MASTER}.gz"
run preparePSVs.sh -c data -d "$DATE"
check "full size is prepared" 0 "$rc"
run preparePSVs.sh -c data -d "$DATE"
check "full size can be repeated" "0 9" "$rc $(rows "data/${TRADE}.psv")"
run sort.sh -c data -d "$DATE"
check "full size is merged" "0 78 123" "$rc $(rows "data/${MERGED}") $(seqs "data/${MERGED}" MA)"

### downloadTAQ.sh
# $1: body of a curl stub; $out is the value of --output
stub_curl() {
  # shellcheck disable=SC2016
  { echo 'args=("$@"); for i in "${!args[@]}"; do [[ "${args[i]}" == --output ]] && out="${args[i+1]}"; done'; echo "$1"; } | stub curl
}
rm -rf data bin/*
# shellcheck disable=SC2016
stub_curl 'echo content > "$out"; printf 200'
run downloadTAQ.sh -c data/new -d "$DATE" -s tiny
check "download succeeds" "0 3" "$rc $(find data/new -name '*.gz' | wc -l | tr -d ' ')"
stub_curl 'printf 416; exit 22'
run downloadTAQ.sh -c data/new -d "$DATE" -s tiny
check "complete download can be repeated" 0 "$rc"
stub_curl 'printf 503; exit 22'
run downloadTAQ.sh -c data/new -d "$DATE" -s tiny
check "HTTP error is reported" 1 "$rc"
stub_curl 'printf 404; exit 22'
run downloadTAQ.sh -c data/new -d "$DATE" -s tiny
check "local files are kept if the server no longer has them" 1 "$(grep -c 'keeping the local file' log)"

# the server lacks the files whose name matches $MISSING
# shellcheck disable=SC2016
stub_curl 'if [[ "$out" == *$MISSING* ]]; then printf 404; exit 22; fi; echo content > "$out"; printf 200'
export MISSING=BBO_Y
run downloadTAQ.sh -c data/gap -d "$DATE" -s small
check "missing quote file is skipped" "0 4 1" "$rc $(find data/gap -name '*.gz' | wc -l | tr -d ' ') $(grep -c 'WARNING: the server has no quote file.*: Y$' log)"
for MISSING in BBO_ TRADE REF_MASTER; do
  rm -rf data/gap
  run downloadTAQ.sh -c data/gap -d "$DATE" -s small
  check "missing ${MISSING} files are an error" 1 "$rc"
done
unset MISSING

### static analysis
if command -v shellcheck > /dev/null 2>&1; then
  check "shellcheck" "" "$(shellcheck -x -P SCRIPTDIR "$SCRIPTS"/*.sh "${SCRIPTS}/../test/scripts.sh" 2>&1)"
else
  echo "shellcheck is not installed, skipping static analysis"
fi

echo "${passed} script tests passed, ${failed} failed"
((failed == 0))
