#!/usr/bin/env python3
"""
Comparacao entre N testes/tags extraidos de logs/vm_*.log.

Cada tag corresponde a um grupo de medicoes:
    [DEBUG] :: x          -> default
    [DEBUG_T1] :: x       -> t1
    [DEBUG_T2] :: x       -> t2
    ...

Gera:
    - tabela de estatisticas por tag
    - tabela de deltas vs. tag de referencia (--baseline)
    - boxplot comparativo
    - CDF comparativa
    - CSV com estatisticas
"""

import argparse
import csv
import glob
import re
import statistics
import sys
from collections import defaultdict
from pathlib import Path
from typing import Dict, List, Optional, Set

try:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
except ImportError:
    plt = None


DEFAULT_TAG = "default"
TAG_RE = re.compile(
    r"^\[DEBUG(?:_([A-Za-z0-9_\-]+))?\]\s*(?:::)?\s*(\S+)\s*$"
)


####################################################################################################
### PARSING
####################################################################################################
def natural_key(s: str):
    parts = re.split(r"(\d+)", s)
    return [int(p) if p.isdigit() else p.lower() for p in parts]


def load_groups(
    logs_dir: str,
    include: Optional[Set[str]] = None,
    exclude: Optional[Set[str]] = None,
) -> Dict[str, List[float]]:
    pattern = str(Path(logs_dir) / "vm_*.log")
    files = sorted(glob.glob(pattern))
    if not files:
        print(f"[ERRO] Nenhum arquivo em: {pattern}", file=sys.stderr)
        sys.exit(1)

    buckets: Dict[str, List[float]] = defaultdict(list)
    for fp in files:
        with open(fp) as f:
            for lineno, raw in enumerate(f, start=1):
                line = raw.strip()
                if not line.startswith("[DEBUG"):
                    continue
                m = TAG_RE.match(line)
                if not m:
                    print(f"[AVISO] {fp}:{lineno} — nao parseavel: {raw!r}")
                    continue
                tag = m.group(1) or DEFAULT_TAG
                if include and tag not in include:
                    continue
                if exclude and tag in exclude:
                    continue
                try:
                    buckets[tag].append(float(m.group(2)))
                except ValueError:
                    print(f"[AVISO] {fp}:{lineno} — valor invalido: {m.group(2)!r}")

    print(f"[INFO] {len(files)} arquivo(s), tags detectadas: {sorted(buckets)}")
    if not buckets:
        print("[ERRO] Nenhuma amostra.", file=sys.stderr)
        sys.exit(1)

    ordered = {}
    for tag in sorted(buckets.keys(), key=lambda t: (t != DEFAULT_TAG, natural_key(t))):
        ordered[tag] = buckets[tag]
    return ordered


####################################################################################################
### STATS
####################################################################################################
def percentile(data: List[float], p: float) -> float:
    xs = sorted(data)
    n = len(xs)
    if n == 1:
        return xs[0]
    k = (n - 1) * p / 100.0
    lo = int(k)
    hi = min(lo + 1, n - 1)
    return xs[lo] + (xs[hi] - xs[lo]) * (k - lo)


def compute_stats(xs: List[float]) -> dict:
    n = len(xs)
    mean = statistics.mean(xs)
    median = statistics.median(xs)
    stdev = statistics.stdev(xs) if n > 1 else 0.0
    if n >= 10:
        s = sorted(xs)
        cut = max(1, int(n * 0.10))
        trimmed = s[cut:-cut] or s
        trimmed_mean = statistics.mean(trimmed)
    else:
        trimmed_mean = mean
    return dict(
        n=n, mean=mean, trimmed_mean=trimmed_mean, median=median,
        stdev=stdev, variance=stdev ** 2,
        minimum=min(xs), maximum=max(xs),
        p25=percentile(xs, 25), p75=percentile(xs, 75),
        p95=percentile(xs, 95), p99=percentile(xs, 99),
    )


def print_stats_table(results: Dict[str, dict]) -> None:
    # (chave_no_dict, header, largura, formato)
    cols = [
        ("tag",     "tag",   12, "s"),
        ("n",       "n",      6, "d"),
        ("mean",    "mean",  10, ".1f"),
        ("median",  "p50",   10, ".1f"),
        ("p95",     "p95",   10, ".1f"),
        ("p99",     "p99",   10, ".1f"),
        ("minimum", "min",   10, ".1f"),
        ("maximum", "max",   10, ".1f"),
        ("stdev",   "sigma", 10, ".1f"),
    ]
    sep = "-" * sum(w for _, _, w, _ in cols)
    print()
    print("=== Estatisticas por tag (us) ===")
    print(sep)
    print("".join(f"{hdr:>{w}}" for _, hdr, w, _ in cols))
    print(sep)
    for tag, s in results.items():
        row = f"{tag:>{cols[0][2]}}"
        for key, _, w, fmt in cols[1:]:
            row += f"{s[key]:>{w}{fmt}}"
        print(row)
    print(sep)

def print_delta_table(results: Dict[str, dict], baseline: str) -> None:
    if baseline not in results:
        print(f"[AVISO] baseline '{baseline}' nao encontrada; delta ignorado.")
        return
    base = results[baseline]
    print()
    print(f"=== Delta vs. baseline '{baseline}' (us) ===")
    sep = "-" * 78
    print(sep)
    print(f"{'tag':>12}{'d_mean':>14}{'d_p50':>14}{'d_p95':>14}{'rel_mean':>14}")
    print(sep)
    for tag, s in results.items():
        if tag == baseline:
            continue
        d_mean = s["mean"] - base["mean"]
        d_p50 = s["median"] - base["median"]
        d_p95 = s["p95"] - base["p95"]
        rel = (d_mean / base["mean"] * 100.0) if base["mean"] else 0.0
        print(f"{tag:>12}{d_mean:>14.1f}{d_p50:>14.1f}{d_p95:>14.1f}{rel:>13.1f}%")
    print(sep)


####################################################################################################
### PLOTS
####################################################################################################
def save_comparison_boxplot(results: Dict[str, List[float]], out_path: str) -> None:
    if plt is None:
        print("[AVISO] matplotlib ausente; boxplot ignorado.")
        return
    tags = list(results.keys())
    data = [results[t] for t in tags]
    width = max(6.0, 1.3 * len(tags) + 2)
    fig, ax = plt.subplots(figsize=(width, 6), constrained_layout=True)
    fig.suptitle("Comparacao de latencia entre testes", fontsize=14, fontweight="bold")
    ax.boxplot(
        data, tick_labels=tags, patch_artist=True, showfliers=True,
        medianprops=dict(color="#e63946", linewidth=2),
        boxprops=dict(facecolor="#457b9d", alpha=0.75),
        whiskerprops=dict(linestyle="--"),
    )
    ax.set_ylabel("RTT (us)")
    ax.grid(axis="y", linestyle="--", alpha=0.5)
    plt.setp(ax.get_xticklabels(), rotation=20, ha="right")

    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"[V] Boxplot comparativo -> {out_path}")
    plt.close(fig)


def save_cdf(results: Dict[str, List[float]], out_path: str) -> None:
    if plt is None:
        print("[AVISO] matplotlib ausente; CDF ignorada.")
        return
    fig, ax = plt.subplots(figsize=(9, 6), constrained_layout=True)
    fig.suptitle("CDF comparativa de latencia", fontsize=14, fontweight="bold")
    for tag, vals in results.items():
        xs = sorted(vals)
        n = len(xs)
        ys = [(i + 1) / n for i in range(n)]
        ax.step(xs, ys, where="post", label=f"{tag} (n={n})")
    ax.set_xlabel("RTT (us)")
    ax.set_ylabel("P(X <= x)")
    ax.set_ylim(0, 1.02)
    ax.grid(linestyle="--", alpha=0.4)
    ax.legend(fontsize=9)

    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    fig.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"[V] CDF -> {out_path}")
    plt.close(fig)


####################################################################################################
### EXPORT
####################################################################################################
def export_csv(results: Dict[str, dict], out_path: str) -> None:
    fieldnames = [
        "tag", "n", "mean", "trimmed_mean", "median", "stdev", "variance",
        "min", "max", "p25", "p75", "p95", "p99",
    ]
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    with open(out_path, "w", newline="") as f:
        w = csv.writer(f)
        w.writerow(fieldnames)
        for tag, s in results.items():
            w.writerow([
                tag, s["n"], f"{s['mean']:.3f}", f"{s['trimmed_mean']:.3f}",
                f"{s['median']:.3f}", f"{s['stdev']:.3f}", f"{s['variance']:.3f}",
                f"{s['minimum']:.3f}", f"{s['maximum']:.3f}",
                f"{s['p25']:.3f}", f"{s['p75']:.3f}",
                f"{s['p95']:.3f}", f"{s['p99']:.3f}",
            ])
    print(f"[V] CSV -> {out_path}")


####################################################################################################
### MAIN
####################################################################################################
def parse_tags_arg(s: Optional[str]) -> Optional[Set[str]]:
    if not s:
        return None
    return {t.strip() for t in s.split(",") if t.strip()}


def main() -> None:
    ap = argparse.ArgumentParser(
        description="Compara N testes/tags de latencia em logs/vm_*.log."
    )
    ap.add_argument("--logs-dir", default="logs/")
    ap.add_argument("--out-dir", default="doc/")
    ap.add_argument("--include", default=None,
                    help="CSV de tags a incluir (default: todas)")
    ap.add_argument("--exclude", default=None,
                    help="CSV de tags a excluir")
    ap.add_argument("--baseline", default=None,
                    help="tag usada como referencia para deltas (default: 1a tag)")
    ap.add_argument("--no-plots", action="store_true")
    args = ap.parse_args()

    include = parse_tags_arg(args.include)
    exclude = parse_tags_arg(args.exclude)

    groups = load_groups(args.logs_dir, include=include, exclude=exclude)
    stats = {tag: compute_stats(vals) for tag, vals in groups.items()}

    print_stats_table(stats)

    baseline = args.baseline or next(iter(stats))
    print_delta_table(stats, baseline)

    out = Path(args.out_dir)
    export_csv(stats, str(out / "latency_tests.csv"))

    if not args.no_plots:
        save_comparison_boxplot(groups, str(out / "latency_tests_boxplot.png"))
        save_cdf(groups, str(out / "latency_tests_cdf.png"))


if __name__ == "__main__":
    main()
