use goblin_sim::domain::benchmark::{Arena, Stats};
use std::{hint::black_box, time::Instant};

fn run(n: usize, m: usize, dense: bool, steps: usize) {
    let mut arena = Arena::new(n, m, dense);
    let mut warm = Stats::default();
    for _ in 0..300 {
        arena.step(&mut warm);
    }
    let mut stats = Stats::default();
    let mut samples = Vec::with_capacity(steps);
    for _ in 0..steps {
        let start = Instant::now();
        black_box(&mut arena).step(black_box(&mut stats));
        samples.push(start.elapsed().as_secs_f64() * 1000.);
    }
    samples.sort_unstable_by(f64::total_cmp);
    let p = |q: usize| samples[(steps * q).div_ceil(100) - 1];
    let missed = samples.iter().filter(|&&ms| ms > 1000. / 60.).count();
    println!(
        "{n}/{m} dense={dense} p50={:.3} p95={:.3} p99={:.3} ms >16.67ms={missed}/{steps} {stats:?}",
        p(50),
        p(95),
        p(99)
    );
}
fn main() {
    let args: Vec<_> = std::env::args().skip(1).collect();
    if args.is_empty() {
        for (n, m, dense) in [
            (200, 500, false),
            (1000, 3000, false),
            (1000, 3000, true),
            (5000, 10000, true),
        ] {
            run(n, m, dense, 1200);
        }
    } else if let [n, m, mode, steps] = args.as_slice()
        && let (Ok(n), Ok(m), Ok(steps)) = (n.parse(), m.parse(), steps.parse())
        && steps > 0
        && matches!(mode.as_str(), "dense" | "normal")
    {
        run(n, m, mode == "dense", steps);
    } else {
        eprintln!("Usage: goblin-sim [enemies shots normal|dense steps]");
        std::process::exit(2);
    }
}
