use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Instant;

pub static ITERATIONS: AtomicU64 = AtomicU64::new(0);

fn reset_iterations() {
    ITERATIONS.store(0, Ordering::Relaxed);
}

fn get_iterations() -> u64 {
    ITERATIONS.load(Ordering::Relaxed)
}

pub fn is_prime(n: u64) -> bool {
    if n < 2 {
        return false;
    }
    if n == 2 {
        return true;
    }
    if n % 2 == 0 {
        return false;
    }
    let mut i = 3u64;
    while i * i <= n {
        ITERATIONS.fetch_add(1, Ordering::Relaxed);
        if n % i == 0 {
            return false;
        }
        i += 2;
    }
    true
}

pub fn count_primes(duration_secs: u64) -> (u64, u64, u128) {
    reset_iterations();
    let start = Instant::now();
    let mut prime_count = 0u64;
    let mut n = 2u64;
    let limit = std::time::Duration::from_secs(duration_secs);

    while start.elapsed() < limit {
        if is_prime(n) {
            prime_count += 1;
        }
        n += 1;
    }

    let elapsed_ns = start.elapsed().as_nanos();
    let iterations = get_iterations();
    (prime_count, iterations, elapsed_ns)
}
