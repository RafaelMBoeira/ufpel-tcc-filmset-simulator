#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Autópsia de UMA run (o último experimento rodado) a partir de logs/events.jsonl.

O Logger faz rewrite no events.jsonl no início de cada simulação → o arquivo guarda
apenas a ÚLTIMA run do batch. Este script reconstrói a linha do tempo dia-a-dia e a
dinâmica de exaustão→descanso→encerramento, complementando a visão agregada do
analyze_doe.py (que vê o batch inteiro, mas não o "como aconteceu" dentro de uma run).

Uso:
    python analyze_events.py                 # usa ../logs/events.jsonl
    python analyze_events.py caminho.jsonl   # outro arquivo
"""
import json
import os
import sys
import collections

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

LOGS = os.path.join(os.path.dirname(__file__), "..", "logs")
EVENTS_DIR = os.path.join(LOGS, "events")            # 1 arquivo por run
LEGACY = os.path.join(LOGS, "events.jsonl")          # formato antigo (run única)


def event_files():
    fs = []
    if os.path.isdir(EVENTS_DIR):
        fs = [os.path.join(EVENTS_DIR, f) for f in os.listdir(EVENTS_DIR) if f.endswith(".jsonl")]
    return sorted(fs, key=os.path.getmtime)          # mais antigo -> mais recente


def resolve(arg):
    """arg: caminho de arquivo, substring (ex.: run_tag) ou None (=mais recente)."""
    if arg and os.path.isfile(arg):
        return arg
    files = event_files()
    if arg:
        match = [f for f in files if arg in os.path.basename(f)]
        if match:
            return match[-1]
        print(f"(nenhum arquivo casa '{arg}'; usando o mais recente)")
    if files:
        return files[-1]
    return LEGACY if os.path.isfile(LEGACY) else None


def load(path):
    evs = []
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line:
            continue
        try:
            evs.append(json.loads(line))   # chaves duplicadas: json mantém a última
        except json.JSONDecodeError:
            pass
    return evs


def hm(e):
    return f"{e.get('hour', 0):02d}:{e.get('minute', 0):02d}"


def main():
    args = sys.argv[1:]
    # --list: lista todas as runs guardadas com sua identidade
    if args and args[0] in ("--list", "-l"):
        files = event_files()
        print(f"{len(files)} run(s) em {os.path.abspath(EVENTS_DIR)}:")
        for f in files:
            evs = load(f)
            s = evs[0] if evs else {}
            ident = f"run_tag={s.get('run_tag', '?')} seed={s.get('seed', '?')}"
            for k in ("lambda_f", "quality_threshold", "plan_setup", "weather_adversity", "strategy", "film"):
                v = s.get(k)
                if v not in (None, "", 0, 0.0):
                    ident += f" {k}={v}"
            print(f"  {os.path.basename(f):42s} {ident}  [{len(evs)} ev]")
        return

    path = resolve(args[0] if args else None)
    if not path:
        print("nenhum arquivo de eventos encontrado (logs/events/ vazio).")
        return
    evs = load(path)
    if not evs:
        print("arquivo de eventos vazio:", path)
        return
    by = collections.Counter(e.get("type") for e in evs)

    last = evs[-1]
    sim = evs[0] if evs[0].get("type") == "simulation_start" else {}
    print("=" * 78)
    print(f"  AUTÓPSIA DA RUN  —  {os.path.basename(path)}")
    if sim:
        idflds = [f"{k}={sim[k]}" for k in
                  ("run_tag", "seed", "film", "lambda_f", "quality_threshold",
                   "plan_setup", "weather_adversity", "equip_severe", "strategy")
                  if k in sim and str(sim.get(k)) not in ("", "0", "0.0", "None")]
        print("  " + " | ".join(idflds))
    print("=" * 78)
    print(f"  duração: {last.get('cycle', 0):,} ciclos (~{last.get('cycle',0)/86400:.1f} diárias), "
          f"fim ~{hm(last)}")
    appr = [e for e in evs if e.get("type") == "scene_approved"]
    exh = [e for e in evs if e.get("type") == "actor_exhausted"]
    print(f"  cenas aprovadas: {len(appr)} | exaustões: {len(exh)} | "
          f"descansos AD: {by['ad_rest_called']} | esperas: {by['ad_waiting']}")
    print(f"  NG (abortos): {by['take_aborted']} | falhas equip.: {by['equipment']//2} | "
          f"mudanças de clima: {by['weather_change']} | interrupções: {by['scene_interrupted']}")

    # ---- segmenta por diária (cada 'day_started' abre um dia) ----
    starts = [i for i, e in enumerate(evs) if e.get("type") == "day_started"]
    segs = []
    for k, i in enumerate(starts):
        j = starts[k + 1] if k + 1 < len(starts) else len(evs)
        segs.append(evs[i:j])

    print("\n" + "-" * 78)
    print("  LINHA DO TEMPO POR DIÁRIA")
    print("-" * 78)
    for d, seg in enumerate(segs, 1):
        ap = [e for e in seg if e.get("type") == "scene_approved"]
        ex = [e for e in seg if e.get("type") == "actor_exhausted"]
        rs = [e for e in seg if e.get("type") == "ad_rest_called"]
        wt = [e for e in seg if e.get("type") == "ad_waiting"]
        ab = [e for e in seg if e.get("type") == "take_aborted"]
        it = [e for e in seg if e.get("type") == "scene_interrupted"]
        fa = [e for e in seg if e.get("type") == "scene_force_accepted"]
        eq = [e for e in seg if e.get("type") == "equipment" and e.get("state") == "failure"]
        wd = [e for e in seg if e.get("type") == "wrap_decision"]
        h0, h1 = hm(seg[0]), hm(seg[-1])
        takes = [e.get("total_takes", 0) for e in ap]
        qs = [e.get("best_q", 0) for e in ap]
        avg_tk = sum(takes) / len(takes) if takes else 0
        avg_q = sum(qs) / len(qs) if qs else 0
        print(f"\n  DIÁRIA {d}  ({h0}–{h1})")
        print(f"    cenas aprovadas: {len(ap)}"
              + (f"  (takes méd {avg_tk:.1f}, best_q méd {avg_q:.3f})" if ap else "")
              + (f"  ids={[e['scene'] for e in ap]}" if ap else ""))
        if ex:
            who = ", ".join(f"{e['actor']}@{hm(e)}({e.get('fatigue',0):.2f})" for e in ex)
            print(f"    exaustões ({len(ex)}): {who}")
        if rs:
            print(f"    descansos AD: {len(rs)}  @ {', '.join(hm(e) for e in rs)}")
        if wt:
            print(f"    esperas: {len(wt)}  ({', '.join(e.get('reason','?')+'@'+hm(e) for e in wt)})")
        if ab:
            print(f"    NG/abortos: " + "; ".join(
                f"cena {e.get('scene')} ({e.get('reason')}, -{e.get('lost_seconds')}s)@{hm(e)}" for e in ab))
        if eq:
            print(f"    falha equip.: " + "; ".join(
                f"reparo {e.get('repair_cycles')}c @{hm(e)}" for e in eq))
        if it:
            print(f"    interrupções: " + "; ".join(
                f"cena {e.get('scene')} ({e.get('reason')}, {e.get('takes')} takes, q={e.get('best_q')})" for e in it))
        if fa:
            print(f"    aceite forçado: " + "; ".join(
                f"cena {e.get('scene')} (q={e.get('best_q')}, por {e.get('by')})" for e in fa))
        if wd:
            print(f"    >> encerramento: {wd[-1].get('reason')}")

    # ---- dinâmica exaustão -> descanso (latência da resposta do AD) ----
    if exh:
        print("\n" + "-" * 78)
        print("  DINÂMICA EXAUSTÃO -> DESCANSO DO AD")
        print("-" * 78)
        rest_cycles = [e["cycle"] for e in evs if e.get("type") == "ad_rest_called"]
        actors = collections.Counter(e["actor"] for e in exh)
        print(f"  atores que esgotaram: " + ", ".join(f"{a}×{n}" for a, n in actors.most_common()))
        lat = []
        for e in exh:
            nxt = [c for c in rest_cycles if c >= e["cycle"]]
            if nxt:
                lat.append(nxt[0] - e["cycle"])
        if lat:
            print(f"  latência exaustão->1º descanso: méd {sum(lat)/len(lat):.0f}c "
                  f"(~{sum(lat)/len(lat)/60:.1f} min), mín {min(lat)}c, máx {max(lat)}c")

    # ---- economia de takes ----
    te = [e for e in evs if e.get("type") == "take_evaluated"]
    if te:
        print("\n" + "-" * 78)
        print("  ECONOMIA DE TAKES")
        print("-" * 78)
        res = collections.Counter(e.get("result") for e in te)
        print(f"  total de takes avaliados: {len(te)}")
        for r, n in res.most_common():
            print(f"    {n:4d}  {r}")
        nf = sum(1 for e in te if e.get("force"))
        nx = sum(1 for e in te if e.get("experimental_retry"))
        nr = sum(1 for e in te if e.get("reined_in_by_ad"))
        print(f"  forçados: {nf} | retomada experimental: {nx} | contidos pelo AD: {nr}")

    # ---- aviso: chave 'type' duplicada em alguns eventos (bug de log) ----
    print("\n  (nota: eventos 'day_start'/'day_type_decided' têm a chave \"type\" duplicada no log)")


if __name__ == "__main__":
    main()
