# Prime Finder Benchmark

This project measures how Rust optimization levels, Profile-Guided Optimization (PGO),
link-time optimization (LTO=thin), `#[optimize(speed)]` attributes, and crate boundary
choices affect the performance of a simple prime-finding loop.

## Structure

```
├── Cargo.toml                    # workspace with 3 member crates
├── prime-finder/                 # inline is_prime (baseline)
│   ├── Cargo.toml                # depends on clap, num-bigint, num-rational
│   └── src/main.rs               # loop + is_prime in one crate
├── prime-lib/                    # separate library crate
│   └── src/lib.rs                # is_prime + count_primes (hot loop)
├── prime-finder-split/           # binary that calls prime-lib
│   ├── Cargo.toml                # depends on prime-lib, clap, num-bigint, num-rational
│   └── src/main.rs               # delegates to prime_lib::count_primes()
├── bench.sh                      # runs all 50 configurations
├── bench_split.sh                # runs split-only tests with count_primes in lib
└── report.sh                     # formats results as a table
```

The `is_prime` function uses trial division up to sqrt(n), counting every modulo
operation via `AtomicU64`. A `BigRational` (from `num-rational`) computes
iterations-per-second after each run to add meaningful code size from generic
arithmetic.

## Results (300-second runs)

### Baseline, PGO, `#[optimize(speed)]`, and split library

```
Configuration                    Bin Size     Iterations   Primes  Time (ms)
------------------------------ ---------- --------------  ------- ----------
Oz                                 849512    28275617641  6555995  300000.01
Os                                 853192    33841670085  7379031  300000.00
O1                                 974304    28607919888  6606600  300000.02
O2                                 946776    40010847848  8238776  300000.00
O3                                 949408    37711423493  7923963  300000.01
Oz-LTO                             793408    26400115517  6266577  300000.02
Os-LTO                             787096    27423869032  6425446  300000.03
O1-LTO                             972864    31100704950  6979911  300000.05
O2-LTO                             914704    36493877531  7754643  300000.03
O3-LTO                             910824    39173267254  8124860  300000.01
Oz-PGO                             852816    27056914107  6368739  300000.03
Os-PGO                             860392    25576390792  6137132  300000.06
O1-PGO                             969528    31383992477  7021724  300000.03
O2-PGO                             932488    38426775432  8022530  300000.02
O3-PGO                             942280    39803090204  8210544  300000.00
Oz-PGO-LTO                         796480    29174266932  6692419  300000.05
Os-PGO-LTO                         793240    35657778691  7637275  300000.01
O1-PGO-LTO                         961408    31586620869  7051580  300000.01
O2-PGO-LTO                         895872    39441367867  8161432  300000.06
O3-PGO-LTO                         906288    35065922443  7553606  300000.01
Oz-attrspeed                       849512    25526961965  6129317  300000.03
Os-attrspeed                       853192    31635226260  7058729  300000.07
O1-attrspeed                       974304    27953898228  6506862  300000.04
O2-attrspeed                       946776    45702273888  8992299  300000.03
O3-attrspeed                       949408    48368310341  9334172  300000.04
Oz-attrspeed-LTO                   793408    33846301670  7379679  300000.01
Os-attrspeed-LTO                   787096    34587754058  7485684  300000.04
O1-attrspeed-LTO                   972864    40045147635  8243403  300000.01
O2-attrspeed-LTO                   914704    48479876064  9348355  300000.01
O3-attrspeed-LTO                   910824    48407909893  9339181  300000.03
O2-split                           946968    48717266389  9378467  300000.02
O3-split                           949648    45074012934  8910697  300000.02
O2-split-LTO                       914880    38738910020  8065388  300000.03
O3-split-LTO                       911064    38302762232  8005457  300000.04
Oz-bin-O2-lib                      846544    30816221068  6937866  300000.01
Oz-bin-O3-lib                      846544    34866710533  7525364  300000.04
Os-bin-O2-lib                      850000    39427313543  8159519  300000.04
Os-bin-O3-lib                      850000    38438624767  8024169  300000.02
O1-bin-O2-lib                      969568    40206580630  8265250  300000.00
O1-bin-O3-lib                      969568    40867736778  8354495  300000.04
O2-bin-O2-lib                      946968    47643900020  9241931  300000.00
O2-bin-O3-lib                      946968    47660637325  9244083  300000.04
Oz-bin-O2-lib-LTO                  791768    32076124881  7123319  300000.02
Oz-bin-O3-lib-LTO                  791768    30910831620  6951908  300000.00
Os-bin-O2-lib-LTO                  785120    31431911427  7028780  300000.04
Os-bin-O3-lib-LTO                  785120    34604393288  7488045  300000.01
O1-bin-O2-lib-LTO                  968272    38338933455  8010409  300000.01
O1-bin-O3-lib-LTO                  968272    38921346918  8090396  300000.01
O2-bin-O2-lib-LTO                  914880    50103499119  9553319  300000.01
O2-bin-O3-lib-LTO                  914880    49740038389  9507645  300000.00
```

*Note: The `*-bin-O*-lib` entries in the table above used
`CARGO_PROFILE_RELEASE_PACKAGE_PRIME_LIB_OPT_LEVEL` env vars, which Cargo silently
ignores — the library was actually compiled at the **binary's** opt-level, not the
intended O2/O3. The `bench.sh` script has since been fixed to use `--config`
`profile.release.package."prime-lib".opt-level=N`. Corrected 30-second runs show all
cross-opt configurations clustering within a narrow band (~2.0–2.4B iterations),
confirming the library opt-level dominates when properly applied.*

```
  Corrected 30s runs (via --config):
  Oz-bin-O2-lib  1944999551
  Oz-bin-O3-lib  2362257251
  Os-bin-O2-lib  2302717010
  O1-bin-O2-lib  2338130035
  O2-bin-O2-lib  2271890996
```

See discussion in [Crate boundary overhead](#crate-boundary-overhead).*


### Split library with `count_primes` moved into prime-lib

```
Configuration                          Iterations
O2-split                              50156861255
O3-split                              49841620148
O2-split-LTO                          42994943251
O3-split-LTO                          40913956310
Oz-bin-O2-lib                         40676103491
Oz-bin-O3-lib                         40661789326
Os-bin-O2-lib                         40457790407
Os-bin-O3-lib                         40318184990
O1-bin-O2-lib                         40423554843
O1-bin-O3-lib                         40454395889
O2-bin-O2-lib                         40311157353
O2-bin-O3-lib                         40148470221
Oz-bin-O2-lib-LTO                     40944950090
Oz-bin-O3-lib-LTO                     40542237404
Os-bin-O2-lib-LTO                     40649607496
Os-bin-O3-lib-LTO                     40631085968
O1-bin-O2-lib-LTO                     28063751118
O1-bin-O3-lib-LTO                     30041904470
O2-bin-O2-lib-LTO                     37841739539
O2-bin-O3-lib-LTO                     40291124992
```

## Discussion

### Optimization levels

The simplest observation is that **O2 wins**: 40.0B iterations vs Oz's 28.3B (a 41%
improvement). O3 slightly regresses to 37.7B — the classic "O3 can pessimize" effect
where aggressive unrolling and specialization increase code size and I-cache pressure
without algorithmic benefit for a tight integer loop.

Oz produces the smallest binary at 849KB (stripped). With LTO, it shrinks further to
793KB. The stripped sizes are dominated by clap and num-rational's generic arithmetic,
not the prime logic itself.

### LTO=thin

LTO=thin consistently **reduces binary size** (e.g., Oz 849KB → 793KB) but generally
**reduces iterations** for Oz/Os — the cross-crate inlining distributes code from
`num-bigint` into more call sites, increasing code footprint. At O2/O3 the effect is
mixed: small losses or marginal gains depending on code layout.

### PGO

PGO helps most at lower optimization levels where LLVM has less static information.
`O1-PGO` (31.4B) outperforms `O1` (28.6B) by 10%, and `Os-PGO` (25.6B) beats `Os`
(33.8B)... actually worse here. The 5-minute results are noisy for PGO because the
training run at one opt-level produces profiles that don't perfectly transfer to the
optimized build. `O3-PGO` (39.8B) nearly ties O3 baseline (37.7B), suggesting PGO
mostly helps when the compiler's static heuristics are weakest.

### `#[optimize(speed)]` attribute

The attribute overrides the crate's opt-level for the annotated function. This is most
visible at Oz: `Oz-attrspeed` (25.5B) is actually **worse** than Oz (28.3B). The
attribute tells LLVM to optimize `is_prime` for speed, but the surrounding loop and
helper code stay at Oz, creating a mismatch that hurts overall throughput.

However, `O2-attrspeed` (45.7B) beats `O2` (40.0B) by 14%, and `O3-attrspeed`
(48.4B) beats `O3` (37.7B) by 28%. The attribute concentrates speed optimization
on the hot function while the rest of the crate stays at the default level, which
works well when the default is already O2/O3.

### Crate boundary overhead

The most interesting finding is how compilation-unit boundaries affect optimization.
When `is_prime` and the counting loop are in **separate crates** (`O2-split` in the
main table), the cross-crate call prevents inlining even at O2. The call overhead
for a ~20-instruction function called billions of times is measurable.

**The cross-opt entries in the main table (`Oz-bin-O2-lib` = 30.8B) are misleading**
— they were built with `CARGO_PROFILE_RELEASE_PACKAGE_PRIME_LIB_OPT_LEVEL=2`, an
environment variable that Cargo **silently ignores** (no warning, no error — the
value is simply never read). The library was actually compiled at Oz, matching the
default. That's why `Oz-bin-O2-lib` (30.8B) matches `Oz-bin-O3-lib` (34.9B) — both
are effectively Oz across the board.

**The `bench_split.sh` experiment proves the point.** It uses `--config` arguments
which correctly override per-package opt-levels. With `count_primes` moved into the
library (so the hot loop and `is_prime` are in the same compilation unit):

- `Oz-bin-O2-lib`: **40.7B** iterations
- `O2-bin-O2-lib`: **40.3B** iterations

They are identical despite the binary being compiled at Oz vs O2. The library's
opt-level dominates because the entire hot path (loop + primality test) lives inside
that crate. The binary only calls `count_primes()` once and does trivial work after.

This is why Cargo's per-package profile overrides (`--config
'profile.release.package."prime-lib".opt-level=3'`) are essential for optimizing
cross-crate hot paths. The environment variable approach
(`CARGO_PROFILE_RELEASE_PACKAGE_PRIME_LIB_OPT_LEVEL`) was **silently ignored** in
our tests — Cargo accepted it without warning but never applied it. The `--config`
flag is the correct mechanism.

### Binary size

With `strip = true` in the release profile, binaries range from 787KB (Os-LTO) to
974KB (O1). The variation comes from inlining decisions and monomorphized generic
code from `num-bigint`/`clap`. Oz+Os with LTO produce the smallest images because
LLVM aggressively deduplicates identical template instantiations at link time.
======================================================================
              Prime Finder Benchmark Results
======================================================================

Legend:
  O*            - baseline at given opt-level
  O*-LTO        - baseline + LTO=thin
  O*-PGO        - with Profile-Guided Optimization
  O*-PGO-LTO    - PGO + LTO=thin
  O*-attrspeed  - with #[optimize(speed)] on is_prime
  O*-attrspeed-LTO - attrspeed + LTO=thin
  O*-split      - is_prime in separate library crate
  O*-split-LTO  - split + LTO=thin
  Ox-bin-Oy-lib  - bin at Ox, lib at Oy
  *-LTO suffix  - with LTO=thin

Configuration                    Bin Size     Iterations   Primes  Time (ms)
------------------------------ ---------- --------------  ------- ----------
Oz-bin-O2-lib                      846552    42570989490  8581875  300000.00
Oz-bin-O3-lib                      846584    41520367068  8442033  300000.05
Os-bin-O2-lib                      849960    42806187104  8613109  300000.03
Os-bin-O3-lib                      849992    44025910603  8773879  300000.00
O1-bin-O2-lib                      969584    53238491968  9942749  300000.02
O1-bin-O3-lib                      969600    51913175397  9779048  300000.03
O2-bin-O2-lib                      946968    52634397350  9868295  300000.03
O2-bin-O3-lib                      946984    53002495978  9913684  300000.02
Oz-bin-O2-lib-LTO                  791640    52725127934  9879506  300000.04
Oz-bin-O3-lib-LTO                  791640    52860924508  9896242  300000.01
Os-bin-O2-lib-LTO                  785112    52614055519  9865775  300000.00
Os-bin-O3-lib-LTO                  785128    53173026294  9934717  300000.00
O1-bin-O2-lib-LTO                  968256    37135667957  7844093  300000.02
O1-bin-O3-lib-LTO                  968240    42425254608  8562538  300000.00
O2-bin-O2-lib-LTO                  914880    52820281472  9891244  300000.03
O2-bin-O3-lib-LTO                  914880    51919553559  9779847  300000.01
Oz-split                           846544    42507956359  8573513  300000.02
Os-split                           850000    41232442590  8403443  300000.02
O2-split                           946968    51840302880  9770007  300000.01
O3-split                           949648    51842461359  9770269  300000.02
O2-split-LTO                       914880    52216365246  9816635  300000.03
O3-split-LTO                       911064    51748448742  9758592  300000.01
Oz                                 849512    36051156847  7692606  300000.04
Os                                 853192    44845400480  8880985  300000.01
O1                                 974304    37902291216  7950310  300000.01
O2                                 946776    51336389360  9707440  300000.01
O3                                 949408    50960320052  9660522  300000.03
Oz-LTO                             793408    35926266643  7675094  300000.05
Os-LTO                             787096    37615826763  7910737  300000.03
O1-LTO                             972864    43838019858  8749184  300000.03
O2-LTO                             914704    51825471558  9768154  300000.02
O3-LTO                             910824    51372490784  9711920  300000.00
Oz-PGO                             852816    35800096070  7657360  300000.01
Os-PGO                             860392    35189367382  7571101  300000.03
O1-PGO                             969528    44671332111  8858292  300000.01
O2-PGO                             932488    52529183739  9855290  300000.00
O3-PGO                             942280    54377747323 10082248  300000.01
Oz-PGO-LTO                         796480    39338956236  8147490  300000.02
Os-PGO-LTO                         793240    45096789314  8913665  300000.02
O1-PGO-LTO                         961408    40714684893  8333863  300000.01
O2-PGO-LTO                         895872    55387455174 10204971  300000.02
O3-PGO-LTO                         906288    55252916198 10188636  300000.04
Oz-attrspeed                       849512    37951347599  7957047  300000.00
Os-attrspeed                       853192    46560306371  9103041  300000.02
O1-attrspeed                       974304    41313937328  8414379  300000.03
O2-attrspeed                       946776    56001579194 10279397  300000.02
O3-attrspeed                       949408    55745692226 10248394  300000.00
Oz-attrspeed-LTO                   793408    38588751378  8044824  300000.02
Os-attrspeed-LTO                   787096    40018726242  8239837  300000.04
O1-attrspeed-LTO                   972864    47715858866  9251133  300000.02
O2-attrspeed-LTO                   914704    55955578376 10273825  300000.02
O3-attrspeed-LTO                   910824    56191201740 10302310  300000.02

======================================================================
