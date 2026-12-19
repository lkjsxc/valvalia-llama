#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
cd "$(dirname "$0")/.."
mode=${1:-}
case "$#:$mode" in
    0:) expected=2 ;;
    1:--260k-only) expected=1 ;;
    1:--interpreter) expected=3 ;;
    *) echo 'usage: bash scripts/reproduce.sh [--260k-only | --interpreter]' >&2; exit 2 ;;
esac
source scripts/compiler.sh
work=$(mktemp -d "$PWD/target/reproduce.XXXXXX")
report=$work/report.txt
models=$work/models
mkdir "$models"
echo "Report: $report"
say() { printf '%s\n' "$*" | tee -a "$report"; }
fail() { echo "$*" >&2; exit 1; }
matches=0
rounds=0
planned=5
if [[ $mode == --260k-only ]]; then planned=0; fi
summary() {
    local status=$? result=complete
    if ((status)); then result="failed (exit $status)"; fi
    say "$result parity=$matches/$expected benchmark rounds=$rounds/$planned"
}
trap summary EXIT

upstream=350e04fe35433e6d2941dce5a1f53308f87058eb
raw=https://raw.githubusercontent.com/karpathy/llama2.c/$upstream
hf=https://huggingface.co/karpathy/tinyllamas/resolve/main
fetch() {
    local url=$1 file=$2 digest=$3
    curl --retry 3 -fsSL -o "$file" "$url"
    [[ $(sha256sum < "$file" | cut -d' ' -f1) == "$digest" ]] || fail "digest mismatch for $url"
    say "input ${file##*/} $digest $url"
}
fetch "$raw/run.c" "$work/run.c" 9c4f2d5c6ae01b71726d1cc37530d71e60bff0ec7cc012565f16a43c1ca658bd
fetch "$hf/stories260K/stories260K.bin" "$models/stories260K.bin" b0a507e7ad0f626624f17112325e66691f9076d622e1d3274d103d00299f2696
fetch "$hf/stories260K/tok512.bin" "$models/tok512.bin" 037cb335abb25d1fa9e8ecae30ed2a3a8ace9302862ebcdc05d51a6bbb10c312
if ((planned)); then
    fetch "$hf/stories15M.bin" "$models/stories15M.bin" cd590644d963867a2b6e5a1107f51fad663c41d79c149fbecbbb1f95fa81f49a
    fetch "$raw/tokenizer.bin" "$models/tokenizer.bin" 50a52ef822ee9e83de5ce9d0be0a025a773d019437f58b5ff9dcafb063ece361
fi

say "valvalia $pin compiler sha256 $(sha256sum < "$compiler" | cut -d' ' -f1)"
say "machine $(lscpu | sed -n 's/^Model name: *//p'), $(nproc) CPUs, Linux $(uname -r)"
say "cc $(cc --version | head -1)"
cc -O3 -o "$work/run-O3" "$work/run.c" -lm
if ((planned)); then
    cc -O2 -o "$work/run-O2" "$work/run.c" -lm
    cc -O3 -march=native -o "$work/run-O3-native" "$work/run.c" -lm
fi
export LLAMA_MODELS=$models
"$compiler" build llama -o "$work/llama"

prompt='Once upon a time'
parity() {
    local model=$1 tokenizer=$2 digest=$3
    "$work/run-O3" "$models/$model" -z "$models/$tokenizer" -t 0 -n 128 -i "$prompt" > "$work/$model.reference"
    "$work/llama" "$model" "$tokenizer" 128 "$prompt" > "$work/$model.valvalia"
    cmp "$work/$model.reference" "$work/$model.valvalia" || fail "$model output differs"
    [[ $(sha256sum < "$work/$model.valvalia" | cut -d' ' -f1) == "$digest" ]] || fail "$model differs from recorded stdout"
    say "parity native $model steps=128 identical $digest"
    ((matches += 1))
}
parity stories260K.bin tok512.bin f2bfa1bcb16d5d2002a63c6dbf2e4931215949b88ac77d6cdc32f5937900c168
if [[ $mode == --260k-only ]]; then exit 0; fi
parity stories15M.bin tokenizer.bin 846e03085a737715b4dff0c22c76784931448948b4cecd80ba1c7b16944e9bb9
if [[ $mode == --interpreter ]]; then
    "$compiler" run llama --engine interpreter -- stories260K.bin tok512.bin 128 "$prompt" > "$work/interpreter.out"
    cmp "$work/stories260K.bin.reference" "$work/interpreter.out" || fail 'interpreter output differs'
    say 'parity interpreter stories260K.bin steps=128 identical'
    ((matches += 1))
fi

say "load average before benchmark: $(cut -d' ' -f1-3 /proc/loadavg)"
# Five rounds; each round runs every binary once, so drift spreads across them.
# Decode rate counts the tokens after the first, timed from the first token, as llama2.c does.
steps=256
declare -A rates loads walls
for round in 1 2 3 4 5; do
    for binary in run-O2 run-O3 run-O3-native; do
        start=$(date +%s%N)
        rate=$("$work/$binary" "$models/stories15M.bin" -z "$models/tokenizer.bin" -t 0 -n $steps -i "$prompt" 2>&1 >/dev/null \
            | sed -n 's/^achieved tok\/s: //p')
        [[ $rate =~ ^[0-9]+[.][0-9]+$ ]] || fail "missing rate for $binary"
        rates[$binary]+="$rate "
        walls[$binary]+="$(( ($(date +%s%N) - start) / 1000000 )) "
    done
    start=$(date +%s%N)
    timing=$("$work/llama" stories15M.bin tokenizer.bin $steps "$prompt" 2>&1 >/dev/null)
    walls[valvalia]+="$(( ($(date +%s%N) - start) / 1000000 )) "
    tokens=$(sed -n 's/^decode_tokens \([0-9]*\) .*/\1/p' <<< "$timing")
    micros=$(sed -n 's/.* decode_us \([0-9]*\)$/\1/p' <<< "$timing")
    [[ $tokens =~ ^[1-9][0-9]*$ && $micros =~ ^[1-9][0-9]*$ ]] || fail "missing decode timing"
    rates[valvalia]+="$(awk -v t="$tokens" -v u="$micros" 'BEGIN { printf "%.3f", t / u * 1000000 }') "
    loads[valvalia]+="$(sed -n 's/^load_ms //p' <<< "$timing") "
    rounds=$round
done
median() { tr ' ' '\n' | sed '/^$/d' | sort -g | sed -n 3p; }
say "benchmark stories15M.bin steps=$steps median of 5 decode tok/s (all five in brackets)"
for binary in run-O2 run-O3 run-O3-native valvalia; do
    say "  $binary $(median <<< "${rates[$binary]}") [${rates[$binary]% }] wall_ms median $(median <<< "${walls[$binary]}")"
done
say "  valvalia load_ms median $(median <<< "${loads[valvalia]}") [${loads[valvalia]% }]"
