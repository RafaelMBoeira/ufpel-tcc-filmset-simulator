# FilmSim — Simulação Multiagente de Produção Cinematográfica

Implementação do TCC de **Rafael Mews Boeira** (Ciência da Computação, UFPel) — orientação **Profa. Dra. Míriam Blank Born**.

Simula a **fase de filmagem** de um curta como um **sistema multiagente (MAS)** com arquitetura **BDI** (*Belief–Desire–Intention*), na plataforma **GAMA / GAML**. Os agentes (diretor, assistente de direção, atores, equipe técnica) coordenam-se de forma descentralizada para gravar as cenas de um roteiro sob restrições reais de **tempo, fadiga, qualidade, ambiente e imprevistos** — e a simulação mede quantas **diárias** a produção leva, com que **qualidade** e **desgaste da equipe**.

> **Pergunta de pesquisa:** comportamentos plausíveis de uma produção (autorregulação de ritmo, gestão de fadiga, reação a imprevistos) **emergem** da interação local entre agentes BDI, sem um cronograma central imposto? E o modelo **reproduz** o número de diárias de filmes reais?

---

## 1. Em uma olhada

- **Plataforma:** GAMA 1.9+ (linguagem GAML), arquitetura de controle `simple_bdi`.
- **Convenção temporal:** **1 ciclo = 1 segundo simulado**. O relógio avança ~86.400 ciclos/dia (incluindo a virada noturna). Janela diurna **8h–18h**, noturna **18h–meia-noite**.
- **Entrada:** ou um **cenário sintético** parametrizável (gerado aleatoriamente, semente fixa) ou um **filme real** carregado de uma "ordem do dia" (CSV/JSON). Há **13 curtas reais** de alunos da UFPel no dataset.
- **Saída:** logs em CSV (uma linha por simulação) + visualização ao vivo (mapa 2D, gráficos, monitores) na interface do GAMA.

---

## 2. Arquitetura: agentes BDI + blackboard

A coordenação **não é centralizada**. Cada agente percebe o ambiente, atualiza suas *crenças*, e age por planos BDI. A comunicação se dá por um **quadro-negro (blackboard)** — variáveis globais com prefixo `bb_*` (em [`includes/globals.gaml`](includes/globals.gaml)) que todos leem/escrevem (ex.: cena atual, fase do dia, clima, régua de qualidade efetiva, sinal de "elenco no limite"). Isso evita acoplamento direto entre as espécies (e *imports* circulares).

| Agente | Papel | Comportamento-chave |
|---|---|---|
| **AssistantDirector** (AD) | "cérebro" do cronograma | Re-planejamento diário; **6 estratégias** de escalonamento (`by_location`, `random`, `by_difficulty_easy/hard`, `hybrid`, `adaptive`); decisão de encerrar a diária (*wrap*); interrupção de cena que não avança; **planos concorrentes** (gravar / descansar / esperar / encerrar). |
| **Director** | qualidade artística | Avalia cada take (aceita / rejeita / refaz por experimentalismo); **régua de qualidade por dificuldade**; aborta o take (NG) em interrupção; "fica com o melhor take". |
| **Actor** | desempenho e fadiga | Modelo de **fadiga** (Wood et al.); auto-relato de prontidão (`CAN`/`MARGINAL`/`CANNOT`); vai para casa no *wrap*. |
| **DP** (diretor de fotografia) | qualidade técnica | Qualidade técnica a partir de **luz/clima**; compensação (luz artificial). |
| **Runner** | logística de set | Busca item esquecido; varredura final antes de ir embora. |
| **CostumeDesigner / CrewMember** | equipe de base | Movimentação reativa; ir para casa no encerramento. |
| **Environment** | o "mundo" | **Clima** (cadeia de Markov), ciclo dia/noite, pausas de refeição, **falha de equipamento**, **ruído** imprevisto. |
| **Logger** | instrumentação | Escreve os CSVs de saída ao fim de cada simulação. |
| *FilmSet, Scene, CostumeItem* | entidades passivas | Locação, cena/plano (1 linha do roteiro = 1 `Scene`), figurino. |

---

## 3. Mecânicas principais (o que está sendo simulado)

### 3.1 Fadiga do ator — [`models/species/Actor.gaml`](models/species/Actor.gaml)
Modelo exponencial (Wood et al., 1997). A fadiga **sobe** durante a atuação e a **presença em set** (mesmo esperando, on-call cansa) e **cai** no descanso e na virada noturna:
- atuando: `fadiga += λ_f · (1 − fadiga) · intensidade · dt`
- em espera (set aberto, sem gravar): acúmulo reduzido por `presence_intensity`
- descanso / pernoite: recuperação exponencial (`λ_r`, com bônus em descanso ativo).

A fadiga **corrói o desempenho** do ator (`perf = skill · preparo · (1 − fadiga·peso)`), o que realimenta a qualidade. Em exaustão (≥0.75), o ator sinaliza `needs_rest` (com histerese).

### 3.2 Qualidade do take — [`models/species/Director.gaml`](models/species/Director.gaml)
Qualidade de um take (média ponderada, ∈ [0,1]):
```
q = 0.40·desempenho + 0.20·técnica(DP) + 0.20·preparo(nº takes) + 0.20·fator_dificuldade + ruído
```
O **fator_dificuldade** penaliza levemente cenas difíceis. A cena é aprovada quando o **melhor take** atinge a **régua efetiva**, que é **por dificuldade**:
```
régua(dif) = régua_base + passo · (dif − 3)        (centrada na dificuldade 3)
```
Com `régua_base = 0.70` e `passo = 0.025` → fácil (dif1) ≈ 0.65, difícil (dif5) ≈ **0.75**. O **espalhamento** da qualidade entre cenas vem do **talento heterogêneo do elenco** (cada ator tem skill 0.6–1.0): só os melhores elencos chegam ao topo da régua.

### 3.3 Escalonamento e ritmo — [`models/species/AssistantDirector.gaml`](models/species/AssistantDirector.gaml)
O AD escolhe a próxima cena viável (estratégia configurável), insere um **setup por plano** (montagem de câmera/luz, escala com a dificuldade), e decide **quando encerrar a diária**. A estratégia `adaptive` é a única que **gerencia a fadiga** ativamente (descansa antes de esgotar). Quando uma cena não avança, o AD **interrompe** e aceita o melhor take dentro de uma margem, ou **adia** a cena para outra diária.

### 3.4 Imprevistos (com cascata) — [`models/species/Environment.gaml`](models/species/Environment.gaml)
Três fontes de fricção, cada uma com **perfil de risco distinto**. Cada uma tem um botão de **severidade** que, em **0, reproduz o comportamento otimista** — esse é o default dos experimentos *batch*/DoE (assim cada fator é estudado isolado). Já os painéis GUI (`main`/`calibration`) **abrem com os três ligados** em nível moderado, para demonstração:
- **Ruído / NG:** uma probabilidade por ciclo arruína o take em andamento → refilmagem **+ re-setup** (câmera/luz desarrumadas). Custo *estável e pequeno*.
- **Clima:** cadeia de Markov {sol, nublado, chuva}, sorteada a cada **30 min** (rajadas de horas, sem flip-flop). Cenas EXT que **exigem sol** só gravam com sol → tempo ruim persistente **bloqueia** e empurra diárias. O knob `weather_adversity` desvia a Markov para chuva. Efeito *dominante* em filmes expostos a exteriores.
- **Equipamento:** falha durante a gravação; a maioria é reparo curto, mas uma **fração severa** leva horas (mata o dia). Perfil de *cauda pesada* (alta variância, raro mas catastrófico).

Um **knob mestre** (`main_disruption_level` ∈ [0,1]) liga os três juntos num nível "realista moderado".

---

## 4. Dados reais — `../dataset/ordens-do-dia/`
13 curtas reais de alunos da UFPel, cada um com:
- `<filme>.csv` — a **ordem do dia**: 1 linha = 1 plano (= 1 `Scene`), com dificuldade, duração, período (dia/noite), INT/EXT, luz/clima exigidos, locação, elenco, e a **diária real** em que foi gravado (`shoot_day`).
- `<filme>.costumes.csv/json` — figurinos.

O carregador ([`models/Main.gaml`](models/Main.gaml), `load_from_dataset`, ativado por `use_dataset`/`dataset_slug`) instancia o mundo a partir desses arquivos. O caminho sintético (`load_random`) é preservado para os experimentos controlados.

---

## 5. Como rodar (GAMA)

1. Abrir [`models/Main.gaml`](models/Main.gaml) no GAMA.
2. Escolher um **experimento** (na árvore do editor):

| Experimento | Tipo | Para quê |
|---|---|---|
| **`main`** | GUI | **Comece por aqui — é só apertar play.** Já abre num filme real (`o-sol-nasce-depois-do-rio`) com os **imprevistos ligados** (ruído, clima e equipamento, em nível moderado). Visualização ao vivo: mapa, gráficos (inclusive "Imprevistos (cascata)") e monitores. Parâmetros agrupados: Dataset, Cenário, Diretor, AD, Atores, Ambiente, **Imprevistos**. |
| `calibration` | GUI | Painel de **tuning ao vivo** (sliders aplicados sem reiniciar). Mesmos defaults realistas do `main`; bom para ver na hora o efeito de mexer numa alavanca (ex.: subir a adversidade do clima → diárias sobem). |
| `validate_real_disrupt` | batch | **Validação externa**: roda filmes reais com imprevistos e compara as diárias com a realidade. |
| `oat_*` / `grid_*` | batch | **Suíte DoE** (*Design of Experiments*): varredura sistemática de cada parâmetro e de interações 2-fatores. |
| `validate_real`, `compare_strategies*`, `sensitivity_fatigue`, `stress_*` | batch/GUI | Experimentos auxiliares (estratégias, fadiga, casos extremos). |

> **Não precisa configurar nada** para ver o modelo novo: `main` e `calibration` já abrem com dataset real + imprevistos moderados. Todos os controles continuam editáveis — para o comportamento "otimista" (sem imprevistos), basta zerar os 4 knobs da categoria *Imprevistos*. O **clima** só atua em filmes com cenas de sol (`o-sol-nasce`, `a-hora-do-rei`, `ela-nao-volta`); para um teste mais rápido, troque para um filme menor como `nao-me-sinto-mais-sozinho`.

Testes unitários por agente: [`models/experiments/`](models/experiments/).

---

## 6. Saídas (logs) — `logs/`
Cada simulação que converge escreve **uma linha** por arquivo (append):
- **`experiments.csv`** — o artefato de análise do DoE: ~69 colunas = **fatores** (parâmetros) + **respostas** (diárias, ciclos, planos/dia, takes/cena, qualidade média/min/max/desvio, picos de fadiga, abortos por causa, falhas, etc.). Uma `run_tag` identifica o experimento.
- `real_vs_sim.csv` — comparação diárias reais × simuladas por filme.
- `actors.csv` — fadiga por ator. `comparison.csv` — resumo por filme.
- `metrics.csv`, `summary.txt`, `events.jsonl` — métricas e autópsia da última run.

---

## 7. Mapa de arquivos
```
FilmSim/
├── models/
│   ├── Main.gaml              ← globais, carregadores (real/sintético), TODOS os experimentos
│   ├── species/               ← um arquivo por agente (lógica BDI)
│   │   ├── AssistantDirector.gaml   (escalonamento, wrap, interrupção)
│   │   ├── Director.gaml             (qualidade do take, régua, NG)
│   │   ├── Actor.gaml                (fadiga, desempenho, prontidão)
│   │   ├── DP.gaml / Runner.gaml / CostumeDesigner.gaml / CrewMember.gaml
│   │   ├── Environment.gaml          (clima, dia/noite, refeição, imprevistos)
│   │   ├── Logger.gaml               (escrita dos CSVs)
│   │   └── FilmSet / Scene / CostumeItem  (entidades)
│   └── experiments/           ← testes unitários por agente
├── includes/globals.gaml      ← o blackboard (variáveis bb_*) + parâmetros globais
└── logs/                      ← saídas CSV
dataset/ordens-do-dia/         ← 13 filmes reais (ordens do dia + figurinos)
docs/                          ← TCC (exemplo-tcc.tex), síntese de resultados, diagramas
```

---