"""Measure latency and wire bytes for read-only public endpoints."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from math import ceil
from statistics import median
from time import perf_counter

import httpx


PUBLIC_PATHS = (
    "/",
    "/chapters/?act=bns",
    "/sections/?act=bns&page_size=100",
    "/sections/?act=bns&search=murder&page_size=100",
    "/sections/42/language/te?act=bns",
)


def run(base_url: str, samples: int, concurrency: int) -> None:
    with (
        httpx.Client(base_url=base_url, timeout=30, headers={"Accept-Encoding": "gzip"}) as client,
        ThreadPoolExecutor(max_workers=concurrency) as executor,
    ):
        def measure(path: str) -> tuple[float, int]:
            start = perf_counter()
            with client.stream("GET", path) as response:
                response.raise_for_status()
                size = sum(len(chunk) for chunk in response.iter_raw())
            return (perf_counter() - start) * 1000, size

        first_ms, _ = measure("/")
        print(f"First GET /: {first_ms:.1f} ms")
        for path in PUBLIC_PATHS:
            measure(path)
            results = list(executor.map(measure, [path] * samples))
            durations = sorted(duration for duration, _ in results)
            p95 = durations[ceil(len(durations) * 0.95) - 1]
            size = median(size for _, size in results)
            print(f"{path} | p50 {median(durations):.1f} ms | p95 {p95:.1f} ms | {size:.0f} bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base_url")
    parser.add_argument("--samples", type=int, default=40)
    parser.add_argument("--concurrency", type=int, default=4)
    args = parser.parse_args()
    if args.samples < 1 or args.concurrency < 1:
        parser.error("samples and concurrency must be positive")
    run(args.base_url, args.samples, args.concurrency)
