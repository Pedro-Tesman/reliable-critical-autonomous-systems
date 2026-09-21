#!/usr/bin/env python3
"""
Analise generica de latencias RTT a partir de logs/vm_*.log.

Formatos reconhecidos:
    [DEBUG] :: <valor>          -> tag "default"
    [DEBUG_<TAG>] :: <valor>    -> tag "<TAG>"
    [DEBUG] <valor>             -> tag "default"
    [DEBUG_<TAG>] <valor>       -> tag "<TAG>"

Suporta numero arbitrario de tags/testes (t1, t2, t3, nodrain, ...).
"""

import argparse
import glob
import json
import re
import statistics
import sys
from collections import defaultdict
from pathlib import Path
from typing import Dict, List, Optional, Set

try:
    import matplotlib
    matplotlib.use("Agg")  # headless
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
    """Ordem natural: t2 < t10, mantem default em primeiro."""
    parts = re.split(r"(\d+)", s)
    return [int(p) if p.isdigit() else p.lower() for p in parts]


def load_latencies(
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
    n_lines = 0
    n_ok = 0

    for fp in files:
        with open(fp) as f:
            for lineno, raw in enumerate(f, start=1):
                line = raw.strip()
                if not line.startswith("[DEBUG"):
                    continue
                n_lines += 1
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
                    val = float(m.group(2))
                except ValueError:
                    print(f"[AVISO] {fp}:{lineno} — valor invalido: {m.group(2)!r}")
                    continue
                buckets[tag].append(val)
                n_ok += 1

    print(
        f"[INFO] {len(files)} arquivo(s), {n_lines} linha(s) [DEBUG*], "
        f"{n_ok} amostra(s) valida(s), {len(buckets)} tag(s)."
    )
    if not buckets:
        print("[AVISO] Nenhuma amostra [DEBUG*] encontrada nos logs. "
              "Verifique se os testes foram executados e os logs existem.", file=sys.stderr)
        return {}  # caller handles the empty case gracefully

    # default primeiro, depois ordem natural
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
        n=n,
        mean=mean,
        trimmed_mean=trimmed_mean,
        median=median,
        stdev=stdev,
        variance=stdev ** 2,
        minimum=min(xs),
        maximum=max(xs),
        p25=percentile(xs, 25),
        p75=percentile(xs, 75),
        p90=percentile(xs, 90),
        p95=percentile(xs, 95),
        p99=percentile(xs, 99),
    )

def print_stats_table(results: Dict[str, dict]) -> None:
    # (chave_no_dict, header, largura, formato)
    cols = [
        ("tag",          "tag",   12, "s"),
        ("n",            "n",      6, "d"),
        ("mean",         "mean",  10, ".1f"),
        ("trimmed_mean", "trim",  10, ".1f"),   # <- chave != header
        ("median",       "p50",   10, ".1f"),
        ("p95",          "p95",   10, ".1f"),
        ("p99",          "p99",   10, ".1f"),
        ("minimum",      "min",   10, ".1f"),
        ("maximum",      "max",   10, ".1f"),
        ("stdev",        "sigma", 10, ".1f"),
    ]
    sep = "-" * sum(w for _, _, w, _ in cols)
    print()
    print(sep)
    print("".join(f"{hdr:>{w}}" for _, hdr, w, _ in cols))
    print(sep)
    for tag, s in results.items():
        row = f"{tag:>{cols[0][2]}}"
        for key, _, w, fmt in cols[1:]:
            row += f"{s[key]:>{w}{fmt}}"
        print(row)
    print(sep)
    print("(valores em microsegundos)")

####################################################################################################
### PLOTS
####################################################################################################
def _ensure_out(path: str) -> Path:
    p = Path(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    return p


def save_combined_boxplot(results: Dict[str, List[float]], out_path: str) -> None:
    if plt is None:
        print("[AVISO] matplotlib ausente; boxplot ignorado.")
        return
    tags = list(results.keys())
    data = [results[t] for t in tags]
    width = max(6.0, 1.3 * len(tags) + 2)
    fig, ax = plt.subplots(figsize=(width, 6), constrained_layout=True)
    fig.suptitle("Latencia RTT por tag", fontsize=14, fontweight="bold")

    ax.boxplot(
        data,
        tick_labels=tags,
        patch_artist=True,
        showfliers=True,
        medianprops=dict(color="#e63946", linewidth=2),
        boxprops=dict(facecolor="#457b9d", alpha=0.75),
        whiskerprops=dict(linestyle="--"),
    )
    ax.set_ylabel("RTT (us)")
    ax.grid(axis="y", linestyle="--", alpha=0.5)
    plt.setp(ax.get_xticklabels(), rotation=20, ha="right")

    _ensure_out(out_path)
    fig.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"[V] Boxplot -> {out_path}")
    plt.close(fig)


def save_cdf(results: Dict[str, List[float]], out_path: str) -> None:
    if plt is None:
        print("[AVISO] matplotlib ausente; CDF ignorada.")
        return
    fig, ax = plt.subplots(figsize=(9, 6), constrained_layout=True)
    fig.suptitle("CDF de latencia RTT", fontsize=14, fontweight="bold")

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

    _ensure_out(out_path)
    fig.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"[V] CDF -> {out_path}")
    plt.close(fig)


def save_hist_grid(results: Dict[str, List[float]], out_path: str) -> None:
    if plt is None:
        print("[AVISO] matplotlib ausente; histogramas ignorados.")
        return
    import math

    tags = list(results.keys())
    n = len(tags)
    ncols = min(3, n)
    nrows = math.ceil(n / ncols)

    fig, axes = plt.subplots(
        nrows, ncols,
        figsize=(5 * ncols, 3.5 * nrows),
        constrained_layout=True,
        squeeze=False,
    )
    fig.suptitle("Histograma de latencia RTT por tag", fontsize=14, fontweight="bold")

    for idx, tag in enumerate(tags):
        r, c = divmod(idx, ncols)
        ax = axes[r][c]
        vals = results[tag]
        s = compute_stats(vals)
        n_bins = max(10, min(50, len(vals) // 5))
        ax.hist(vals, bins=n_bins, color="#457b9d", alpha=0.8, edgecolor="white")
        ax.axvline(s["mean"], color="#f4a261", linestyle="--", lw=1.2,
                   label=f"media {s['mean']:.0f}")
        ax.axvline(s["median"], color="#e63946", linestyle="-.", lw=1.2,
                   label=f"mediana {s['median']:.0f}")
        ax.set_title(f"{tag}  (n={s['n']})", fontsize=11)
        ax.set_xlabel("RTT (us)")
        ax.set_ylabel("Freq")
        ax.grid(linestyle="--", alpha=0.35)
        ax.legend(fontsize=8)

    # esconde eixos vazios
    for idx in range(n, nrows * ncols):
        r, c = divmod(idx, ncols)
        axes[r][c].axis("off")

    _ensure_out(out_path)
    fig.savefig(out_path, dpi=150, bbox_inches="tight")
    print(f"[V] Histogramas -> {out_path}")
    plt.close(fig)


def save_json(results: Dict[str, List[float]], out_path: str) -> None:
    payload = {
        tag: {"stats": compute_stats(vals), "samples": vals}
        for tag, vals in results.items()
    }
    _ensure_out(out_path)
    with open(out_path, "w") as f:
        json.dump(payload, f, indent=2)
    print(f"[V] JSON -> {out_path}")


####################################################################################################
### MAIN
####################################################################################################
def parse_tags_arg(s: Optional[str]) -> Optional[Set[str]]:
    if not s:
        return None
    return {t.strip() for t in s.split(",") if t.strip()}


def main() -> None:
    ap = argparse.ArgumentParser(
        description="Analise generica de latencias em logs/vm_*.log (N tags)."
    )
    ap.add_argument("--logs-dir", default="logs/", help="diretorio dos vm_*.log")
    ap.add_argument("--out-dir", default="doc/", help="diretorio de saida")
    ap.add_argument("--include", default=None,
                    help="lista CSV de tags a incluir (default: todas)")
    ap.add_argument("--exclude", default=None,
                    help="lista CSV de tags a excluir")
    ap.add_argument("--no-plots", action="store_true",
                    help="nao gera graficos, so estatisticas/JSON")
    args = ap.parse_args()

    include = parse_tags_arg(args.include)
    exclude = parse_tags_arg(args.exclude)

    results = load_latencies(args.logs_dir, include=include, exclude=exclude)
    if not results:
        print("[AVISO] Nenhum dado para plotar. Saindo sem gerar graficos.")
        return

    stats = {tag: compute_stats(vals) for tag, vals in results.items()}
    print_stats_table(stats)

    out = Path(args.out_dir)
    save_json(results, str(out / "latency_stats.json"))

    if not args.no_plots:
        save_combined_boxplot(results, str(out / "latency_boxplot.png"))
        save_cdf(results, str(out / "latency_cdf.png"))
        save_hist_grid(results, str(out / "latency_hist.png"))


if __name__ == "__main__":
    main()
