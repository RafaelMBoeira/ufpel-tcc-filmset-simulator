#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Análise da bateria DoE do FilmSim.

Lê logs/experiments.csv (por NOME de coluna) e, para cada experimento (run_tag),
agrupa pelas linhas no(s) fator(es) varrido(s) e resume as respostas (média ± dp).
Grades 2-fatores ganham um pivô; validações reais ganham comparação com a diária real.

Uso:
    python analyze_doe.py                # analisa todos os run_tags presentes
    python analyze_doe.py oat_lambda_f   # só um experimento
    python analyze_doe.py oat_lambda_f oat_quality_threshold   # vários

Manutenção: ao rodar um experimento novo, adicione a entrada dele em EXPERIMENTS
(fator + respostas extra desejadas). Os conjuntos FAT/QUAL/DISR/WRAP já cobrem o comum.
"""
import csv
import os
import statistics
import sys

try:                       # garante UTF-8 na saída (acentos, ±, ×) em qualquer terminal
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

CSV = os.path.join(os.path.dirname(__file__), "..", "logs", "experiments.csv")

# Diárias REAIS conhecidas (das ordens do dia) para as validações.
# Só entram filmes com diárias datáveis na fonte (Tier 1/2). Os Tier-3
# (ela-nao-volta, trazpasar, vestigios) NÃO têm shoot_day nem contagem de diárias
# verificável (ODs ilegíveis / ausentes) — ficam FORA daqui de propósito e saem
# como "?" na coluna real (rodam só como stress, não validação estrita).
REAL_DAYS = {
    "nao-me-sinto-mais-sozinho": 3, "purgatorio": 5, "a-hora-do-rei": 2,
    "o-sol-nasce-depois-do-rio": 9, "nada-de-ordinario-dias-comuns": 7,
    "ha-tempos-nao-vejo-minha-mae": 7, "find-the-x": 8, "el-canto-del-urutau": 6,
    "travessia": 4, "eclipse": 6,   # corrigidos pelas Ordens do Dia recuperadas
    # (travessia: 4 ODs 16-19/10; shoot_day no CSV abrange só 3 — reconciliar)
}

# Respostas SEMPRE mostradas (além de 'days', que sai como média±dp).
BASE = ["planos_per_day", "avg_takes", "avg_q", "peak_fatigue"]

# Pacotes de respostas EXTRA por tema.
FAT = ["mean_peak_fatigue", "fatigue_final", "exhaustion_episodes", "rest_calls", "n_spent_final"]
QUAL = ["rejects", "exp_retry", "force_accept_ad", "q_min", "q_max", "q_sd"]
DISR = ["takes_aborted", "aborts_noise", "aborts_equipment", "equip_failures", "weather_changes", "wait_calls"]
WRAP = ["wrap_protect_crew", "wrap_work_done", "rest_calls", "wait_calls"]
STRAT = ["exhaustion_episodes", "wrap_protect_crew", "rest_calls"]

# Config de cada experimento: fator(es) varrido(s), respostas extra, pivô e flag real.
EXPERIMENTS = {
    # ---- Ritmo ----
    "oat_plan_setup":      dict(title="Ritmo — setup por plano", factors=["plan_setup_base"]),
    # ---- Fadiga ----
    "oat_lambda_f":        dict(title="Fadiga — acúmulo (lambda_f)", factors=["lambda_f"], extra=FAT),
    "oat_lambda_r":        dict(title="Fadiga — recuperação (lambda_r)", factors=["lambda_r"], extra=FAT),
    "oat_idle_bonus":      dict(title="Fadiga — bônus de descanso", factors=["idle_bonus"], extra=FAT),
    "oat_nb_actors":       dict(title="Fadiga — tamanho do elenco", factors=["nb_actors"], extra=FAT,
                                derived=[("peak−mean (concentr.)", "peak_fatigue", "mean_peak_fatigue")]),
    # ---- Qualidade / takes ----
    "oat_quality_threshold": dict(title="Qualidade — régua base", factors=["quality_threshold"], extra=QUAL),
    "oat_experimentalism": dict(title="Qualidade — experimentalismo", factors=["experimentalism"], extra=QUAL),
    "oat_max_takes":       dict(title="Qualidade — teto de takes", factors=["max_takes"], extra=QUAL),
    # ---- Encerramento ----
    "oat_day_soft_wrap_offset": dict(title="Encerramento — janela protect_crew", factors=["day_soft_wrap_offset"], extra=WRAP),
    "oat_crew_exhaustion": dict(title="Encerramento — limiar protect_crew", factors=["crew_exhaustion"], extra=WRAP),
    # ---- Ambiente / imprevistos ----
    "oat_noise_ext":       dict(title="Imprevisto — prob. de ruído EXT", factors=["noise_ext"], extra=DISR),
    "oat_noise_resetup":   dict(title="Imprevisto — re-setup por NG (ruído)", factors=["noise_resetup_secs"], extra=DISR),
    "oat_weather_adversity": dict(title="Imprevisto — adversidade do clima", factors=["weather_adversity"], extra=DISR),
    "oat_equip_severe":    dict(title="Imprevisto — fração de falhas severas", factors=["equip_severe_frac"], extra=DISR),
    "oat_night_frac":      dict(title="Cenário — fração de cenas noturnas", factors=["night_scene_frac"]),
    # ---- Estratégia ----
    "oat_strategy":        dict(title="Estratégia de escalonamento do AD", factors=["strategy"], extra=STRAT),
    # ---- Coordenação de itens (figurinista → AD) ----
    "oat_ad_items_aware":  dict(title="Itens — AD espera/desvia por falta", factors=["ad_items_aware"], extra=["items_forgotten", "items_delivered", "items_dropped", "runner_trips"]),
    # ---- Grades 2-fatores (com pivô) ----
    "grid_quality_x_experimentalism": dict(title="Grade: régua x experimentalismo", factors=["quality_threshold", "experimentalism"], extra=["rejects", "exp_retry"], pivot=("quality_threshold", "experimentalism", "avg_takes")),
    "grid_lambdaf_x_strategy": dict(title="Grade: lambda_f x estratégia", factors=["lambda_f", "strategy"], extra=["exhaustion_episodes"], pivot=("lambda_f", "strategy", "exhaustion_episodes")),
    "grid_setup_x_actors": dict(title="Grade: setup x elenco", factors=["plan_setup_base", "nb_actors"], pivot=("plan_setup_base", "nb_actors", "days")),
    "grid_crewexh_x_wrapoffset": dict(title="Grade: limiar x janela protect_crew", factors=["crew_exhaustion", "day_soft_wrap_offset"], extra=["wrap_protect_crew"], pivot=("crew_exhaustion", "day_soft_wrap_offset", "wrap_protect_crew")),
    # ---- Validação real ----
    "validate_real":         dict(title="Validação — filmes reais (otimista)", factors=["film_slug"], real=True),
    "validate_real_disrupt": dict(title="Validação — filmes reais + imprevistos", factors=["film_slug"], real=True, extra=DISR),
    "validate_real_all":     dict(title="Validação — TODOS os 13 filmes (modelo realista, clima natural)", factors=["film_slug"], real=True, extra=DISR),
}

# Casas decimais por resposta (default 2).
PREC = {"avg_q": 3, "peak_fatigue": 3, "mean_peak_fatigue": 3, "fatigue_final": 3,
        "q_min": 3, "q_max": 3, "q_sd": 3}


def load():
    with open(CSV, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def fnum(s):
    try:
        return float(s)
    except (ValueError, TypeError):
        return s


def gfmt(v):
    """Formata um valor de fator para exibição."""
    if isinstance(v, float):
        return str(int(v)) if v == int(v) else ("%g" % v)
    return str(v)


def col_vals(rows, col):
    out = []
    for r in rows:
        try:
            out.append(float(r[col]))
        except (ValueError, TypeError, KeyError):
            pass
    return out


def mean_sd(vals):
    if not vals:
        return (float("nan"), 0.0)
    m = statistics.mean(vals)
    sd = statistics.stdev(vals) if len(vals) > 1 else 0.0
    return (m, sd)


def fmt(col, m):
    if m != m:  # nan
        return "—"
    p = PREC.get(col, 2)
    return f"{m:.{p}f}"


def groups(rows, factor_cols):
    g = {}
    for r in rows:
        key = tuple(fnum(r[c]) for c in factor_cols)
        g.setdefault(key, []).append(r)
    # ordena: tuplas numéricas/strings ordenam naturalmente
    return sorted(g.items(), key=lambda kv: kv[0])


def summarize(rows, factor_cols, resp_cols, real=False, derived=None):
    resp_cols = list(dict.fromkeys(resp_cols))  # dedup, preserva ordem
    derived = derived or []                     # [(label, col_a, col_b)] -> média(a)-média(b)
    head = list(factor_cols) + ["n", "diárias(m±dp)"]
    if real:
        head += ["real", "Δ"]
    head += resp_cols + [d[0] for d in derived]
    widths = [max(len(h), 12) for h in head]

    table = []
    for key, grp in groups(rows, factor_cols):
        dm, dsd = mean_sd(col_vals(grp, "days"))
        row = [gfmt(k) for k in key] + [str(len(grp)), f"{dm:.2f}±{dsd:.2f}"]
        if real:
            real_d = REAL_DAYS.get(key[0])
            row += [str(real_d) if real_d is not None else "?",
                    f"{dm - real_d:+.1f}" if real_d is not None else "?"]
        for c in resp_cols:
            row.append(fmt(c, mean_sd(col_vals(grp, c))[0]))
        for (_lbl, ca, cb) in derived:
            a = mean_sd(col_vals(grp, ca))[0]
            b = mean_sd(col_vals(grp, cb))[0]
            row.append("—" if (a != a or b != b) else f"{a - b:+.3f}")
        table.append(row)

    for i, h in enumerate(head):
        for r in table:
            widths[i] = max(widths[i], len(r[i]))
    print("  " + " | ".join(h.ljust(widths[i]) for i, h in enumerate(head)))
    print("  " + "-+-".join("-" * widths[i] for i in range(len(head))))
    for r in table:
        print("  " + " | ".join(r[i].ljust(widths[i]) for i in range(len(head))))


def pivot(rows, rfac, cfac, resp):
    print(f"\n  pivô — {resp} (média) por {rfac} (linha) × {cfac} (coluna):")
    cols = sorted({fnum(r[cfac]) for r in rows}, key=lambda x: (isinstance(x, str), x))
    rws = sorted({fnum(r[rfac]) for r in rows}, key=lambda x: (isinstance(x, str), x))
    w0 = max([len(rfac)] + [len(gfmt(r)) for r in rws]) + 1
    cw = max([len(gfmt(c)) for c in cols] + [7])
    print("  " + rfac.ljust(w0) + " | " + " | ".join(gfmt(c).rjust(cw) for c in cols))
    print("  " + "-" * w0 + "-+-" + "-+-".join("-" * cw for _ in cols))
    for rv in rws:
        cells = []
        for cv in cols:
            sub = [r for r in rows if fnum(r[rfac]) == rv and fnum(r[cfac]) == cv]
            m = mean_sd(col_vals(sub, resp))[0]
            cells.append((fmt(resp, m) if m == m else "—").rjust(cw))
        print("  " + gfmt(rv).ljust(w0) + " | " + " | ".join(cells))


def analyze(tag, all_rows):
    rows = [r for r in all_rows if r["run_tag"] == tag]
    cfg = EXPERIMENTS.get(tag)
    print("\n" + "=" * 78)
    title = cfg["title"] if cfg else "(sem config)"
    print(f"  {tag}  —  {title}   [n={len(rows)}]")
    print("=" * 78)
    if not rows:
        print("  (sem linhas no CSV)")
        return
    if not cfg:
        print("  run_tag não configurado em EXPERIMENTS — adicione o fator a agrupar.")
        return
    resp = BASE + cfg.get("extra", [])
    summarize(rows, cfg["factors"], resp, real=cfg.get("real", False), derived=cfg.get("derived"))
    if cfg.get("pivot"):
        pivot(rows, *cfg["pivot"])


def main():
    all_rows = load()
    present = []
    seen = set()
    for r in all_rows:
        t = r["run_tag"]
        if t not in seen:
            seen.add(t)
            present.append(t)

    if len(sys.argv) > 1:
        tags = sys.argv[1:]
    else:
        # ordem da bateria; só os presentes
        order = list(EXPERIMENTS.keys())
        tags = [t for t in order if t in seen] + [t for t in present if t not in EXPERIMENTS]

    print(f"CSV: {os.path.abspath(CSV)}")
    print(f"run_tags presentes: {', '.join(present) if present else '(nenhum)'}")
    for t in tags:
        analyze(t, all_rows)


if __name__ == "__main__":
    main()
