/**
* Name: Logger
* Author: rafae
* Description: Agente central de registro da simulação. Guarda três arquivos em
*              FilmSim/logs/: um com uma linha por evento, um com fotos periódicas
*              do estado e um relatório final. Também acumula linhas de comparação
*              entre execuções e do experimento. Os outros agentes chamam suas
*              ações para registrar o que acontece.
*/

model Logger

import "Scene.gaml"
import "Actor.gaml"
import "CostumeItem.gaml"
import "Runner.gaml"
import "../../includes/globals.gaml"

species Logger {
    string events_path <- "../logs/events.jsonl";
    string metrics_path <- "../logs/metrics.csv";
    string summary_path <- "../logs/summary.txt";
    string comparison_path <- "../logs/comparison.csv";
    string actors_path <- "../logs/actors.csv";
    string experiments_path <- "../logs/experiments.csv";

    int metrics_interval <- 60;

    // Contadores agregados que alimentam o relatório
    int total_take_evaluated <- 0;
    int total_takes_accepted <- 0;
    int total_takes_rejected <- 0;
    int total_takes_forced <- 0;
    int total_takes_experimental_retry <- 0;
    int total_takes_aborted <- 0;
    int aborts_meal <- 0;
    int aborts_equipment <- 0;
    int aborts_noise <- 0;
    int total_force_accept_ad <- 0;
    int total_items_dropped <- 0;
    int total_items_forgotten <- 0;
    int total_items_delivered <- 0;
    int total_runner_trips <- 0;
    int total_audit_flags <- 0;
    int total_scenes_skipped_planning <- 0;
    int total_weather_changes <- 0;
    int total_meal_breaks <- 0;
    int total_equipment_failures <- 0;
    int total_exhaustion_episodes <- 0;

    // Contadores do experimento
    int total_wrap_hard_stop <- 0;
    int total_wrap_work_done <- 0;
    int total_wrap_protect_crew <- 0;
    int total_wrap_push_overtime <- 0;
    int total_rest_calls <- 0;
    int total_wait_calls <- 0;
    int total_accept_under_relief <- 0;
    int total_scene_interrupts <- 0;

    bool summary_written <- false;

    // Cria os arquivos de log e grava os cabeçalhos no começo da simulação.
    init {
        float _mt <- gama.machine_time;
        int _uid <- int(_mt - 100000000.0 * floor(_mt / 100000000.0));
        events_path <- "../logs/events/" + bb_run_tag + "_s" + int(bb_seed_used)
            + "_" + _uid + ".jsonl";
        save "{\"cycle\":0,\"hour\":6,\"minute\":0,\"type\":\"simulation_start\""
            + ",\"run_tag\":\"" + bb_run_tag + "\""
            + ",\"seed\":" + bb_seed_used
            + ",\"film\":\"" + bb_film_slug + "\""
            + ",\"lambda_f\":" + bb_p_lambda_f
            + ",\"lambda_r\":" + bb_p_lambda_r
            + ",\"quality_threshold\":" + bb_p_quality_threshold
            + ",\"experimentalism\":" + bb_p_experimentalism
            + ",\"plan_setup\":" + bb_p_plan_setup
            + ",\"strategy\":\"" + bb_p_strategy + "\""
            + ",\"noise_resetup\":" + bb_p_noise_resetup
            + ",\"weather_adversity\":" + bb_p_weather_adversity
            + ",\"equip_severe\":" + bb_p_equip_severe
            + "}\n"
            to: events_path format: "text" rewrite: true;
        save "cycle,hour,minute,phase,scene_id,takes,weather,daylight,meal,equip_ok,tech_q,ad_pressure,fatigue_avg,fatigue_max,scenes_done,items_forgotten,items_delivered\n"
            to: metrics_path format: "text" rewrite: true;
        save "===== SIMULAÇÃO INICIADA (relatório será escrito ao final) =====\n"
            to: summary_path format: "text" rewrite: true;
    }

    // Escreve uma linha de evento no arquivo; é usada por todas as outras ações.
    action log_event(string type_name, string extra) {
        string line <- "{\"cycle\":" + cycle
            + ",\"hour\":" + bb_hour
            + ",\"minute\":" + bb_minute
            + ",\"type\":\"" + type_name + "\""
            + ((extra = "") ? "" : ("," + extra))
            + "}";
        save (line + "\n") to: events_path format: "text" rewrite: false;
    }

    // Registra a avaliação de um take e atualiza os contadores de aceite/rejeição.
    action log_take_evaluated(int scene_id, int take_num, float q, float threshold,
                               string result, float fat_avg, bool force, bool exp_retry,
                               bool reined_in) {
        total_take_evaluated <- total_take_evaluated + 1;
        if (result = "accepted") { total_takes_accepted <- total_takes_accepted + 1; }
        if (result = "rejected_quality") { total_takes_rejected <- total_takes_rejected + 1; }
        if (force) { total_takes_forced <- total_takes_forced + 1; }
        if (exp_retry) { total_takes_experimental_retry <- total_takes_experimental_retry + 1; }

        string extra <- "\"scene\":" + scene_id
            + ",\"take\":" + take_num
            + ",\"q\":" + (q with_precision 3)
            + ",\"threshold\":" + (threshold with_precision 2)
            + ",\"result\":\"" + result + "\""
            + ",\"fatigue_avg\":" + (fat_avg with_precision 3)
            + ",\"force\":" + force
            + ",\"experimental_retry\":" + exp_retry
            + ",\"reined_in_by_ad\":" + reined_in;
        do log_event("take_evaluated", extra);
    }

    // Registra um take interrompido no meio por refeição, falha ou ruído.
    action log_take_aborted(int scene_id, string reason, int lost_seconds) {
        total_takes_aborted <- total_takes_aborted + 1;
        if (reason = "meal")      { aborts_meal <- aborts_meal + 1; }
        if (reason = "equipment") { aborts_equipment <- aborts_equipment + 1; }
        if (reason = "noise")     { aborts_noise <- aborts_noise + 1; }
        string extra <- "\"scene\":" + scene_id
            + ",\"reason\":\"" + reason + "\""
            + ",\"lost_seconds\":" + lost_seconds;
        do log_event("take_aborted", extra);
    }

    // Registra quando o AD aprova a cena por perder a paciência com as repetições.
    action log_ad_force_accept(int scene_id, int takes, int best_take, float best_q,
                                int difficulty, string scene_env, int giveups) {
        total_force_accept_ad <- total_force_accept_ad + 1;
        string extra <- "\"scene\":" + scene_id
            + ",\"best_take\":" + best_take
            + ",\"best_q\":" + (best_q with_precision 3)
            + ",\"giveups\":" + giveups
            + ",\"by\":\"AD_patience\"";
        do log_event("scene_force_accepted", extra);
        do log_scene_approved(scene_id, takes, best_take, best_q, difficulty, scene_env);
    }

    // Registra a aprovação de uma cena.
    action log_scene_approved(int scene_id, int total_takes, int best_take, float best_q,
                               int difficulty, string scene_env) {
        string extra <- "\"scene\":" + scene_id
            + ",\"total_takes\":" + total_takes
            + ",\"best_take\":" + best_take
            + ",\"best_q\":" + (best_q with_precision 3)
            + ",\"difficulty\":" + difficulty
            + ",\"environment\":\"" + scene_env + "\"";
        do log_event("scene_approved", extra);
    }

    // Registra o início de uma diária de filmagem.
    action log_day_started(int planned, int total_scenes) {
        string extra <- "\"planned\":" + planned
            + ",\"total_remaining\":" + total_scenes;
        do log_event("day_started", extra);
    }

    // Registra uma cena que foi pulada no planejamento.
    action log_scene_skipped(int scene_id, string reason, string detail) {
        total_scenes_skipped_planning <- total_scenes_skipped_planning + 1;
        string extra <- "\"scene\":" + scene_id
            + ",\"reason\":\"" + reason + "\""
            + ",\"detail\":\"" + detail + "\"";
        do log_event("scene_skipped", extra);
    }

    // Registra a troca de cena e o set para onde a produção se moveu.
    action log_scene_transition(int scene_id, string set_name, int difficulty, string scene_env) {
        string extra <- "\"scene\":" + scene_id
            + ",\"set\":\"" + set_name + "\""
            + ",\"difficulty\":" + difficulty
            + ",\"environment\":\"" + scene_env + "\"";
        do log_event("scene_transition", extra);
    }

    // Registra quando o figurinista deixa um item para trás sem perceber.
    action log_item_dropped(string item_name, int importance, string at_set, float prob) {
        total_items_dropped <- total_items_dropped + 1;
        string extra <- "\"item\":\"" + item_name + "\""
            + ",\"importance\":" + importance
            + ",\"left_at\":\"" + at_set + "\""
            + ",\"drop_prob\":" + (prob with_precision 3);
        do log_event("item_dropped", extra);
    }

    // Registra quando a auditoria detecta um item faltando para a cena.
    action log_item_forgotten(string item_name, int importance, string at_set, int scene_id) {
        total_items_forgotten <- total_items_forgotten + 1;
        total_audit_flags <- total_audit_flags + 1;
        string extra <- "\"item\":\"" + item_name + "\""
            + ",\"importance\":" + importance
            + ",\"at_set\":\"" + at_set + "\""
            + ",\"needed_for_scene\":" + scene_id;
        do log_event("item_forgotten", extra);
    }

    // Registra o resumo de uma auditoria de itens da cena.
    action log_audit(int scene_id, int required, int missing) {
        string extra <- "\"scene\":" + scene_id
            + ",\"required\":" + required
            + ",\"missing\":" + missing;
        do log_event("audit_completed", extra);
    }

    // Registra quando o Runner pega itens em um set.
    action log_runner_pickup(int n_items, int opportunistic, string at_set, string target_item) {
        string extra <- "\"n_items\":" + n_items
            + ",\"opportunistic\":" + opportunistic
            + ",\"at_set\":\"" + at_set + "\""
            + ",\"target_item\":\"" + target_item + "\"";
        do log_event("runner_pickup", extra);
    }

    // Registra a entrega de itens pelo Runner.
    action log_runner_delivery(int n_items, string at_set) {
        total_items_delivered <- total_items_delivered + n_items;
        total_runner_trips <- total_runner_trips + 1;
        string extra <- "\"n_items\":" + n_items
            + ",\"at_set\":\"" + at_set + "\"";
        do log_event("runner_delivery", extra);
    }

    // Registra uma mudança de clima.
    action log_weather_change(string from_w, string to_w) {
        total_weather_changes <- total_weather_changes + 1;
        string extra <- "\"from\":\"" + from_w + "\""
            + ",\"to\":\"" + to_w + "\"";
        do log_event("weather_change", extra);
    }

    // Registra uma mudança na luz natural.
    action log_daylight_change(string from_l, string to_l) {
        string extra <- "\"from\":\"" + from_l + "\""
            + ",\"to\":\"" + to_l + "\"";
        do log_event("daylight_change", extra);
    }

    // Registra o início ou o fim de uma pausa de refeição.
    action log_meal_break(string state, string which) {
        if (state = "start") {
            total_meal_breaks <- total_meal_breaks + 1;
        }
        string extra <- "\"state\":\"" + state + "\""
            + ",\"which\":\"" + which + "\"";
        do log_event("meal_break", extra);
    }

    // Registra uma falha ou o conserto de equipamento.
    action log_equipment_failure(string state, int repair_cycles) {
        if (state = "failure") {
            total_equipment_failures <- total_equipment_failures + 1;
        }
        string extra <- "\"state\":\"" + state + "\""
            + ",\"repair_cycles\":" + repair_cycles;
        do log_event("equipment", extra);
    }

    // Registra quando um ator chega à exaustão.
    action log_exhaustion(string actor_name, float fat) {
        total_exhaustion_episodes <- total_exhaustion_episodes + 1;
        string extra <- "\"actor\":\"" + actor_name + "\""
            + ",\"fatigue\":" + (fat with_precision 3);
        do log_event("actor_exhausted", extra);
    }

    // Registra a decisão do AD de encerrar a diária e o motivo dela.
    action log_wrap_decision(string reason) {
        if (reason = "hard_stop")     { total_wrap_hard_stop     <- total_wrap_hard_stop + 1; }
        if (reason = "work_done")     { total_wrap_work_done     <- total_wrap_work_done + 1; }
        if (reason = "protect_crew")  { total_wrap_protect_crew  <- total_wrap_protect_crew + 1; }
        if (reason = "push_overtime") { total_wrap_push_overtime <- total_wrap_push_overtime + 1; }
        do log_event("wrap_decision", "\"reason\":\"" + reason + "\"");
    }

    // Grava periodicamente uma foto do estado atual no CSV de métricas.
    reflex periodic_metrics when: (cycle mod metrics_interval) = 0 and cycle > 0 {
        int sc_done <- length(Scene where each.is_approved);
        int items_fg <- length(CostumeItem where each.forgotten);
        int items_del <- empty(Runner) ? 0 : sum(Runner collect each.items_fetched_total);
        float fat_avg <- empty(Actor) ? 0.0 : mean(Actor collect each.fatigue);
        float fat_max <- empty(Actor) ? 0.0 : max(Actor collect each.fatigue);
        int current_scene_id <- bb_current_scene != nil ? bb_current_scene.id : -1;
        int current_scene_takes <- bb_current_scene != nil ? bb_current_scene.takes_count : 0;

        string row <- "" + cycle + "," + bb_hour + "," + bb_minute + "," + bb_phase
            + "," + current_scene_id + "," + current_scene_takes
            + "," + bb_weather + "," + bb_daylight
            + "," + bb_on_meal_break + "," + bb_equipment_ok
            + "," + (bb_technical_quality with_precision 3)
            + "," + (bb_ad_pressure with_precision 3)
            + "," + (fat_avg with_precision 3)
            + "," + (fat_max with_precision 3)
            + "," + sc_done + "," + items_fg + "," + items_del;
        save (row + "\n") to: metrics_path format: "text" rewrite: false;
    }

    // Detecta quando todas as cenas foram aprovadas e dispara os relatórios finais.
    reflex check_completion when:
        (not summary_written)
        and cycle > 100
        and (length(Scene where each.is_approved) = length(Scene))
        and (length(Scene) > 0) {
        do write_summary;
        do append_comparison_row;
        do append_actor_rows;
        do append_experiment_row;
        summary_written <- true;
        write "Logger: relatório final escrito em " + summary_path;
    }

    // Anexa ao CSV comparativo uma linha com o resumo desta execução.
    action append_comparison_row {
        list<Scene> approved <- Scene where each.is_approved;
        int sc_done <- length(approved);
        float avg_takes <- (sc_done > 0) ? mean(approved collect float(each.takes_count)) : 0.0;
        float avg_q <- (sc_done > 0) ? mean(approved collect each.best_quality) : 0.0;
        float fat_final <- empty(Actor) ? 0.0 : mean(Actor collect each.fatigue);
        float end_h <- bb_hour + bb_minute / 60.0;

        string row <- bb_film_slug
            + "," + bb_scheduling_strategy
            + "," + bb_seed_used
            + "," + bb_day_count
            + "," + cycle
            + "," + (end_h with_precision 2)
            + "," + sc_done
            + "," + (avg_takes with_precision 2)
            + "," + (avg_q with_precision 3)
            + "," + (fat_final with_precision 3)
            + "," + total_takes_rejected
            + "," + total_takes_experimental_retry
            + "," + total_scenes_skipped_planning
            + "," + total_items_dropped
            + "," + total_items_forgotten
            + "," + total_runner_trips
            + "," + total_weather_changes
            + "," + total_equipment_failures
            + "," + (empty(Actor) ? 0.0 : first(Actor).lambda_fatigue);
        save (row + "\n") to: comparison_path format: "text" rewrite: false;
    }

    // Anexa uma linha por ator ao CSV de fadiga, cruzando cansaço e carga de trabalho.
    action append_actor_rows {
        float lf <- empty(Actor) ? 0.0 : first(Actor).lambda_fatigue;
        loop a over: list(Actor) {
            list<Scene> my_scenes <- Scene where (a.acted_scene_ids contains each.id);
            float avg_diff <- empty(my_scenes) ? 0.0 : mean(my_scenes collect float(each.difficulty));
            string row <- bb_film_slug
                + ",\"" + a.name + "\""
                + "," + length(a.acted_scene_ids)
                + "," + ((a.acting_seconds / 60.0) with_precision 1)
                + "," + (a.peak_fatigue with_precision 3)
                + "," + (a.fatigue with_precision 3)
                + "," + a.exhaustion_episodes
                + "," + (avg_diff with_precision 2)
                + "," + lf;
            save (row + "\n") to: actors_path format: "text" rewrite: false;
        }
    }

    // Anexa ao CSV do experimento uma linha com os parâmetros usados e os resultados desta run.
    action append_experiment_row {
        list<Scene> approved <- Scene where each.is_approved;
        int sc_done <- length(approved);
        int sc_total <- length(Scene);
        float end_h <- bb_hour + bb_minute / 60.0;
        float avg_takes <- (sc_done > 0) ? mean(approved collect float(each.takes_count)) : 0.0;
        float avg_q <- (sc_done > 0) ? mean(approved collect each.best_quality) : 0.0;
        list<float> qs <- approved collect each.best_quality;
        float q_min <- empty(qs) ? 0.0 : min(qs);
        float q_max <- empty(qs) ? 0.0 : max(qs);
        float q_sd  <- (length(qs) > 1) ? standard_deviation(qs) : 0.0;
        float fat_final <- empty(Actor) ? 0.0 : mean(Actor collect each.fatigue);
        float peak_fat <- empty(Actor) ? 0.0 : max(Actor collect each.peak_fatigue);
        float mean_peak <- empty(Actor) ? 0.0 : mean(Actor collect each.peak_fatigue);
        int   n_spent <- empty(Actor) ? 0 : (Actor count each.is_spent);
        int   real_max_cast <- empty(Scene) ? 0 : max(Scene collect length(each.actors));
        int   nb_sets_used <- length(remove_duplicates((Scene where (each.target_set != nil)) collect each.target_set));
        float planos_day <- sc_done / float(max(1, bb_day_count));
        float lf <- empty(Actor) ? 0.0 : first(Actor).lambda_fatigue;
        float lr <- empty(Actor) ? 0.0 : first(Actor).lambda_recovery;
        float lib <- empty(Actor) ? 0.0 : first(Actor).lambda_idle_bonus;

        string row <- bb_run_tag
            + "," + bb_film_slug
            + "," + bb_seed_used
            + "," + bb_scheduling_strategy
            + "," + lf
            + "," + lr
            + "," + lib
            + "," + bb_p_quality_threshold
            + "," + bb_p_experimentalism
            + "," + bb_p_max_takes
            + "," + bb_p_intertake_min
            + "," + bb_p_intertake_max
            + "," + bb_p_diff_cooldown
            + "," + bb_p_plan_setup
            + "," + bb_p_crew_exhaustion
            + "," + bb_p_soft_wrap_offset
            + "," + bb_p_noise_ext
            + "," + bb_p_noise_int
            + "," + nb_sets_used
            + "," + sc_total
            + "," + length(Actor)
            + "," + real_max_cast
            + "," + bb_ext_sunny_required_prob
            + "," + bb_night_scene_frac
            + "," + bb_difficulty_bias
            + "," + bb_day_count
            + "," + cycle
            + "," + (end_h with_precision 2)
            + "," + sc_total
            + "," + sc_done
            + "," + (planos_day with_precision 2)
            + "," + (avg_takes with_precision 2)
            + "," + (avg_q with_precision 3)
            + "," + (peak_fat with_precision 3)
            + "," + (mean_peak with_precision 3)
            + "," + (fat_final with_precision 3)
            + "," + total_exhaustion_episodes
            + "," + n_spent
            + "," + total_takes_accepted
            + "," + total_takes_rejected
            + "," + total_takes_forced
            + "," + total_takes_experimental_retry
            + "," + total_force_accept_ad
            + "," + total_accept_under_relief
            + "," + total_scene_interrupts
            + "," + total_takes_aborted
            + "," + aborts_meal
            + "," + aborts_equipment
            + "," + aborts_noise
            + "," + total_wrap_hard_stop
            + "," + total_wrap_work_done
            + "," + total_wrap_protect_crew
            + "," + total_wrap_push_overtime
            + "," + total_rest_calls
            + "," + total_wait_calls
            + "," + total_scenes_skipped_planning
            + "," + total_items_dropped
            + "," + total_items_forgotten
            + "," + total_items_delivered
            + "," + total_runner_trips
            + "," + total_weather_changes
            + "," + total_meal_breaks
            + "," + total_equipment_failures
            + "," + (q_min with_precision 3)
            + "," + (q_max with_precision 3)
            + "," + (q_sd with_precision 3)
            + "," + bb_p_noise_resetup
            + "," + bb_p_weather_adversity
            + "," + bb_p_equip_severe
            + "," + string(bb_ad_items_aware);
        save (row + "\n") to: experiments_path format: "text" rewrite: false;
    }

    // Monta e grava o relatório final com o resumo de cenas, atores e produção.
    action write_summary {
        int sc_done <- length(Scene where each.is_approved);
        int sc_total <- length(Scene);

        string cenas_block <- "Aprovadas: " + sc_done + " / " + sc_total + "\n";
        if (sc_done > 0) {
            list<Scene> approved <- Scene where each.is_approved;
            float avg_takes <- mean(approved collect float(each.takes_count));
            float max_takes <- max(approved collect each.takes_count);
            float avg_q <- mean(approved collect (float(each.quality) / 100.0));
            float avg_best_q <- mean(approved collect each.best_quality);
            cenas_block <- cenas_block
                + "Takes médios por cena: " + (avg_takes with_precision 1) + "\n"
                + "Takes máximos numa cena: " + int(max_takes) + "\n"
                + "Qualidade média (best_take gravado): " + (avg_q with_precision 3) + "\n"
                + "Qualidade média best_quality direta: " + (avg_best_q with_precision 3) + "\n";
        }

        string atores_block <- "";
        if (not empty(Actor)) {
            atores_block <-
                  "Fadiga média final: " + (mean(Actor collect each.fatigue) with_precision 3) + "\n"
                + "Fadiga máxima final: " + (max(Actor collect each.fatigue) with_precision 3) + "\n"
                + "Episódios de exaustão (cruzou 0.75): " + total_exhaustion_episodes + "\n";
        }

        string report <- "===== RELATÓRIO DA SIMULAÇÃO =====\n"
            + "Ciclos totais: " + cycle + "\n"
            + "Diárias de filmagem: " + bb_day_count + "\n"
            + "Hora final: " + bb_hour + "h" + (bb_minute < 10 ? "0" : "") + bb_minute + "\n"
            + "\n--- CENAS ---\n" + cenas_block
            + "\n--- ATORES ---\n" + atores_block
            + "\n--- DIRETOR ---\n"
            + "Takes avaliados: " + total_take_evaluated + "\n"
            + "  aceitos: " + total_takes_accepted + "\n"
            + "  rejeitados por qualidade: " + total_takes_rejected + "\n"
            + "  aceitos forçados (max_takes): " + total_takes_forced + "\n"
            + "  retry experimental: " + total_takes_experimental_retry + "\n"
            + "  takes abortados/NG: " + total_takes_aborted
                + " (refeição=" + aborts_meal
                + ", equipamento=" + aborts_equipment
                + ", ruído=" + aborts_noise + ")\n"
            + "\n--- AD ---\n"
            + "Estratégia de escalonamento: " + bb_scheduling_strategy + "\n"
            + "Cenas puladas no planejamento (clima/luz): " + total_scenes_skipped_planning + "\n"
            + "Cenas aceitas por paciência esgotada (AD): " + total_force_accept_ad + "\n"
            + "\n--- FIGURINISTA + RUNNER ---\n"
            + "Itens dropados pelo Designer ao sair: " + total_items_dropped + "\n"
            + "Itens flagados pela auditoria (forgotten): " + total_items_forgotten + "\n"
            + "Itens entregues pelo Runner: " + total_items_delivered + "\n"
            + "Viagens do Runner: " + total_runner_trips + "\n"
            + "Itens forgotten pendentes ainda em algum set: " + length(CostumeItem where each.forgotten) + "\n"
            + "\n--- ENVIRONMENT ---\n"
            + "Trocas de clima: " + total_weather_changes + "\n"
            + "Pausas de refeição: " + total_meal_breaks + "\n"
            + "Falhas de equipamento: " + total_equipment_failures + "\n"
            + "==================================\n";

        save report to: summary_path format: "text" rewrite: true;
    }
}
