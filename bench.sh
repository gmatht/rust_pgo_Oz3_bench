#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

NIGHTLY="nightly"
DURATION="300"
RESULTS="results.csv"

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

clean_all() {
    cargo "+$NIGHTLY" clean 2>/dev/null || true
    rm -rf target 2>/dev/null || true
}

LTO_ARG='--config profile.release.lto="thin"'
PGEN() { echo "-C profile-generate=/tmp/pgo-${1}"; }
PUSE() { echo "-C profile-use=/tmp/pgo-${1}"; }
PGENL() { echo "-C profile-generate=/tmp/pgo-${1}-lto"; }
PUSEL() { echo "-C profile-use=/tmp/pgo-${1}-lto"; }

toml_opt() {
    local val="$1"
    case "$val" in
        z|s) echo "\"${val}\"" ;;
        *)   echo "${val}" ;;
    esac
}

build_cross() {
    local label="$1"
    local bin_opt="$2"
    local lib_opt="$3"
    local lto="$4"
    local configs=()
    configs+=("--config" "profile.release.opt-level=$(toml_opt "$bin_opt")")
    configs+=("--config" "profile.release.package.\"prime-lib\".opt-level=$(toml_opt "$lib_opt")")
    if [ "$lto" = "yes" ]; then
        configs+=("--config" "profile.release.lto=\"thin\"")
    fi
    RUSTC_WRAPPER="" cargo "+$NIGHTLY" build --release -p prime-finder-split "${configs[@]}" 2>&1 | tail -3
    bench "$label" "target/release/prime-finder-split"
}
# ======================================================================
echo ""
echo "=== 5. Cross-opt split: bin Oz/s/1/2, lib O2/O3 ==="
for bin_opt in z s 1 2; do
    for lib_opt in 2 3; do
        build_cross "O${bin_opt}-bin-O${lib_opt}-lib" "$bin_opt" "$lib_opt" ""
    done
done

echo ""
echo "=== 5b. Cross-opt split + LTO=thin: bin Oz/s/1/2, lib O2/O3 ==="
for bin_opt in z s 1 2; do
    for lib_opt in 2 3; do
        build_cross "O${bin_opt}-bin-O${lib_opt}-lib-LTO" "$bin_opt" "$lib_opt" "yes"
    done
done


# ======================================================================
echo ""
echo "=== 4. Split lib (same opt-level): O2, O3 ==="
for opt in z s 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" cargo "+$NIGHTLY" build --release \
        -p prime-finder-split 2>&1 | tail -3
    bench "O${opt}-split" "target/release/prime-finder-split"
done

echo ""
echo "=== 4b. Split lib + LTO=thin: O2, O3 ==="
for opt in 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        cargo "+$NIGHTLY" build --release \
        -p prime-finder-split $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-split-LTO" "target/release/prime-finder-split"
done


# ======================================================================
echo "=== 1. Baseline: Oz, Os, O1, O2, O3 ==="
clean_all
for opt in z s 1 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" cargo "+$NIGHTLY" build --release -p prime-finder 2>&1 | tail -3
    bench "O${opt}" "target/release/prime-finder"
done

echo ""
echo "=== 1b. Baseline + LTO=thin: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        cargo "+$NIGHTLY" build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-LTO" "target/release/prime-finder"
done

# ======================================================================
echo ""
echo "=== 2. PGO: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    echo "--- PGO O${opt} ---"
    rm -rf "/tmp/pgo-${opt}"
    RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTFLAGS="$(PGEN $opt)" \
        cargo "+$NIGHTLY" build --release -p prime-finder 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTFLAGS="$(PUSE $opt)" \
        cargo "+$NIGHTLY" build --release -p prime-finder 2>&1 | tail -3
    bench "O${opt}-PGO" "target/release/prime-finder"
done

echo ""
echo "=== 2b. PGO + LTO=thin: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    echo "--- PGO+LTO O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-lto"
    RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTFLAGS="$(PGENL $opt)" \
        cargo "+$NIGHTLY" build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTFLAGS="$(PUSEL $opt)" \
        cargo "+$NIGHTLY" build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-PGO-LTO" "target/release/prime-finder"
done

# ======================================================================
echo ""
echo "=== 3. #[optimize(speed)] attribute: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" cargo "+$NIGHTLY" build --release \
        -p prime-finder --features optimize_speed 2>&1 | tail -3
    bench "O${opt}-attrspeed" "target/release/prime-finder"
done

echo ""
echo "=== 3b. #[optimize(speed)] + LTO=thin: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        cargo "+$NIGHTLY" build --release \
        -p prime-finder --features optimize_speed $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-attrspeed-LTO" "target/release/prime-finder"
done

echo ""
echo "Done. Results in $RESULTS"
