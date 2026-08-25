#!/usr/bin/env python3
"""
plot_latency.py — Análise de Latência (RTT) — reliable-critical-autonomous-systems
====================================================================================
Completamente desacoplado do código Ada.

Lê:  logs/latencia.log  (um valor inteiro em µs por linha, gerado automaticamente
                          a cada execução do programa Ada)

Calcula:
  - média, mediana, desvio padrão (s), variância (s²)
  - mínimo, máximo
  - percentis p_25 e p_75

Salva: doc/latency_plot.png  (figura com boxplot + histograma)

Uso:
  python3 plot_latency.py [--log logs/latencia.log] [--out doc/latency_plot.png]
"""

import argparse
import math
import os
import statistics
import sys
from pathlib import Path

import matplotlib.pyplot as plt
import matplotlib.gridspec as gridspec


# ──────────────────────────────────────────────────────────────────────────────
# Helpers
# ──────────────────────────────────────────────────────────────────────────────

def load_latencies(path: str) -> list[float]:
    """Lê o arquivo de log e retorna lista de latências em µs."""
    latencies: list[float] = []
    p = Path(path)
    if not p.exists():
        print(f"[ERRO] Arquivo não encontrado: {path}", file=sys.stderr)
        sys.exit(1)

    with p.open() as f:
        for lineno, raw in enumerate(f, start=1):
            line = raw.strip()
            if not line:
                continue
            try:
                latencies.append(float(line))
            except ValueError:
                print(f"[AVISO] Linha {lineno} ignorada (valor inválido): {raw!r}")

    if not latencies:
        print("[ERRO] Nenhuma amostra válida encontrada no log.", file=sys.stderr)
        sys.exit(1)

    return latencies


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

    return dict(
        n=n,
        mean=mean,
        median=median,
        stdev=stdev,
        variance=variance,
        minimum=minimum,
        maximum=maximum,
        p25=p25,
        p75=p75,
    )


def print_stats(s: dict) -> None:
    sep = "=" * 52
    print(sep)
    print("  Análise de Latência (Round-Trip Time)")
    print(sep)
    print(f"  Amostras (n)       : {s['n']}")
    print(f"  Média              : {s['mean']:.2f} µs")
    print(f"  Mediana            : {s['median']:.2f} µs")
    print(f"  Desvio Padrão (s)  : {s['stdev']:.2f} µs")
    print(f"  Variância (s²)     : {s['variance']:.2f} µs²")
    print(f"  Mínimo             : {s['minimum']:.2f} µs")
    print(f"  Máximo             : {s['maximum']:.2f} µs")
    print(f"  p_25               : {s['p25']:.2f} µs")
    print(f"  p_75               : {s['p75']:.2f} µs")
    print(sep)


# ──────────────────────────────────────────────────────────────────────────────
# Plot
# ──────────────────────────────────────────────────────────────────────────────

def save_plot(latencies: list[float], s: dict, out_path: str) -> None:
    fig = plt.figure(figsize=(12, 6), constrained_layout=True)
    fig.suptitle("Análise de Latência — RTT Loopback (Etapa 1)", fontsize=14, fontweight="bold")

    gs = gridspec.GridSpec(1, 2, figure=fig)
    ax_box = fig.add_subplot(gs[0, 0])
    ax_hist = fig.add_subplot(gs[0, 1])

    # ── Boxplot ──────────────────────────────────────────────────────────────
    bp = ax_box.boxplot(
        latencies,
        orientation="vertical",
        patch_artist=True,
        showfliers=True,
        medianprops=dict(color="#e63946", linewidth=2),
        boxprops=dict(facecolor="#457b9d", alpha=0.7),
        whiskerprops=dict(linestyle="--"),
    )
    ax_box.set_title("Boxplot")
    ax_box.set_ylabel("RTT (µs)")
    ax_box.set_xticks([])
    ax_box.grid(axis="y", linestyle="--", alpha=0.5)

    # Anotações das estatísticas no boxplot
    for label, val, color in [
        ("p25", s["p25"], "#2a9d8f"),
        ("median", s["median"], "#e63946"),
        ("p75", s["p75"], "#2a9d8f"),
        ("mean", s["mean"], "#f4a261"),
    ]:
        ax_box.axhline(val, color=color, linestyle=":", linewidth=1, alpha=0.8)
        ax_box.text(1.15, val, f"{label}={val:.0f}", va="center", fontsize=8, color=color,
                    transform=ax_box.get_yaxis_transform())

    # ── Histograma ───────────────────────────────────────────────────────────
    n_bins = max(10, min(50, len(latencies) // 5))
    ax_hist.hist(latencies, bins=n_bins, color="#457b9d", alpha=0.75, edgecolor="white")
    ax_hist.axvline(s["mean"], color="#f4a261", linestyle="--", linewidth=1.5, label=f"Média ({s['mean']:.0f} µs)")
    ax_hist.axvline(s["median"], color="#e63946", linestyle="-.", linewidth=1.5, label=f"Mediana ({s['median']:.0f} µs)")
    ax_hist.axvline(s["p25"], color="#2a9d8f", linestyle=":", linewidth=1.2, label=f"p25 ({s['p25']:.0f} µs)")
    ax_hist.axvline(s["p75"], color="#2a9d8f", linestyle=":", linewidth=1.2, label=f"p75 ({s['p75']:.0f} µs)")
    ax_hist.set_title("Histograma de RTT")
    ax_hist.set_xlabel("RTT (µs)")
    ax_hist.set_ylabel("Frequência")
    ax_hist.legend(fontsize=8)
    ax_hist.grid(linestyle="--", alpha=0.4)

    # Caixa de texto com resumo estatístico
    summary = (
        f"n={s['n']}\n"
        f"σ={s['stdev']:.1f} µs\n"
        f"σ²={s['variance']:.0f} µs²\n"
        f"min={s['minimum']:.0f} µs\n"
        f"max={s['maximum']:.0f} µs"
    )
    ax_hist.text(
        0.97, 0.97, summary,
        transform=ax_hist.transAxes,
        fontsize=8, va="top", ha="right",
        bbox=dict(boxstyle="round,pad=0.4", facecolor="white", alpha=0.8),
    )

    # ── Salva ────────────────────────────────────────────────────────────────
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"[✓] Gráfico salvo em: {out_path}")
    plt.close(fig)


# ──────────────────────────────────────────────────────────────────────────────
# Main
# ──────────────────────────────────────────────────────────────────────────────

def main() -> None:
    parser = argparse.ArgumentParser(
        description="Calcula estatísticas de latência RTT e salva gráfico."
    )
    parser.add_argument(
        "--log", default="logs/latencia.log",
        help="Caminho para o arquivo de log gerado pelo Ada (padrão: logs/latencia.log)"
    )
    parser.add_argument(
        "--out", default="doc/latency_plot.png",
        help="Caminho de saída para o gráfico (padrão: doc/latency_plot.png)"
    )
    args = parser.parse_args()

    latencies = load_latencies(args.log)
    s = compute_stats(latencies)
    print_stats(s)
    save_plot(latencies, s, args.out)


if __name__ == "__main__":
    main()
