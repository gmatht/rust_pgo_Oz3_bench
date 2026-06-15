use clap::Parser;

fn compute_ips(iterations: u64, duration_secs: u64) {
    use num_bigint::BigInt;
    use num_rational::BigRational;
    let ips = BigRational::new(
        BigInt::from(iterations),
        BigInt::from(duration_secs),
    );
    eprintln!("{}", ips);
}

fn main() {
    let args = Args::parse();
    let (prime_count, iterations, elapsed_ns) = prime_lib::count_primes(args.duration);
    compute_ips(iterations, args.duration);
    println!("{} {} {}", prime_count, iterations, elapsed_ns);
}

#[derive(Parser)]
#[command(name = "prime-finder-split")]
struct Args {
    #[arg(default_value_t = 5, help = "Run duration in seconds")]
    duration: u64,
}
