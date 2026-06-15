#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

RESULTS="results.csv"

if [ ! -f "$RESULTS" ]; then
    echo "No results found. Running bench.sh first..."
    bash bench.sh
    echo ""
fi

echo "======================================================================"
echo "              Prime Finder Benchmark Results"
echo "======================================================================"
echo ""
echo "Legend:"
echo "  O*            - baseline at given opt-level"
echo "  O*-LTO        - baseline + LTO=thin"
echo "  O*-PGO        - with Profile-Guided Optimization"
echo "  O*-PGO-LTO    - PGO + LTO=thin"
echo "  O*-attrspeed  - with #[optimize(speed)] on is_prime"
echo "  O*-attrspeed-LTO - attrspeed + LTO=thin"
echo "  O*-split      - is_prime in separate library crate"
echo "  O*-split-LTO  - split + LTO=thin"
echo "  Ox-bin-Oy-lib  - bin at Ox, lib at Oy"
echo "  *-LTO suffix  - with LTO=thin"
echo ""

printf "%-30s %10s %14s %8s %10s\n" "Configuration" "Bin Size" "Iterations" "Primes" "Time (ms)"
printf "%-30s %10s %14s %8s %10s\n" "------------------------------" "----------" "--------------" "-------" "----------"

awk -F',' 'NR>1 {
    time_ms = $5 / 1000000.0
    printf "%-30s %10d %14d %8d %10.2f\n", $1, $2, $3, $4, time_ms
}' "$RESULTS"

echo ""
echo "======================================================================"
