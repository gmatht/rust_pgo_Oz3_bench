#!/usr/bin/env bash
set -xeuo pipefail

cd "$(dirname "$0")"

NIGHTLY=""
RUSTC_PGEN="/root/.rustup/toolchains/nightly-x86_64-unknown-linux-gnu/bin/rustc"
RUSTC_PUSE="/root/src/rust/build/host/stage1/bin/rustc"
export RUSTC_WRAPPER=
DURATION="3"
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
    cargo clean 2>/dev/null || true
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
    #RUSTC_WRAPPER="" cargo build --release -p prime-finder-split "${configs[@]}" 2>&1 | tail -3
    bench "$label" "target/release/prime-finder-split"
}


# ======================================================================
#
PGSO="-C pgo-cold-func-opt=optsize"
PGSO="-C pgo-cold-func-opt=optsize"
PGSO_FORCE="-C pgo-cold-func-opt=minsize"
PGSO_FORCE="-C pgo-cold-func-opt=minsize"
echo ""
echo "=== 2f. PGO + LTO + PGSO + force (minsize for cold funcs): Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    echo "--- PGO+LTO+PGSO-force O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-lto-pgso-force"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-${opt}-lto-pgso-force" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    ##RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="" \
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-${opt}-lto-pgso-force $PGSO_FORCE" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-PGO-LTO-pgso-force" "target/release/prime-finder"
done

echo ""
echo "=== 2c. PGO + PGSO (optsize for cold funcs): Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    echo "--- PGO+PGSO O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-pgso"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-${opt}-pgso" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-${opt}-pgso $PGSO" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    bench "O${opt}-PGO-pgso" "target/release/prime-finder"
done

echo ""
echo "=== 2d. PGO + PGSO + force (more aggressive size opt, like minsize for cold funcs): Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    echo "--- PGO+PGSO-force O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-pgso-force"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-${opt}-pgso-force" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-${opt}-pgso-force $PGSO_FORCE" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    bench "O${opt}-PGO-pgso-force" "target/release/prime-finder"
done

echo ""
echo "=== 2e. PGO + LTO + PGSO: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    echo "--- PGO+LTO+PGSO O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-lto-pgso"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-${opt}-lto-pgso" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-${opt}-lto-pgso $PGSO" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-PGO-LTO-pgso" "target/release/prime-finder"
done

echo ""
echo "=== 2d. PGO + cold-func-opt=minsize: Oz, Os, O1, O2, O3 ==="
CFO_MINSIZE="-C llvm-args=-pgo-cold-func-opt=minsize"
for opt in z s 1 2 3; do
    echo "--- PGO+minsize O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-minsize"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-${opt}-minsize" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-${opt}-minsize $CFO_MINSIZE" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    bench "O${opt}-PGO-minsize" "target/release/prime-finder"
done



# ======================================================================
echo ""
echo "=== 5p. PGO Cross-opt split + LTO=thin: bin Oz/s/1/2, lib O2/O3 ==="
for bin_opt in z s 1 2; do
    for lib_opt in 2 3; do
        profdir="/tmp/pgo-${bin_opt}-${lib_opt}-lto"
        tdir="/tmp/target-pgo-${bin_opt}-${lib_opt}"
        rm -rf "$profdir" "$tdir"
        echo "--- PGO ${bin_opt}-bin-O${lib_opt}-lib-LTO ---"
        #RUSTC_WRAPPER="" \
            RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=$profdir" \
            cargo build --release -p prime-finder-split \
            --target-dir "$tdir" \
            --config "profile.release.opt-level=$(toml_opt "$bin_opt")" \
            --config "profile.release.package.\"prime-lib\".opt-level=$(toml_opt "$lib_opt")" \
            --config 'profile.release.lto="thin"' 2>&1 | tail -3
        "$tdir/release/prime-finder-split" "$DURATION" >/dev/null 2>&1
        #RUSTC_WRAPPER="" \
            RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=$profdir" \
            cargo build --release -p prime-finder-split \
            --target-dir "$tdir" \
            --config "profile.release.opt-level=$(toml_opt "$bin_opt")" \
            --config "profile.release.package.\"prime-lib\".opt-level=$(toml_opt "$lib_opt")" \
            --config 'profile.release.lto="thin"' 2>&1 | tail -3
        bench "O${bin_opt}-bin-O${lib_opt}-lib-PGO-LTO" "$tdir/release/prime-finder-split"
    done
done
#exit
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
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" cargo build --release \
        -p prime-finder-split 2>&1 | tail -3
    bench "O${opt}-split" "target/release/prime-finder-split"
done

echo ""
echo "=== 4b. Split lib + LTO=thin: O2, O3 ==="
for opt in 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        cargo build --release \
        -p prime-finder-split $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-split-LTO" "target/release/prime-finder-split"
done


# ======================================================================
echo "=== 1. Baseline: Oz, Os, O1, O2, O3 ==="
clean_all
for opt in z s 1 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" cargo build --release -p prime-finder 2>&1 | tail -3
    bench "O${opt}" "target/release/prime-finder"
done

echo ""
echo "=== 1b. Baseline + LTO=thin: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-LTO" "target/release/prime-finder"
done

# ======================================================================
echo ""
echo "=== 2. PGO: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    echo "--- PGO O${opt} ---"
    rm -rf "/tmp/pgo-${opt}"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
RUSTC=$RUSTC_PGEN RUSTFLAGS="$(PGEN $opt)" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
RUSTC=$RUSTC_PUSE RUSTFLAGS="$(PUSE $opt)" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    bench "O${opt}-PGO" "target/release/prime-finder"
done

echo ""
echo "=== 2b. PGO + LTO=thin: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    echo "--- PGO+LTO O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-lto"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
RUSTC=$RUSTC_PGEN RUSTFLAGS="$(PGENL $opt)" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
RUSTC=$RUSTC_PUSE RUSTFLAGS="$(PUSEL $opt)" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-PGO-LTO" "target/release/prime-finder"
done


# ======================================================================
echo ""
echo "=== 2c. PGO + PGSO (optsize for cold funcs): Oz, Os, O1, O2, O3 ==="
PGSO="-C pgo-cold-func-opt=optsize"
for opt in z s 1 2 3; do
    echo "--- PGO+PGSO O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-pgso"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-${opt}-pgso" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-${opt}-pgso $PGSO" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    bench "O${opt}-PGO-pgso" "target/release/prime-finder"
done

echo ""
echo "=== 2d. PGO + PGSO + force (minsize for cold funcs): Oz, Os, O1, O2, O3 ==="
PGSO_FORCE="-C pgo-cold-func-opt=minsize"
for opt in z s 1 2 3; do
    echo "--- PGO+PGSO-force O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-pgso-force"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-${opt}-pgso-force" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-${opt}-pgso-force $PGSO_FORCE" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    bench "O${opt}-PGO-pgso-force" "target/release/prime-finder"
done

echo ""
echo "=== 2e. PGO + LTO + PGSO: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    echo "--- PGO+LTO+PGSO O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-lto-pgso"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-${opt}-lto-pgso" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-${opt}-lto-pgso $PGSO" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-PGO-LTO-pgso" "target/release/prime-finder"
done

echo ""
echo "=== 2f. PGO + LTO + PGSO-lwss-force (best perf variant): Oz, Os, O1, O2, O3 ==="
PGSO_LWSS_FORCE="-C pgo-cold-func-opt=minsize"
for opt in z s 1 2 3; do
    echo "--- PGO+LTO+PGSO-lwss-force O${opt} ---"
    rm -rf "/tmp/pgo-${opt}-lto-pgso-lwss-f"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-${opt}-lto-pgso-lwss-f" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-${opt}-lto-pgso-lwss-f $PGSO_LWSS_FORCE" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-PGO-LTO-pgso-lwss-f" "target/release/prime-finder"
done

# ======================================================================
echo ""
echo "=== 2g. Cross-opt PGSO: profile at O3, use at O3/O2/Os/Oz + PGSO ==="
for use_opt in 3 2 s z; do
    echo "--- Cross-PGSO O3→O${use_opt} ---"
    rm -rf "/tmp/pgo-cross-O3-to-O${use_opt}"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="3" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-cross-O3-to-O${use_opt}" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$use_opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-cross-O3-to-O${use_opt} -C pgo-cold-func-opt=optsize" \
        cargo build --release -p prime-finder 2>&1 | tail -3
    bench "O3-prof-O${use_opt}-PGO-pgso" "target/release/prime-finder"
done

echo ""
echo "=== 2h. Cross-opt PGSO + LTO: profile at O3, use at O3/O2/Os/Oz + PGSO + LTO ==="
for use_opt in 3 2 s z; do
    echo "--- Cross-PGSO+LTO O3→O${use_opt} ---"
    rm -rf "/tmp/pgo-cross-lto-O3-to-O${use_opt}"
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="3" \
        RUSTC=$RUSTC_PGEN RUSTFLAGS="-C profile-generate=/tmp/pgo-cross-lto-O3-to-O${use_opt}" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    ./target/release/prime-finder "$DURATION" >/dev/null 2>&1
    #RUSTC_WRAPPER="" CARGO_PROFILE_RELEASE_OPT_LEVEL="$use_opt" \
        RUSTC=$RUSTC_PUSE RUSTFLAGS="-C profile-use=/tmp/pgo-cross-lto-O3-to-O${use_opt} -C pgo-cold-func-opt=optsize" \
        cargo build --release -p prime-finder $LTO_ARG 2>&1 | tail -3
    bench "O3-prof-O${use_opt}-PGO-LTO-pgso" "target/release/prime-finder"
done

# ======================================================================
echo ""
echo "=== 3. #[optimize(speed)] attribute: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" cargo build --release \
        -p prime-finder --features optimize_speed 2>&1 | tail -3
    bench "O${opt}-attrspeed" "target/release/prime-finder"
done

echo ""
echo "=== 3b. #[optimize(speed)] + LTO=thin: Oz, Os, O1, O2, O3 ==="
for opt in z s 1 2 3; do
    CARGO_PROFILE_RELEASE_OPT_LEVEL="$opt" \
        cargo build --release \
        -p prime-finder --features optimize_speed $LTO_ARG 2>&1 | tail -3
    bench "O${opt}-attrspeed-LTO" "target/release/prime-finder"
done

echo ""
echo "Done. Results in $RESULTS"
