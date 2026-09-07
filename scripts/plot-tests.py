#!/usr/bin/env python3

import glob
import statistics
import sys
from pathlib import Path


####################################################################################################
### PARSING
####################################################################################################
def load_latencies_by_phase(logs_dir: str) -> tuple[list[float], list[float]]:
    pattern = str(Path(logs_dir) / "vm_*.log")
    files = sorted(glob.glob(pattern))

    if not files:
        print(f"[ERRO] Nenhum arquivo encontrado em: {pattern}", file=sys.stderr)
        sys.exit(1)

    drain: list[float] = []
    nodrain: list[float] = []

    for filepath in files:
        with open(filepath) as f:
            for lineno, raw in enumerate(f, start=1):
                line = raw.strip()

                if line.startswith("[DEBUG_NODRAIN]"):
                    tag = "nodrain"
                elif line.startswith("[DEBUG]"):
                    tag = "drain"
                else:
                    continue

                parts = line.split("::", 1) if "::" in line else line.split(None, 1)
                if len(parts) < 2:
                    print(f"[AVISO] {filepath}:{lineno} — sem valor: {raw!r}")
                    continue
                try:
                    val = float(parts[1].strip())
                    if tag == "drain":
                        drain.append(val)
                    else:
                        nodrain.append(val)
                except ValueError:
                    print(f"[AVISO] {filepath}:{lineno} — valor inválido: {parts[1]!r}")

    print(f"[INFO] {len(files)} arquivo(s) lido(s).")
    print(f"[INFO] Fase 1 (COM drenagem)  : {len(drain)} amostra(s)")
    print(f"[INFO] Fase 2 (SEM drenagem)  : {len(nodrain)} amostra(s)")
    return drain, nodrain


####################################################################################################
### STATS
####################################################################################################
def percentile(data: list[float], p: float) -> float:
    xs = sorted(data)
    n = len(xs)
    if n == 1:
        return xs[0]
    k = (n - 1) * p / 100.0
    lo, hi = int(k), min(int(k) + 1, n - 1)
    return xs[lo] + (xs[hi] - xs[lo]) * (k - lo)


def compute_stats(latencies: list[float]) -> dict:
    if not latencies:
        return {}
    n = len(latencies)
    mean   = statistics.mean(latencies)
    median = statistics.median(latencies)
    stdev  = statistics.stdev(latencies) if n > 1 else 0.0
    return dict(n=n, mean=mean, median=median, stdev=stdev,
                minimum=min(latencies), maximum=max(latencies),
                p25=percentile(latencies, 25), p75=percentile(latencies, 75),
                p95=percentile(latencies, 95))


def print_stats(label: str, s: dict) -> None:
    if not s:
        print(f"  [{label}] Nenhuma amostra coletada.")
        return
    sep = "=" * 56
    print(sep)
    print(f"  {label}")
    print(sep)
    print(f"  Amostras (n)         : {s['n']}")
    print(f"  Média                : {s['mean']:.2f} µs")
    print(f"  Mediana (p50)        : {s['median']:.2f} µs")
    print(f"  Percentil 25 (p25)   : {s['p25']:.2f} µs")
    print(f"  Percentil 75 (p75)   : {s['p75']:.2f} µs")
    print(f"  Percentil 95 (p95)   : {s['p95']:.2f} µs")
    print(f"  Mínimo               : {s['minimum']:.2f} µs")
    print(f"  Máximo               : {s['maximum']:.2f} µs")
    print(f"  Desvio Padrão (s)    : {s['stdev']:.2f} µs")
    print(sep)


####################################################################################################
### MAIN
####################################################################################################
def main() -> None:
    import argparse
    parser = argparse.ArgumentParser(
        description="Gera estatisticas de latência: drain vs. no-drain."
    )
    parser.add_argument("--logs-dir", default="logs/",
                        help="Diretório com vm_*.log (padrão: logs/)")
    args = parser.parse_args()

    drain, nodrain = load_latencies_by_phase(args.logs_dir)

    s_drain   = compute_stats(drain)
    s_nodrain = compute_stats(nodrain)

    print_stats("FASE 1 — COM Drenagem (resultado correto)", s_drain)
    print_stats("FASE 2 — SEM Drenagem (bug intencional)",   s_nodrain)


if __name__ == "__main__":
    main()
