#!/usr/bin/env python3

import argparse
import glob
import statistics
import sys
from pathlib import Path

try:
    import matplotlib.pyplot as plt
    import matplotlib.gridspec as gridspec
except ImportError:
    plt = None
    gridspec = None


####################################################################################################
### PARSING
####################################################################################################
def load_latencies(logs_dir: str) -> list[float]:
    """
    Varre todos os arquivos logs/vm_*.log e coleta valores de linhas
    no formato '[DEBUG] :: <número>' ou '[DEBUG] <número>'.
    """
    pattern = str(Path(logs_dir) / "vm_*.log")
    files = sorted(glob.glob(pattern))

    if not files:
        print(f"[ERRO] Nenhum arquivo encontrado em: {pattern}", file=sys.stderr)
        sys.exit(1)

    latencies: list[float] = []
    total_lines = 0

    for filepath in files:
        with open(filepath) as f:
            for lineno, raw in enumerate(f, start=1):
                line = raw.strip()
                if not line.startswith("[DEBUG]"):
                    continue
                total_lines += 1
                parts = line.split("::", 1) if "::" in line else line.split(None, 1)
                if len(parts) < 2:
                    print(f"[AVISO] {filepath}:{lineno} — linha [DEBUG] sem valor: {raw!r}")
                    continue
                try:
                    val = float(parts[1].strip())
                    latencies.append(val)
                except ValueError:
                    print(f"[AVISO] {filepath}:{lineno} — valor inválido: {parts[1]!r}")

    print(f"[INFO] {len(files)} arquivo(s) lido(s), {total_lines} linha(s) [DEBUG] encontrada(s), "
          f"{len(latencies)} amostra(s) válida(s).")

    if not latencies:
        print("[ERRO] Nenhuma amostra válida encontrada nos logs.", file=sys.stderr)
        sys.exit(1)

    return latencies


####################################################################################################
### STATS
####################################################################################################

def percentile(data: list[float], p: float) -> float:
    """Percentil por interpolação linear (compatível com numpy.percentile)."""
    xs = sorted(data)
    n = len(xs)
    if n == 1:
        return xs[0]
    k = (n - 1) * p / 100.0
    lo, hi = int(k), min(int(k) + 1, n - 1)
    return xs[lo] + (xs[hi] - xs[lo]) * (k - lo)


def compute_stats(latencies: list[float]) -> dict:
    n = len(latencies)
    mean = statistics.mean(latencies)
    median = statistics.median(latencies)
    stdev = statistics.stdev(latencies) if n > 1 else 0.0
    variance = stdev ** 2
    minimum = min(latencies)
    maximum = max(latencies)
    p25 = percentile(latencies, 25)
    p75 = percentile(latencies, 75)
    p90 = percentile(latencies, 90)
    p95 = percentile(latencies, 95)

    # Trimmed mean (descarta os 10% extremos se n >= 10)
    if n >= 10:
        xs = sorted(latencies)
        cut = max(1, int(n * 0.10))
        trimmed_data = xs[cut:-cut]
        trimmed_mean = statistics.mean(trimmed_data) if trimmed_data else mean
    else:
        trimmed_mean = mean

    return dict(
        n=n,
        mean=mean,
        trimmed_mean=trimmed_mean,
        median=median,
        stdev=stdev,
        variance=variance,
        minimum=minimum,
        maximum=maximum,
        p25=p25,
        p75=p75,
        p90=p90,
        p95=p95,
    )


def print_stats(s: dict) -> None:
    sep = "=" * 52
    print(sep)
    print("  Análise de Latência (Round-Trip Time)")
    print(sep)
    print(f"  Amostras (n)             : {s['n']}")
    print(f"  Média Geral              : {s['mean']:.2f} µs")
    print(f"  Média Trimmed (10%)      : {s['trimmed_mean']:.2f} µs")
    print(f"  Mediana (p50)            : {s['median']:.2f} µs")
    print(f"  Percentil 25 (p25)       : {s['p25']:.2f} µs")
    print(f"  Percentil 75 (p75)       : {s['p75']:.2f} µs")
    print(f"  Percentil 95 (p95)       : {s['p95']:.2f} µs")
    print(f"  Mínimo                   : {s['minimum']:.2f} µs")
    print(f"  Máximo                   : {s['maximum']:.2f} µs")
    print(f"  Desvio Padrão (s)        : {s['stdev']:.2f} µs")
    print(sep)


####################################################################################################
### PLOTS
####################################################################################################

def save_boxplot(latencies: list[float], s: dict, out_path: str) -> None:
    if plt is None:
        print("[AVISO] matplotlib não instalado; geração do boxplot ignorada.")
        return

    fig, ax = plt.subplots(figsize=(6, 7), constrained_layout=True)
    fig.suptitle("Latência RTT", fontsize=14, fontweight="bold")

    ax.boxplot(
        latencies,
        orientation="vertical",
        patch_artist=True,
        showfliers=True,
        medianprops=dict(color="#e63946", linewidth=2),
        boxprops=dict(facecolor="#457b9d", alpha=0.7),
        whiskerprops=dict(linestyle="--"),
    )
    ax.set_ylabel("RTT (µs)")
    ax.set_xticks([])
    ax.grid(axis="y", linestyle="--", alpha=0.5)

    for label, val, color in [
        ("mediana", s["median"], "#e63946"),
        ("média",  s["mean"],   "#f4a261"),
    ]:
        ax.axhline(val, color=color, linestyle=":", linewidth=1, alpha=0.8)
        ax.text(1.15, val, f"{label}={val:.0f}", va="center", fontsize=8,
                color=color, transform=ax.get_yaxis_transform())

    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"[V] Boxplot salvo em: {out_path}")
    plt.close(fig)


def save_histogram(latencies: list[float], s: dict, out_path: str) -> None:
    if plt is None:
        print("[AVISO] matplotlib não instalado; geração do histograma ignorada.")
        return

    fig, ax = plt.subplots(figsize=(8, 5), constrained_layout=True)
    fig.suptitle("Latência RTT", fontsize=14, fontweight="bold")

    n_bins = max(10, min(50, len(latencies) // 5))
    ax.hist(latencies, bins=n_bins, color="#457b9d", alpha=0.75, edgecolor="white")
    ax.axvline(s["mean"],   color="#f4a261", linestyle="--", linewidth=1.5,
               label=f"Média ({s['mean']:.0f} µs)")
    ax.axvline(s["median"], color="#e63946", linestyle="-.", linewidth=1.5,
               label=f"Mediana ({s['median']:.0f} µs)")
    ax.axvline(s["p25"],    color="#2a9d8f", linestyle=":",  linewidth=1.2,
               label=f"p25 ({s['p25']:.0f} µs)")
    ax.axvline(s["p75"],    color="#2a9d8f", linestyle=":",  linewidth=1.2,
               label=f"p75 ({s['p75']:.0f} µs)")
    ax.set_xlabel("RTT (µs)")
    ax.set_ylabel("Frequência")
    ax.legend(fontsize=8)
    ax.grid(linestyle="--", alpha=0.4)

    summary = (
        f"n={s['n']}\n"
        f"σ={s['stdev']:.1f} µs\n"
        f"σ²={s['variance']:.0f} µs²\n"
        f"min={s['minimum']:.0f} µs\n"
        f"max={s['maximum']:.0f} µs"
    )
    ax.text(0.97, 0.97, summary, transform=ax.transAxes,
            fontsize=8, va="top", ha="right",
            bbox=dict(boxstyle="round,pad=0.4", facecolor="white", alpha=0.8))

    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"[V] Histograma salvo em: {out_path}")
    plt.close(fig)


####################################################################################################
### main
####################################################################################################
def main() -> None:
    parser = argparse.ArgumentParser(
        description="Coleta latências de logs/vm_*.log e gera estatísticas + gráficos."
    )
    parser.add_argument(
        "--logs-dir", default="logs/",
        help="Diretório contendo os arquivos vm_*.log (padrão: logs/)"
    )
    parser.add_argument(
        "--out-dir", default="doc/",
        help="Diretório de saída para os gráficos (padrão: doc/)"
    )
    args = parser.parse_args()

    latencies = load_latencies(args.logs_dir)
    s = compute_stats(latencies)
    print_stats(s)

    out = Path(args.out_dir)
    save_boxplot(latencies, s, str(out / "latency_boxplot.png"))
    #save_histogram(latencies, s, str(out / "latency_histogram.png"))


if __name__ == "__main__":
    main()
