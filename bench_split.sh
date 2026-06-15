#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

NIGHTLY="nightly"
DURATION="300"
RESULTS="results_split.csv"

rm -f "$RESULTS"
echo "config,bin_size,iterations,primes,time_ns" > "$RESULTS"

bench() {
    local label="$1"
    local binary_path="$2"
    local size
    size=$(stat -c%s "$binary_path" 2>/dev/null || stat -f%z "$binary_path" 2>/dev/null)
    local output
    output=$("$binary_path" "$DURATION" 2>/dev/null)
    read -r primes iterations time_ns <<< "$output"
    echo "$label,$size,$iterations,$primes,$time_ns" >> "$RESULTS"
    printf "%-32s primes=%-8d iterations=%-12d size=%-8d time=%dns\n" "$label" "$primes" "$iterations" "$size" "$time_ns"
}

# Build with: default_opt for most packages, lib_opt for prime-lib (empty = use default)
# LTO: pass "yes" as 4th arg to enable
toml_opt() {
    local val="$1"
    case "$val" in
        z|s) echo "\"${val}\"" ;;
        *)   echo "${val}" ;;
    esac
}

build_and_bench() {
    local label="$1"
    local bin_opt="$2"   # opt-level for binary and default
    local lib_opt="$3"   # opt-level for prime-lib (empty = same as bin_opt)
    local lto="$4"       # "yes" for LTO=thin

    local configs=()
    configs+=("--config" "profile.release.opt-level=$(toml_opt "$bin_opt")")
    if [ -n "$lib_opt" ]; then
        configs+=("--config" "profile.release.package.\"prime-lib\".opt-level=$(toml_opt "$lib_opt")")
    fi
    if [ "$lto" = "yes" ]; then
        configs+=("--config" "profile.release.lto=\"thin\"")
    fi

    RUSTC_WRAPPER="" cargo "+$NIGHTLY" build --release -p prime-finder-split "${configs[@]}" 2>&1 | tail -3
    bench "$label" "target/release/prime-finder-split"
}

echo "=== Split lib (same opt-level): O2, O3 (with count_primes in lib) ==="
build_and_bench "O2-split"  2  ""  ""
build_and_bench "O3-split"  3  ""  ""

echo ""
echo "=== Split lib + LTO=thin: O2, O3 ==="
build_and_bench "O2-split-LTO"  2  ""  "yes"
build_and_bench "O3-split-LTO"  3  ""  "yes"

echo ""
echo "=== Cross-opt split: bin Oz/s/1/2, lib O2/O3 ==="
for bin_opt in z s 1 2; do
    for lib_opt in 2 3; do
        label="O${bin_opt}-bin-O${lib_opt}-lib"
        build_and_bench "$label" "$bin_opt" "$lib_opt" ""
    done
done

echo ""
echo "=== Cross-opt split + LTO=thin: bin Oz/s/1/2, lib O2/O3 ==="
for bin_opt in z s 1 2; do
    for lib_opt in 2 3; do
        label="O${bin_opt}-bin-O${lib_opt}-lib-LTO"
        build_and_bench "$label" "$bin_opt" "$lib_opt" "yes"
    done
done

echo ""
echo "Done. Results in $RESULTS"
