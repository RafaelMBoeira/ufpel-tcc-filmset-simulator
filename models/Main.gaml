/**
* Name: Main
* Author: rafae
* Description: Simulação completa com todos os agentes rodando juntos. A cada
*              dia de filmagem o AD monta o plano, chama a equipe e os atores ao
*              set, o set se prepara, o Diretor avalia os takes e aceita ou pede
*              para refazer. Em paralelo o ambiente muda o clima, a luz e as
*              pausas, o figurinista pode esquecer itens e o runner vai buscá-los.
*/

model Main

import "species/FilmSet.gaml"
import "species/Scene.gaml"
import "species/CrewMember.gaml"
import "species/Actor.gaml"
import "species/CostumeItem.gaml"
import "species/CostumeDesigner.gaml"
import "species/Director.gaml"
import "species/DP.gaml"
import "species/Runner.gaml"
import "species/Environment.gaml"
import "species/AssistantDirector.gaml"
import "species/Logger.gaml"
import "../includes/globals.gaml"

global {
    float main_seed <- 42.0;

    geometry shape <- square(125);

    // Parâmetros do cenário
    int nb_sets <- 6;
    int nb_scenes <- 18;
    int nb_crew <- 3;
    int nb_actors <- 6;
    int max_cast <- 3;
    int items_per_scene_specific <- 2;
    int nb_shared_items <- 12;
    float ext_sunny_required_prob <- 0.4;

    int main_max_takes <- 50;

    int main_intertake_min <- 60;
    int main_intertake_max <- 300;
    float main_difficulty_cooldown_factor <- 0.20;

    float main_quality_threshold <- 0.70;
    float main_experimentalism <- 0.3;

    // Espalhamento da qualidade por dificuldade e talento dos atores
    float main_difficulty_quality_penalty <- 0.2;
    float main_difficulty_bar_slope <- 0.025;
    float main_skill_min <- 0.6;
    float main_skill_max <- 1.0;
    float main_performance_sigma <- 0.08;

    string main_scheduling_strategy <- "adaptive";

    float main_lambda_fatigue <- 0.0004;

    float main_lambda_recovery <- 0.00007;
    float main_lambda_idle_bonus <- 3.3;

    float main_presence_intensity <- 0.03;
    float main_lambda_overnight <- 0.00002;

    float main_crew_exhaustion <- 0.6;

    int main_day_soft_wrap_offset <- 2;

    float main_accept_margin <- 0.2;

    int main_plan_setup_base <- 0;

    float main_noise_prob_ext <- 0.0005;
    float main_noise_prob_int <- 0.0001;

    // Severidade dos imprevistos
    int main_noise_resetup_secs <- 0;
    float main_weather_adversity <- 0.0;
    float main_equip_severe_frac <- 0.0;
    float main_equipment_failure_prob <- 0.00005;

    float main_disruption_level <- 0.0;

    bool main_ext_rain_sensitive <- false;

    bool main_ad_items_aware <- false;

    float main_set_spacing <- 35.0;

    // Rótulo e forma do cenário sintético
    string run_tag <- "baseline";
    float night_scene_frac <- 0.0;
    float difficulty_bias <- 0.0;

    // Loader de dataset (cenários reais)
    bool use_dataset <- false;
    string dataset_slug <- "a-hora-do-rei";
    string dataset_dir <- "../../dataset/ordens-do-dia/";

    map<string,int> dataset_crew_count <- [
        "a-hora-do-rei"::1, "eclipse"::3, "el-canto-del-urutau"::2, "ela-nao-volta"::1,
        "find-the-x"::1, "ha-tempos-nao-vejo-minha-mae"::2, "nada-de-ordinario-dias-comuns"::10,
        "nao-me-sinto-mais-sozinho"::1, "o-sol-nasce-depois-do-rio"::6, "purgatorio"::8,
        "travessia"::6, "trazpasar"::19, "vestigios"::24 ];

    int chart_refresh_cycles <- 30;
    int chart_window_min <- 30;

    bool live_params <- false;

    // Reaplica os parâmetros de comportamento aos agentes durante a simulação.
    reflex sync_live_params when: live_params {
        ask Actor {
            lambda_fatigue <- myself.main_lambda_fatigue;
            lambda_recovery <- myself.main_lambda_recovery;
            lambda_idle_bonus <- myself.main_lambda_idle_bonus;
            presence_intensity <- myself.main_presence_intensity;
            lambda_overnight <- myself.main_lambda_overnight;
        }
        ask Director {
            quality_threshold <- myself.main_quality_threshold;
            experimentalism <- myself.main_experimentalism;
            difficulty_quality_penalty <- myself.main_difficulty_quality_penalty;
            difficulty_bar_slope <- myself.main_difficulty_bar_slope;
            noise_resetup_secs <- myself.main_noise_resetup_secs;
            max_takes_per_scene <- myself.main_max_takes;
            inter_take_cooldown_min <- myself.main_intertake_min;
            inter_take_cooldown_max <- myself.main_intertake_max;
            difficulty_cooldown_factor <- myself.main_difficulty_cooldown_factor;
        }
        ask AssistantDirector {
            plan_setup_base <- myself.main_plan_setup_base;
            crew_exhaustion_level <- myself.main_crew_exhaustion;
            day_soft_wrap_offset <- myself.main_day_soft_wrap_offset;
            accept_margin <- myself.main_accept_margin;
            scheduling_strategy <- myself.main_scheduling_strategy;
        }
        ask Environment {
            noise_prob_ext <- myself.main_noise_prob_ext;
            noise_prob_int <- myself.main_noise_prob_int;
            weather_adversity <- myself.main_weather_adversity;
            equip_severe_frac <- myself.main_equip_severe_frac;
            equipment_failure_prob <- myself.main_equipment_failure_prob;
        }
    }

    // Prepara a semente, deriva a severidade dos imprevistos e monta o mundo.
    init {
        seed <- main_seed;
        bb_seed_used <- main_seed;

        if (main_disruption_level > 0.0) {
            main_noise_resetup_secs <- int(main_disruption_level * 600);
            main_weather_adversity <- main_disruption_level * 0.4;
            main_equip_severe_frac <- main_disruption_level * 0.5;
        }

        bb_run_tag <- run_tag;
        bb_night_scene_frac <- night_scene_frac;
        bb_difficulty_bias <- difficulty_bias;
        bb_ext_sunny_required_prob <- ext_sunny_required_prob;
        bb_p_quality_threshold <- main_quality_threshold;
        bb_p_experimentalism <- main_experimentalism;
        bb_p_max_takes <- main_max_takes;
        bb_p_intertake_min <- main_intertake_min;
        bb_p_intertake_max <- main_intertake_max;
        bb_p_diff_cooldown <- main_difficulty_cooldown_factor;
        bb_p_plan_setup <- main_plan_setup_base;
        bb_p_crew_exhaustion <- main_crew_exhaustion;
        bb_p_soft_wrap_offset <- main_day_soft_wrap_offset;
        bb_p_noise_ext <- main_noise_prob_ext;
        bb_p_noise_int <- main_noise_prob_int;
        bb_p_noise_resetup <- main_noise_resetup_secs;
        bb_p_weather_adversity <- main_weather_adversity;
        bb_p_equip_severe <- main_equip_severe_frac;
        bb_p_lambda_f <- main_lambda_fatigue;
        bb_p_lambda_r <- main_lambda_recovery;
        bb_p_idle_bonus <- main_lambda_idle_bonus;
        bb_p_strategy <- main_scheduling_strategy;
        bb_ext_rain_sensitive <- main_ext_rain_sensitive;
        bb_ad_items_aware <- main_ad_items_aware;

        create Logger number: 1;

        if (use_dataset) {
            do load_from_dataset;
        } else {
            do load_random;
        }
    }

    // Cria o mundo com cenas, sets, atores e equipe gerados aleatoriamente.
    action load_random {
        create FilmSet number: nb_sets {
            name <- "SET_" + string(index);
            set_size <- rnd(1, 3);
            staff_size <- nb_crew + 2;
            int col <- index mod 3;
            int row <- index div 3;
            location <- {25 + col * myself.main_set_spacing, 28 + row * myself.main_set_spacing};
        }

        create Scene number: nb_scenes {
            id <- index;
            difficulty <- min(5, max(1, rnd(1, 5) + int(round(myself.difficulty_bias))));
            duration <- rnd(60, 180);
            expected_shooting_time <- duration + rnd(30, 60);
            time_period <- index mod 3;
            target_set <- FilmSet[index mod nb_sets];
            environment <- flip(0.5) ? "INT" : "EXT";
            if (environment = "EXT") {
                bool force_night <- flip(myself.night_scene_frac);
                required_light <- (force_night or time_period = 2) ? "night" : "day";
                if (flip(myself.ext_sunny_required_prob)) {
                    required_weather <- "sunny";
                }
            }
        }

        loop s over: list(Scene) {
            if (s.target_set != nil) {
                add s to: s.target_set.scenes;
            }
        }

        create CrewMember number: nb_crew {
            name <- "Crew_" + string(index);
            home_location <- {5 + rnd(8.0), 8 + index * 4.0};
            location <- home_location;
            has_home <- true;
        }

        create Actor number: nb_actors {
            name <- "Ator_" + string(index);
            home_location <- {6.0 + index * 88.0 / max(1, nb_actors - 1), 94.0};
            location <- home_location;
            has_home <- true;
            lambda_fatigue <- myself.main_lambda_fatigue;
            lambda_recovery <- myself.main_lambda_recovery;
            lambda_idle_bonus <- myself.main_lambda_idle_bonus;
            presence_intensity <- myself.main_presence_intensity;
            lambda_overnight <- myself.main_lambda_overnight;
            skill_level <- rnd(myself.main_skill_min, myself.main_skill_max);
            performance_sigma <- myself.main_performance_sigma;
        }
        loop s over: list(Scene) {
            int cast_size <- rnd(1, min(nb_actors, max_cast));
            s.actors <- cast_size among list(Actor);
        }
        loop a over: list(Actor) {
            if (empty(Scene where (each.actors contains a))) {
                Scene s <- one_of(Scene);
                add a to: s.actors;
            }
        }

        create Director number: 1 {
            name <- "Diretor";
            home_location <- {2.0, 50.0};
            location <- home_location;
            has_home <- true;
            max_takes_per_scene <- myself.main_max_takes;
            inter_take_cooldown_min <- myself.main_intertake_min;
            inter_take_cooldown_max <- myself.main_intertake_max;
            difficulty_cooldown_factor <- myself.main_difficulty_cooldown_factor;
            quality_threshold <- myself.main_quality_threshold;
            experimentalism <- myself.main_experimentalism;
            difficulty_quality_penalty <- myself.main_difficulty_quality_penalty;
            difficulty_bar_slope <- myself.main_difficulty_bar_slope;
            noise_resetup_secs <- myself.main_noise_resetup_secs;
        }

        create DP number: 1 {
            name <- "DP";
            home_location <- {2.0, 60.0};
            location <- home_location;
            has_home <- true;
        }

        create CostumeDesigner number: 1 {
            name <- "Figurinista";
            home_location <- {2.0, 70.0};
            location <- home_location;
            has_home <- true;
        }
        loop s over: list(Scene) {
            loop k from: 0 to: items_per_scene_specific - 1 {
                create CostumeItem {
                    item_name <- "F_S" + s.id + "_" + k;
                    importance <- rnd(1, 5);
                    required_for_scenes <- [s];
                    owner <- first(CostumeDesigner);
                    is_carried <- true;
                    add self to: first(CostumeDesigner).carried_items;
                }
            }
        }

        loop k from: 0 to: nb_shared_items - 1 {
            int n_scenes <- rnd(2, 4);
            list<Scene> chosen_scenes <- n_scenes among list(Scene);
            create CostumeItem {
                item_name <- "F_SHARED_" + k;
                importance <- rnd(2, 5);
                required_for_scenes <- chosen_scenes;
                owner <- first(CostumeDesigner);
                is_carried <- true;
                add self to: first(CostumeDesigner).carried_items;
            }
        }

        create Runner number: 1 {
            name <- "Runner";
            base_location <- (FilmSet[0]).location;
            home_location <- {2.0, 30.0};
            location <- home_location;
            has_home <- true;
        }

        create Environment number: 1 {
            location <- {78, 10};
            noise_prob_ext <- myself.main_noise_prob_ext;
            noise_prob_int <- myself.main_noise_prob_int;
            weather_adversity <- myself.main_weather_adversity;
            equip_severe_frac <- myself.main_equip_severe_frac;
            equipment_failure_prob <- myself.main_equipment_failure_prob;
        }

        create AssistantDirector number: 1 {
            name <- "AD";
            home_location <- {2.0, 40.0};
            location <- home_location;
            has_home <- true;
            scenes <- list(Scene);
            sets <- list(FilmSet);
            actors <- list(Actor);
            crew_members <- list(CrewMember);
            loop d over: list(Director)        { add d to: crew_members; }
            loop d over: list(DP)              { add d to: crew_members; }
            loop d over: list(CostumeDesigner) { add d to: crew_members; }
            scheduling_strategy <- myself.main_scheduling_strategy;
            crew_exhaustion_level <- myself.main_crew_exhaustion;
            day_soft_wrap_offset <- myself.main_day_soft_wrap_offset;
            accept_margin <- myself.main_accept_margin;
            plan_setup_base <- myself.main_plan_setup_base;
        }
    }

    // Monta o mundo a partir dos arquivos de um filme real: cada linha vira uma cena.
    action load_from_dataset {
        bb_film_slug <- dataset_slug;
        string base <- dataset_dir + dataset_slug;
        int crew_n <- (dataset_crew_count contains_key dataset_slug)
            ? max(1, dataset_crew_count[dataset_slug]) : nb_crew;

        matrix data <- matrix(csv_file(base + ".csv", ",", "\"", true));
        list<list<string>> rows <- [];
        loop rr over: rows_list(data) { add ((list(rr)) collect (string(each))) to: rows; }
        write "LOADER " + dataset_slug + ": " + length(rows) + " planos. 1ª linha="
            + (empty(rows) ? "VAZIO" : first(rows));

        list<string> loc_names <- [];
        loop r over: rows {
            string sn <- string(r[8]);
            if (sn != "" and not (loc_names contains sn)) { add sn to: loc_names; }
        }
        loop i from: 0 to: length(loc_names) - 1 {
            int col <- i mod 3;
            int row2 <- i div 3;
            create FilmSet {
                name <- loc_names[i];
                set_size <- rnd(1, 3);
                staff_size <- crew_n + 2;
                location <- {25 + col * myself.main_set_spacing, 28 + row2 * myself.main_set_spacing};
            }
        }
        map<string, FilmSet> set_by_name <- [];
        loop fs over: list(FilmSet) { set_by_name[fs.name] <- fs; }

        list<string> char_names <- [];
        loop r over: rows {
            loop nm over: tokenize(string(r[9]), ";") {
                if (nm != "" and not (char_names contains nm)) { add nm to: char_names; }
            }
        }
        int na <- length(char_names);
        loop i from: 0 to: na - 1 {
            create Actor {
                name <- char_names[i];
                home_location <- {6.0 + i * 88.0 / max(1, na - 1), 94.0};
                location <- home_location;
                has_home <- true;
                lambda_fatigue <- myself.main_lambda_fatigue;
                lambda_recovery <- myself.main_lambda_recovery;
                lambda_idle_bonus <- myself.main_lambda_idle_bonus;
                presence_intensity <- myself.main_presence_intensity;
                lambda_overnight <- myself.main_lambda_overnight;
                skill_level <- rnd(myself.main_skill_min, myself.main_skill_max);
                performance_sigma <- myself.main_performance_sigma;
            }
        }
        map<string, Actor> actor_by_name <- [];
        loop a over: list(Actor) { actor_by_name[a.name] <- a; }

        map<int, list<Scene>> scenes_by_group <- [];
        loop r over: rows {
            int sid <- int(r[0]);
            string env <- string(r[5]);
            string rl <- string(r[6]);
            string rw <- string(r[7]);
            if (env = "") { env <- "INT"; }
            if (rl = "") { rl <- "any"; }
            if (rl = "twilight") { rl <- "day"; }
            if (rw = "") { rw <- "any"; }
            int sgroup <- int(r[10]);
            FilmSet ts <- set_by_name[string(r[8])];
            list<Actor> cast <- [];
            loop nm over: tokenize(string(r[9]), ";") {
                Actor a <- actor_by_name[nm];
                if (a != nil and not (cast contains a)) { add a to: cast; }
            }
            create Scene returns: made {
                id <- sid;
                difficulty <- int(r[1]);
                duration <- int(r[2]);
                expected_shooting_time <- int(r[3]);
                time_period <- int(r[4]);
                environment <- env;
                required_light <- rl;
                required_weather <- rw;
                target_set <- ts;
                actors <- cast;
            }
            Scene s <- first(made);
            list<Scene> grp <- (scenes_by_group contains_key sgroup) ? scenes_by_group[sgroup] : [];
            add s to: grp;
            scenes_by_group[sgroup] <- grp;
            if (length(r) > 14 and string(r[14]) != "") { ds_shoot_day[sid] <- int(r[14]); }
        }
        loop s over: list(Scene) {
            if (s.target_set != nil) { add s to: s.target_set.scenes; }
        }

        create CrewMember number: crew_n {
            name <- "Crew_" + string(index);
            home_location <- {5 + rnd(8.0), 8 + index * 4.0};
            location <- home_location;
            has_home <- true;
        }

        create Director number: 1 {
            name <- "Diretor";
            home_location <- {2.0, 50.0};
            location <- home_location;
            has_home <- true;
            max_takes_per_scene <- myself.main_max_takes;
            inter_take_cooldown_min <- myself.main_intertake_min;
            inter_take_cooldown_max <- myself.main_intertake_max;
            difficulty_cooldown_factor <- myself.main_difficulty_cooldown_factor;
            quality_threshold <- myself.main_quality_threshold;
            experimentalism <- myself.main_experimentalism;
            difficulty_quality_penalty <- myself.main_difficulty_quality_penalty;
            difficulty_bar_slope <- myself.main_difficulty_bar_slope;
            noise_resetup_secs <- myself.main_noise_resetup_secs;
        }
        create DP number: 1 {
            name <- "DP";
            home_location <- {2.0, 60.0};
            location <- home_location;
            has_home <- true;
        }

        create CostumeDesigner number: 1 {
            name <- "Figurinista";
            home_location <- {2.0, 70.0};
            location <- home_location;
            has_home <- true;
        }
        int items_empty <- 0;
        matrix cdata <- matrix(csv_file(base + ".costumes.csv", ",", "\"", true));
        loop crow_raw over: rows_list(cdata) {
            list<string> crow <- (list(crow_raw)) collect (string(each));
            list<Scene> req <- [];
            loop g over: tokenize(string(crow[5]), ";") {
                int gi <- int(g);
                if (scenes_by_group contains_key gi) {
                    loop sc over: scenes_by_group[gi] {
                        if (not (req contains sc)) { add sc to: req; }
                    }
                }
            }
            if (empty(req)) { items_empty <- items_empty + 1; }
            create CostumeItem {
                item_name <- string(crow[1]);
                importance <- int(crow[3]);
                required_for_scenes <- req;
                owner <- first(CostumeDesigner);
                is_carried <- true;
                add self to: first(CostumeDesigner).carried_items;
            }
        }

        create Runner number: 1 {
            name <- "Runner";
            base_location <- (FilmSet[0]).location;
            home_location <- {2.0, 30.0};
            location <- home_location;
            has_home <- true;
        }
        create Environment number: 1 {
            location <- {78, 10};
            noise_prob_ext <- myself.main_noise_prob_ext;
            noise_prob_int <- myself.main_noise_prob_int;
            weather_adversity <- myself.main_weather_adversity;
            equip_severe_frac <- myself.main_equip_severe_frac;
            equipment_failure_prob <- myself.main_equipment_failure_prob;
        }
        create AssistantDirector number: 1 {
            name <- "AD";
            home_location <- {2.0, 40.0};
            location <- home_location;
            has_home <- true;
            scenes <- list(Scene);
            sets <- list(FilmSet);
            actors <- list(Actor);
            crew_members <- list(CrewMember);
            loop d over: list(Director)        { add d to: crew_members; }
            loop d over: list(DP)              { add d to: crew_members; }
            loop d over: list(CostumeDesigner) { add d to: crew_members; }
            scheduling_strategy <- myself.main_scheduling_strategy;
            crew_exhaustion_level <- myself.main_crew_exhaustion;
            day_soft_wrap_offset <- myself.main_day_soft_wrap_offset;
            accept_margin <- myself.main_accept_margin;
            plan_setup_base <- myself.main_plan_setup_base;
        }

        write "LOADER ok: sets=" + length(list(FilmSet)) + " atores=" + length(list(Actor))
            + " cenas=" + length(list(Scene)) + " itens=" + length(list(CostumeItem))
            + " itens_sem_req=" + items_empty;
    }
}

// Roda a simulação com interface visual, usando um filme real por padrão.
experiment main type: gui {
    parameter "Usar dataset real" var: use_dataset <- true category: "Dataset";
    parameter "Filme (slug)" var: dataset_slug <- "o-sol-nasce-depois-do-rio" among: [
        "a-hora-do-rei","eclipse","el-canto-del-urutau","ela-nao-volta","find-the-x",
        "ha-tempos-nao-vejo-minha-mae","nada-de-ordinario-dias-comuns",
        "nao-me-sinto-mais-sozinho","o-sol-nasce-depois-do-rio","purgatorio",
        "travessia","trazpasar","vestigios"] category: "Dataset";
    parameter "Setup por plano (s, dif=1; 0=off)" var: main_plan_setup_base <- 600 min: 0 max: 7200 category: "Dataset";
    parameter "Sets" var: nb_sets min: 1 max: 9 category: "Cenário";
    parameter "Cenas" var: nb_scenes min: 1 max: 40 category: "Cenário";
    parameter "Crew base" var: nb_crew min: 1 max: 8 category: "Cenário";
    parameter "Atores" var: nb_actors min: 1 max: 12 category: "Cenário";
    parameter "Máx. atores por cena" var: max_cast min: 1 max: 8 category: "Cenário";
    parameter "Itens específicos / cena" var: items_per_scene_specific min: 0 max: 5 category: "Cenário";
    parameter "Itens compartilhados (totais)" var: nb_shared_items min: 0 max: 30 category: "Cenário";
    parameter "P(EXT requer sol)" var: ext_sunny_required_prob min: 0.0 max: 1.0 category: "Cenário";
    parameter "Max takes (Diretor)" var: main_max_takes min: 1 max: 200 category: "Diretor";
    parameter "Régua de qualidade (base, dif=3)" var: main_quality_threshold min: 0.1 max: 0.95 category: "Diretor";
    parameter "Passo da régua por dificuldade (dif5 = base+2·passo)" var: main_difficulty_bar_slope min: 0.0 max: 0.1 category: "Diretor";
    parameter "Penalidade de dificuldade na qualidade" var: main_difficulty_quality_penalty min: 0.0 max: 0.5 category: "Diretor";
    parameter "Experimentalismo do Diretor" var: main_experimentalism min: 0.0 max: 1.0 category: "Diretor";
    parameter "Estratégia do AD" var: main_scheduling_strategy
        among: ["by_location", "random", "by_difficulty_easy", "by_difficulty_hard", "hybrid", "adaptive"]
        category: "AD";
    parameter "Taxa de fadiga (λ_f)" var: main_lambda_fatigue min: 0.0001 max: 0.001 category: "Atores";
    parameter "Recuperação (λ_r)" var: main_lambda_recovery min: 0.00001 max: 0.0005 category: "Atores";
    parameter "Intensidade de presença (fadiga em espera)" var: main_presence_intensity min: 0.0 max: 0.2 category: "Atores";
    parameter "Pausa entre takes — min (s)" var: main_intertake_min min: 0 max: 1800 category: "Diretor";
    parameter "Pausa entre takes — max (s)" var: main_intertake_max min: 0 max: 1800 category: "Diretor";
    parameter "Fator dif → cooldown" var: main_difficulty_cooldown_factor min: 0.0 max: 0.5 category: "Diretor";
    parameter "P(ruído/ciclo) — EXT" var: main_noise_prob_ext <- 0.001 min: 0.0 max: 0.01 category: "Ambiente";
    parameter "P(ruído/ciclo) — INT" var: main_noise_prob_int <- 0.0002 min: 0.0 max: 0.01 category: "Ambiente";
    parameter "Nível mestre (>0 deriva os 3 abaixo)" var: main_disruption_level min: 0.0 max: 1.0 category: "Imprevistos";
    parameter "Clima: EXT não grava na chuva" var: main_ext_rain_sensitive <- true category: "Imprevistos";
    parameter "Ruído: re-setup por NG (s)" var: main_noise_resetup_secs <- 300 min: 0 max: 3600 category: "Imprevistos";
    parameter "Clima: adversidade (persist. chuva)" var: main_weather_adversity <- 0.3 min: 0.0 max: 0.6 category: "Imprevistos";
    parameter "Equip.: fração de falhas severas" var: main_equip_severe_frac <- 0.25 min: 0.0 max: 1.0 category: "Imprevistos";
    parameter "Equip.: taxa de falha (por ciclo)" var: main_equipment_failure_prob <- 0.00005 min: 0.0 max: 0.001 category: "Imprevistos";
    parameter "Itens: AD espera/desvia por falta" var: main_ad_items_aware <- true category: "Imprevistos";

    output {
        display Mapa type: 2d {
            species FilmSet aspect: base;
            species CrewMember aspect: base;
            species Actor aspect: base;
            species CostumeDesigner aspect: base;
            species CostumeItem aspect: base;
            species Director aspect: base;
            species DP aspect: base;
            species Runner aspect: base;
            species AssistantDirector aspect: base;
            species Environment aspect: base;

            overlay position: {5, 5} size: {380#px, 200#px} background: #white transparency: 0.3 {
                draw "Ciclo: " + cycle color: #black at: {0, 15};
                draw "Hora: " + bb_hour + ":" + (bb_minute < 10 ? "0" : "") + bb_minute
                    color: #black at: {0, 32};
                draw "Fase: " + bb_phase color: #black at: {0, 49};
                draw "Cena ativa: " + (bb_current_scene != nil
                    ? string(bb_current_scene.id) + " (dif=" + bb_current_scene.difficulty
                      + ", takes=" + bb_current_scene.takes_count + ")"
                    : "--") color: #black at: {0, 66};
                draw "Set ativo: " + (bb_active_set != nil ? bb_active_set.name : "--")
                    color: #black at: {0, 83};
                draw "Clima/luz: " + bb_weather + " / " + bb_daylight color: #black at: {0, 100};
                draw "Tech qual: " + (bb_technical_quality with_precision 2) color: #teal at: {0, 117};
                draw "Pressão AD: " + (bb_ad_pressure with_precision 2) color: #darkred at: {0, 134};
                draw "Cenas aprovadas: " + length(Scene where each.is_approved)
                    + " / " + length(Scene) color: #darkgreen at: {0, 151};
                draw (bb_on_meal_break ? "[PAUSA REFEIÇÃO] " : "")
                    + (not bb_equipment_ok ? "[FALHA EQUIP]" : "")
                    color: #red at: {0, 168};
            }
        }

        display "Métricas centrais" type: 2d {
            chart "Qualidade, pressão e fadiga" type: series y_range: {0.0, 1.0} {
                data "Qualidade técnica" value: bb_technical_quality color: #teal;
                data "Pressão AD" value: bb_ad_pressure color: #darkred;
                data "Fadiga média" value: empty(Actor) ? 0.0 : mean(Actor collect each.fatigue) color: #orange;
                data "Disposição média" value: empty(Actor) ? 0.0 : mean(Actor collect each.disposicao) color: #green;
            }
        }

        display "Progresso da produção" type: 2d {
            chart "Cenas e itens" type: series {
                data "Cenas aprovadas" value: length(Scene where each.is_approved) color: #darkgreen;
                data "Itens esquecidos" value: length(CostumeItem where each.forgotten) color: #red;
                data "Entregues pelo Runner" value: empty(Runner) ? 0 : first(Runner).items_fetched_total color: #blue;
            }
        }

        display "Imprevistos (cascata)" type: 2d {
            chart "Eventos acumulados" type: series {
                data "Takes abortados (NG)" value: empty(Director) ? 0 : first(Director).total_aborted color: #purple;
                data "Falhas de equip." value: empty(Environment) ? 0 : first(Environment).events_equipment_failure color: #red;
                data "Eventos de ruído" value: empty(Environment) ? 0 : first(Environment).events_noise color: #orange;
                data "Mudanças de clima" value: empty(Environment) ? 0 : first(Environment).events_weather_change color: #blue;
            }
        }

        monitor "Hora" value: "" + bb_hour + ":" + (bb_minute < 10 ? "0" : "") + bb_minute;
        monitor "Fase" value: bb_phase;
        monitor "Cena ativa" value: bb_current_scene != nil ? bb_current_scene.id : -1;
        monitor "Clima" value: bb_weather;
        monitor "Luz" value: bb_daylight;
        monitor "Qual técnica" value: bb_technical_quality with_precision 3;
        monitor "Pressão AD" value: bb_ad_pressure with_precision 2;
        monitor "Cenas aprovadas" value: length(Scene where each.is_approved);
        monitor "Itens esquecidos" value: length(CostumeItem where each.forgotten);
        monitor "Itens entregues" value: empty(Runner) ? 0 : first(Runner).items_fetched_total;
        monitor "Equip. OK?" value: bb_equipment_ok;
        monitor "Takes abortados (NG)" value: empty(Director) ? 0 : first(Director).total_aborted;
        monitor "Falhas de equip." value: empty(Environment) ? 0 : first(Environment).events_equipment_failure;
        monitor "Mudanças de clima" value: empty(Environment) ? 0 : first(Environment).events_weather_change;
        monitor "Eventos de ruído" value: empty(Environment) ? 0 : first(Environment).events_noise;
    }
}

// Painel para mexer nas alavancas principais e ver o efeito ao vivo nos gráficos.
experiment calibration type: gui {
    parameter "Aplicar parâmetros ao vivo (sem reiniciar)" var: live_params <- true
        category: "0 · Geral";
    parameter "Gráficos: amostrar a cada N ciclos" var: chart_refresh_cycles <- 30
        min: 1 max: 600 category: "0 · Geral";
    parameter "Gráficos: janela (min simulados)" var: chart_window_min <- 30
        min: 1 max: 240 category: "0 · Geral";

    parameter "Usar dataset real" var: use_dataset <- true category: "1 · Cenário";
    parameter "Filme (slug)" var: dataset_slug <- "o-sol-nasce-depois-do-rio" among: [
        "a-hora-do-rei","eclipse","el-canto-del-urutau","ela-nao-volta","find-the-x",
        "ha-tempos-nao-vejo-minha-mae","nada-de-ordinario-dias-comuns",
        "nao-me-sinto-mais-sozinho","o-sol-nasce-depois-do-rio","purgatorio",
        "travessia","trazpasar","vestigios"] category: "1 · Cenário";

    parameter "Setup por plano (s, dif=1; 0=off)" var: main_plan_setup_base <- 600
        min: 0 max: 3600 category: "2 · Ritmo";

    parameter "λ_f — acúmulo de fadiga" var: main_lambda_fatigue <- 0.0004
        min: 0.0001 max: 0.003 category: "3 · Fadiga";
    parameter "λ_r — recuperação" var: main_lambda_recovery <- 0.00007
        min: 0.00001 max: 0.0005 category: "3 · Fadiga";
    parameter "Bônus de recuperação em descanso" var: main_lambda_idle_bonus <- 3.3
        min: 1.0 max: 6.0 category: "3 · Fadiga";
    parameter "Intensidade de presença (fadiga em espera)" var: main_presence_intensity <- 0.03
        min: 0.0 max: 0.2 category: "3 · Fadiga";

    parameter "Régua de qualidade (base, dif=3)" var: main_quality_threshold <- 0.70
        min: 0.4 max: 0.95 category: "4 · Qualidade & takes";
    parameter "Passo da régua por dificuldade (dif5 = base+2·passo)" var: main_difficulty_bar_slope <- 0.025
        min: 0.0 max: 0.1 category: "4 · Qualidade & takes";
    parameter "Penalidade de dificuldade na qualidade" var: main_difficulty_quality_penalty <- 0.2
        min: 0.0 max: 0.5 category: "4 · Qualidade & takes";
    parameter "Experimentalismo do Diretor" var: main_experimentalism <- 0.3
        min: 0.0 max: 1.0 category: "4 · Qualidade & takes";
    parameter "Max takes por cena (teto)" var: main_max_takes <- 50
        min: 1 max: 200 category: "4 · Qualidade & takes";

    parameter "Fração esgotada p/ protect_crew" var: main_crew_exhaustion <- 0.6
        min: 0.1 max: 1.0 category: "5 · Encerramento";
    parameter "Janela protect_crew (h antes do wrap)" var: main_day_soft_wrap_offset <- 2
        min: 0 max: 12 category: "5 · Encerramento";

    parameter "Estratégia do AD" var: main_scheduling_strategy <- "adaptive"
        among: ["by_location","random","by_difficulty_easy","by_difficulty_hard","hybrid","adaptive"]
        category: "6 · Estratégia & ambiente";
    parameter "P(ruído/ciclo) — EXT" var: main_noise_prob_ext <- 0.001
        min: 0.0 max: 0.01 category: "6 · Estratégia & ambiente";
    parameter "P(ruído/ciclo) — INT" var: main_noise_prob_int <- 0.0002
        min: 0.0 max: 0.01 category: "6 · Estratégia & ambiente";

    parameter "Ruído: re-setup por NG (s)" var: main_noise_resetup_secs <- 300
        min: 0 max: 3600 category: "7 · Imprevistos";
    parameter "Clima: adversidade (persist. chuva)" var: main_weather_adversity <- 0.3
        min: 0.0 max: 0.6 category: "7 · Imprevistos";
    parameter "Equip.: fração de falhas severas" var: main_equip_severe_frac <- 0.25
        min: 0.0 max: 1.0 category: "7 · Imprevistos";
    parameter "Equip.: taxa de falha (por ciclo)" var: main_equipment_failure_prob <- 0.00005
        min: 0.0 max: 0.001 category: "7 · Imprevistos";

    output {
        display "Fadiga" type: 2d refresh: every(chart_refresh_cycles #cycle) {
            chart "Fadiga do elenco" type: series y_range: {0.0, 1.0}
                  x_range: int(chart_window_min * 60 / chart_refresh_cycles) memorize: false {
                data "média" value: empty(Actor) ? 0.0 : mean(Actor collect each.fatigue) color: #orange;
                data "pico" value: empty(Actor) ? 0.0 : max(Actor collect each.fatigue) color: #red;
                data "disposição média" value: empty(Actor) ? 0.0 : mean(Actor collect each.disposicao) color: #green;
                data "limiar exaustão (0.75)" value: 0.75 color: #gray;
            }
        }

        display "Qualidade & pressão" type: 2d refresh: every(chart_refresh_cycles #cycle) {
            chart "Qualidade e pressão" type: series y_range: {0.0, 1.0}
                  x_range: int(chart_window_min * 60 / chart_refresh_cycles) memorize: false {
                data "qualidade técnica (DP)" value: bb_technical_quality color: #teal;
                data "régua efetiva" value: bb_quality_threshold color: #purple;
                data "pressão AD" value: bb_ad_pressure color: #darkred;
                data "qualidade média (best)" value: (empty(Scene where each.is_approved)
                    ? 0.0 : mean((Scene where each.is_approved) collect each.best_quality)) color: #blue;
            }
        }

        display "Ritmo & cronograma" type: 2d refresh: every(chart_refresh_cycles #cycle) {
            chart "Progresso" type: series
                  x_range: int(chart_window_min * 60 / chart_refresh_cycles) memorize: false {
                data "cenas aprovadas" value: length(Scene where each.is_approved) color: #darkgreen;
                data "diárias" value: bb_day_count color: #black;
                data "esgotados agora" value: empty(Actor) ? 0 : (Actor count each.is_spent) color: #red;
            }
        }

        display "Imprevistos" type: 2d refresh: every(chart_refresh_cycles #cycle) {
            chart "Eventos acumulados" type: series
                  x_range: int(chart_window_min * 60 / chart_refresh_cycles) memorize: false {
                data "takes abortados (NG)" value: empty(Director) ? 0 : first(Director).total_aborted color: #purple;
                data "falhas de equip." value: empty(Environment) ? 0 : first(Environment).events_equipment_failure color: #red;
                data "eventos de ruído" value: empty(Environment) ? 0 : first(Environment).events_noise color: #orange;
                data "mudanças de clima" value: empty(Environment) ? 0 : first(Environment).events_weather_change color: #blue;
            }
        }

        monitor "Hora" value: "" + bb_hour + ":" + (bb_minute < 10 ? "0" : "") + bb_minute;
        monitor "Fase" value: bb_phase;
        monitor "Diárias" value: bb_day_count;
        monitor "Cenas aprovadas / total" value: "" + length(Scene where each.is_approved) + " / " + length(Scene);
        monitor "Planos por diária" value: (length(Scene where each.is_approved) / max(1, bb_day_count)) with_precision 1;
        monitor "Fadiga média" value: (empty(Actor) ? 0.0 : mean(Actor collect each.fatigue)) with_precision 3;
        monitor "Fadiga pico (agora)" value: (empty(Actor) ? 0.0 : max(Actor collect each.fatigue)) with_precision 3;
        monitor "Esgotados agora" value: empty(Actor) ? 0 : (Actor count each.is_spent);
        monitor "Episódios de exaustão (total)" value: empty(Actor) ? 0 : sum(Actor collect each.exhaustion_episodes);
        monitor "Takes médios (aprovadas)" value: (empty(Scene where each.is_approved)
            ? 0.0 : mean((Scene where each.is_approved) collect float(each.takes_count))) with_precision 2;
        monitor "Qualidade média (best)" value: (empty(Scene where each.is_approved)
            ? 0.0 : mean((Scene where each.is_approved) collect each.best_quality)) with_precision 3;
        monitor "Pressão AD" value: bb_ad_pressure with_precision 2;
        monitor "Clima agora" value: bb_weather;
        monitor "Equip. OK?" value: bb_equipment_ok;
        monitor "Takes abortados (NG)" value: empty(Director) ? 0 : first(Director).total_aborted;
        monitor "Falhas de equip. (total)" value: empty(Environment) ? 0 : first(Environment).events_equipment_failure;
    }
}

// Roda as várias estratégias do AD no mesmo cenário e compara o resultado.
experiment compare_strategies type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {

    parameter "Estratégia" var: main_scheduling_strategy
        among: ["by_location", "random", "by_difficulty_easy", "by_difficulty_hard", "hybrid", "adaptive"];
}

// Compara as estratégias do AD repetindo cada uma com várias sementes.
experiment compare_strategies_multiseed type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {

    parameter "Estratégia" var: main_scheduling_strategy
        among: ["by_location", "random", "by_difficulty_easy", "by_difficulty_hard", "hybrid", "adaptive"];

    parameter "Seed" var: main_seed
        among: [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0,
                11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 17.0, 18.0, 19.0, 20.0];
}

// Roda os 13 filmes reais para calibrar e verificar se o ritmo fica plausível.
experiment calibrate_dataset type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 1000000) {

    parameter "Usar dataset" var: use_dataset <- true;
    parameter "Setup por plano (s, dif=1)" var: main_plan_setup_base <- 600;
    parameter "Filme (slug)" var: dataset_slug among: [
        "a-hora-do-rei","eclipse","el-canto-del-urutau","ela-nao-volta","find-the-x",
        "ha-tempos-nao-vejo-minha-mae","nada-de-ordinario-dias-comuns",
        "nao-me-sinto-mais-sozinho","o-sol-nasce-depois-do-rio","purgatorio",
        "travessia","trazpasar","vestigios"];
}

// Testa como a taxa de fadiga afeta dois filmes com elenco pequeno e carga pesada.
experiment sensitivity_fatigue type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 1000000) {

    parameter "Usar dataset" var: use_dataset <- true;
    parameter "Setup por plano (s, dif=1)" var: main_plan_setup_base <- 600;
    parameter "Taxa de fadiga (λ_f)" var: main_lambda_fatigue
        among: [0.0004, 0.0008, 0.0012, 0.0016, 0.002];
    parameter "Filme (slug)" var: dataset_slug
        among: ["nao-me-sinto-mais-sozinho","find-the-x"];
}

// Cenário pesado para forçar o AD a encerrar o dia cedo e proteger a equipe cansada.
experiment stress_protect_crew type: gui {
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "Atores (elenco pequeno)" var: nb_actors <- 2;
    parameter "Máx. atores por cena" var: max_cast <- 2;
    parameter "Taxa de fadiga (alta)" var: main_lambda_fatigue <- 0.0009;
    parameter "Fração esgotada p/ wrap" var: main_crew_exhaustion <- 0.4;
    parameter "Estratégia" var: main_scheduling_strategy <- "by_location";
    parameter "P(EXT requer sol)" var: ext_sunny_required_prob <- 0.2;

    output {
        display "Fadiga e diárias" type: 2d refresh: every(30#cycle) {
            chart "Fadiga média/máxima e limiar de exaustão" type: series y_range: {0.0, 1.0} {
                data "Fadiga média" value: empty(Actor) ? 0.0 : mean(Actor collect each.fatigue) color: #orange;
                data "Fadiga máxima" value: empty(Actor) ? 0.0 : max(Actor collect each.fatigue) color: #red;
                data "Fração p/ protect_crew" value: main_crew_exhaustion color: #purple;
            }
        }
        monitor "Diária atual" value: bb_day_count;
        monitor "Tipo" value: bb_day_type;
        monitor "Hora" value: "" + bb_hour + ":" + (bb_minute < 10 ? "0" : "") + bb_minute;
        monitor "Fase" value: bb_phase;
        monitor "Fadiga média" value: empty(Actor) ? 0.0 : (mean(Actor collect each.fatigue) with_precision 3);
        monitor "Cenas aprovadas" value: length(Scene where each.is_approved);
        monitor "Cenas pendentes" value: length(Scene where (not each.is_approved));
    }
}

// Mesmo cenário pesado, mas com a estratégia adaptativa que reage aos relatos do elenco.
experiment stress_adaptive type: gui {
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "Atores (elenco pequeno)" var: nb_actors <- 2;
    parameter "Máx. atores por cena" var: max_cast <- 2;
    parameter "Taxa de fadiga (alta)" var: main_lambda_fatigue <- 0.0015;
    parameter "Fração esgotada p/ wrap" var: main_crew_exhaustion <- 0.4;
    parameter "Estratégia" var: main_scheduling_strategy <- "adaptive";
    parameter "P(EXT requer sol)" var: ext_sunny_required_prob <- 0.2;
    parameter "P(ruído/ciclo) — EXT" var: main_noise_prob_ext <- 0.0008;

    output {
        display "Fadiga e diárias" type: 2d refresh: every(30#cycle) {
            chart "Fadiga média/máxima e limiar" type: series y_range: {0.0, 1.0} {
                data "Fadiga média" value: empty(Actor) ? 0.0 : mean(Actor collect each.fatigue) color: #orange;
                data "Fadiga máxima" value: empty(Actor) ? 0.0 : max(Actor collect each.fatigue) color: #red;
                data "Fração p/ protect_crew" value: main_crew_exhaustion color: #purple;
            }
        }
        monitor "Diária atual" value: bb_day_count;
        monitor "Tipo" value: bb_day_type;
        monitor "Fase" value: bb_phase;
        monitor "Fadiga média" value: empty(Actor) ? 0.0 : (mean(Actor collect each.fatigue) with_precision 3);
        monitor "Cenas aprovadas" value: length(Scene where each.is_approved);
        monitor "Aceitas por paciência (AD)" value: empty(Logger) ? 0 : first(Logger).total_force_accept_ad;
        monitor "Relatos do elenco" value: Actor collect (each.energy_state());
    }
}

// Cenário extremo para levar a fadiga além do limiar e ver o AD reagir de verdade.
experiment stress_fatigue_extreme type: gui {
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "Atores (elenco pequeno)" var: nb_actors <- 2;
    parameter "Máx. atores por cena" var: max_cast <- 2;
    parameter "Taxa de fadiga (MUITO alta)" var: main_lambda_fatigue <- 0.004;
    parameter "Recuperação (baixa)" var: main_lambda_recovery <- 0.00005;
    parameter "Bônus recuperação ativa (~off)" var: main_lambda_idle_bonus <- 1.0;
    parameter "Fração esgotada p/ wrap" var: main_crew_exhaustion <- 0.5;
    parameter "Janela protect_crew (h antes do wrap)" var: main_day_soft_wrap_offset <- 10;
    parameter "Estratégia" var: main_scheduling_strategy <- "adaptive";
    parameter "P(EXT requer sol)" var: ext_sunny_required_prob <- 0.2;
    parameter "P(ruído/ciclo) — EXT" var: main_noise_prob_ext <- 0.0008;

    output {
        display "Fadiga e diárias" type: 2d refresh: every(30#cycle) {
            chart "Fadiga média/máxima" type: series y_range: {0.0, 1.0} {
                data "Fadiga média" value: empty(Actor) ? 0.0 : mean(Actor collect each.fatigue) color: #orange;
                data "Fadiga máxima" value: empty(Actor) ? 0.0 : max(Actor collect each.fatigue) color: #red;
                data "Limiar exaustão (0.75)" value: 0.75 color: #purple;
            }
        }
        monitor "Diária atual" value: bb_day_count;
        monitor "Fase" value: bb_phase;
        monitor "Fadiga média" value: empty(Actor) ? 0.0 : (mean(Actor collect each.fatigue) with_precision 3);
        monitor "Fadiga máxima" value: empty(Actor) ? 0.0 : (max(Actor collect each.fatigue) with_precision 3);
        monitor "Cenas aprovadas" value: length(Scene where each.is_approved);
        monitor "Aceitas por paciência (AD)" value: empty(Logger) ? 0 : first(Logger).total_force_accept_ad;
        monitor "Episódios de exaustão" value: empty(Logger) ? 0 : first(Logger).total_exhaustion_episodes;
        monitor "Relatos do elenco" value: Actor collect (each.energy_state());
    }
}

// Mede o efeito da taxa de fadiga variando só esse parâmetro em elenco pequeno.
experiment oat_lambda_f type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_lambda_f";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Atores" var: nb_actors <- 2;
    parameter "Máx. atores/cena" var: max_cast <- 2;
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "λ_f" var: main_lambda_fatigue among: [0.0008, 0.0012, 0.0016, 0.0020, 0.003, 0.004];
}

// Mede o efeito da recuperação de fadiga variando só esse parâmetro.
experiment oat_lambda_r type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_lambda_r";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Atores" var: nb_actors <- 2;
    parameter "Máx. atores/cena" var: max_cast <- 2;
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "λ_f base" var: main_lambda_fatigue <- 0.0009;
    parameter "λ_r" var: main_lambda_recovery among: [0.00003, 0.00007, 0.00012, 0.0002, 0.0004];
}

// Mede o efeito do bônus de recuperação em descanso variando só esse parâmetro.
experiment oat_idle_bonus type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_idle_bonus";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Atores" var: nb_actors <- 2;
    parameter "Máx. atores/cena" var: max_cast <- 2;
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "λ_f base" var: main_lambda_fatigue <- 0.0009;
    parameter "idle_bonus" var: main_lambda_idle_bonus among: [1.0, 2.0, 3.3, 4.5, 6.0];
}

// Mede o efeito do tempo de preparação por plano no ritmo da filmagem.
experiment oat_plan_setup type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_plan_setup";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Setup/plano" var: main_plan_setup_base among: [0, 300, 600, 1200, 1800];
}

// Mede o efeito da exigência de qualidade do Diretor variando só a régua.
experiment oat_quality_threshold type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_quality_threshold";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Régua" var: main_quality_threshold among: [0.50, 0.60, 0.70, 0.80, 0.90];
}

// Mede o efeito do experimentalismo do Diretor variando só esse parâmetro.
experiment oat_experimentalism type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_experimentalism";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Experimentalismo" var: main_experimentalism among: [0.0, 0.25, 0.5, 0.75, 1.0];
}

// Mede o efeito do teto de takes por cena, com régua alta para o teto pesar.
experiment oat_max_takes type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_max_takes";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Régua alta" var: main_quality_threshold <- 0.85;
    parameter "Max takes" var: main_max_takes among: [3, 5, 10, 20, 50];
}

// Mede o efeito da fração de equipe esgotada que faz o AD encerrar o dia cedo.
experiment oat_crew_exhaustion type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 1500000) {
    parameter "Tag" var: run_tag <- "oat_crew_exhaustion";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Atores" var: nb_actors <- 4;
    parameter "Máx. atores/cena" var: max_cast <- 2;
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "λ_f" var: main_lambda_fatigue <- 0.004;
    parameter "λ_r" var: main_lambda_recovery <- 0.00005;
    parameter "idle_bonus" var: main_lambda_idle_bonus <- 1.0;
    parameter "Estratégia" var: main_scheduling_strategy <- "by_location";
    parameter "Janela protect_crew (dia todo)" var: main_day_soft_wrap_offset <- 10;
    parameter "Fração esgotada" var: main_crew_exhaustion among: [0.25, 0.5, 0.75, 1.0];
}

// Mede o efeito da janela de horas antes do fim do dia em que o AD pode encerrar cedo.
experiment oat_day_soft_wrap_offset type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 1500000) {
    parameter "Tag" var: run_tag <- "oat_day_soft_wrap_offset";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Atores" var: nb_actors <- 4;
    parameter "Máx. atores/cena" var: max_cast <- 2;
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "λ_f" var: main_lambda_fatigue <- 0.004;
    parameter "λ_r" var: main_lambda_recovery <- 0.00005;
    parameter "idle_bonus" var: main_lambda_idle_bonus <- 1.0;
    parameter "Fração esgotada" var: main_crew_exhaustion <- 0.25;
    parameter "Janela (h)" var: main_day_soft_wrap_offset among: [0, 2, 4, 6, 10];
}

// Mede o efeito da chance de ruído externo que estraga o take variando só esse parâmetro.
experiment oat_noise_ext type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_noise_ext";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "P(ruído EXT)" var: main_noise_prob_ext among: [0.0, 0.0005, 0.001, 0.002, 0.004];
}

// Mede o custo extra de refazer o preparo a cada take estragado por ruído.
experiment oat_noise_resetup type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_noise_resetup";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "P(ruído EXT)" var: main_noise_prob_ext <- 0.002;
    parameter "Re-setup por NG (s)" var: main_noise_resetup_secs among: [0, 300, 600, 1200, 1800];
}

// Mede o efeito de o mau tempo persistir mais, num cenário com muitas cenas de sol.
experiment oat_weather_adversity type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 1000000) {
    parameter "Tag" var: run_tag <- "oat_weather_adversity";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "P(EXT exige sol)" var: ext_sunny_required_prob <- 0.6;
    parameter "Adversidade do clima" var: main_weather_adversity among: [0.0, 0.15, 0.3, 0.45, 0.6];
}

// Mede o efeito da fração de falhas de equipamento graves, com falhas mais frequentes.
experiment oat_equip_severe type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_equip_severe";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "P(falha equip) elevada" var: main_equipment_failure_prob <- 0.0005;
    parameter "Fração falhas severas" var: main_equip_severe_frac among: [0.0, 0.1, 0.25, 0.5, 0.75];
}

// Mede o efeito do tamanho do elenco na concentração de fadiga.
experiment oat_nb_actors type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_nb_actors";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "λ_f base" var: main_lambda_fatigue <- 0.0009;
    parameter "Atores" var: nb_actors among: [2, 3, 4, 6, 8];
}

// Mede o efeito da fração de cenas noturnas variando só esse parâmetro.
experiment oat_night_frac type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_night_frac";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0];
    parameter "Setup/plano" var: main_plan_setup_base <- 600;
    parameter "Fração noturna" var: night_scene_frac among: [0.0, 0.2, 0.35, 0.5];
}

// Compara as estratégias do AD sob fadiga e preparo realista.
experiment oat_strategy type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "oat_strategy";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0];
    parameter "Atores" var: nb_actors <- 2;
    parameter "Máx. atores/cena" var: max_cast <- 2;
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "λ_f base" var: main_lambda_fatigue <- 0.0012;
    parameter "Setup/plano" var: main_plan_setup_base <- 600;
    parameter "Estratégia" var: main_scheduling_strategy
        among: ["by_location", "random", "by_difficulty_easy", "by_difficulty_hard", "hybrid", "adaptive"];
}

// Cruza taxa de fadiga com estratégia para ver se a adaptativa segura o cansaço.
experiment grid_lambdaf_x_strategy type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "grid_lambdaf_x_strategy";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0];
    parameter "Atores" var: nb_actors <- 2;
    parameter "Máx. atores/cena" var: max_cast <- 2;
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "λ_f" var: main_lambda_fatigue among: [0.0004, 0.0009, 0.0016];
    parameter "Estratégia" var: main_scheduling_strategy
        among: ["by_location", "adaptive", "by_difficulty_hard"];
}

// Cruza a régua de qualidade com o experimentalismo para ver a explosão de takes.
experiment grid_quality_x_experimentalism type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "grid_quality_x_experimentalism";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0];
    parameter "Régua" var: main_quality_threshold among: [0.6, 0.75, 0.9];
    parameter "Experimentalismo" var: main_experimentalism among: [0.0, 0.5, 1.0];
}

// Cruza a fração de equipe esgotada com a janela de encerramento cedo.
experiment grid_crewexh_x_wrapoffset type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 1500000) {
    parameter "Tag" var: run_tag <- "grid_crewexh_x_wrapoffset";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0];
    parameter "Atores" var: nb_actors <- 4;
    parameter "Máx. atores/cena" var: max_cast <- 2;
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "λ_f" var: main_lambda_fatigue <- 0.004;
    parameter "λ_r" var: main_lambda_recovery <- 0.00005;
    parameter "idle_bonus" var: main_lambda_idle_bonus <- 1.0;
    parameter "Fração esgotada" var: main_crew_exhaustion among: [0.25, 0.5, 0.75];
    parameter "Janela (h)" var: main_day_soft_wrap_offset among: [2, 6, 10];
}

// Cruza o tempo de preparo por plano com o tamanho do elenco.
experiment grid_setup_x_actors type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 500000) {
    parameter "Tag" var: run_tag <- "grid_setup_x_actors";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0];
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "Setup/plano" var: main_plan_setup_base among: [0, 600, 1800];
    parameter "Atores" var: nb_actors among: [2, 4, 8];
}

// Confirma nos filmes reais a direção dos efeitos de fadiga observados no cenário sintético.
experiment validate_real type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 1000000) {
    parameter "Tag" var: run_tag <- "validate_real";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0];
    parameter "Usar dataset" var: use_dataset <- true;
    parameter "Setup/plano" var: main_plan_setup_base <- 600;
    parameter "Filme" var: dataset_slug among: ["nao-me-sinto-mais-sozinho", "find-the-x"];
    parameter "λ_f" var: main_lambda_fatigue among: [0.0004, 0.0012];
}

// Compara as diárias simuladas com as reais em três filmes, com imprevistos moderados ligados.
experiment validate_real_disrupt type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 1500000) {
    parameter "Tag" var: run_tag <- "validate_real_disrupt";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0, 6.0];
    parameter "Usar dataset" var: use_dataset <- true;
    parameter "Setup/plano" var: main_plan_setup_base <- 600;
    parameter "Ruído EXT (ocorr.)" var: main_noise_prob_ext <- 0.001;
    parameter "Ruído INT (ocorr.)" var: main_noise_prob_int <- 0.0002;
    parameter "Re-setup por NG (s)" var: main_noise_resetup_secs <- 300;
    parameter "Adversidade clima" var: main_weather_adversity <- 0.3;
    parameter "Falha equip /ciclo" var: main_equipment_failure_prob <- 0.00005;
    parameter "Fração falhas severas" var: main_equip_severe_frac <- 0.25;
    parameter "EXT bloqueia na chuva" var: main_ext_rain_sensitive <- true;
    parameter "Filme" var: dataset_slug among: [
        "o-sol-nasce-depois-do-rio",
        "nao-me-sinto-mais-sozinho",
        "purgatorio"
    ];
}

// Valida todos os 13 filmes reais com imprevistos moderados e clima natural.
experiment validate_real_all type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 2000000) {
    parameter "Tag" var: run_tag <- "validate_real_all";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0];
    parameter "Usar dataset" var: use_dataset <- true;
    parameter "Setup/plano" var: main_plan_setup_base <- 600;
    parameter "Ruído EXT (ocorr.)" var: main_noise_prob_ext <- 0.001;
    parameter "Ruído INT (ocorr.)" var: main_noise_prob_int <- 0.0002;
    parameter "Re-setup por NG (s)" var: main_noise_resetup_secs <- 300;
    parameter "Adversidade clima" var: main_weather_adversity <- 0.0;
    parameter "Falha equip /ciclo" var: main_equipment_failure_prob <- 0.00005;
    parameter "Fração falhas severas" var: main_equip_severe_frac <- 0.25;
    parameter "EXT bloqueia na chuva" var: main_ext_rain_sensitive <- true;
    parameter "Filme" var: dataset_slug among: [
        "a-hora-do-rei", "eclipse", "el-canto-del-urutau", "ela-nao-volta",
        "find-the-x", "ha-tempos-nao-vejo-minha-mae", "nada-de-ordinario-dias-comuns",
        "nao-me-sinto-mais-sozinho", "o-sol-nasce-depois-do-rio", "purgatorio",
        "travessia", "trazpasar", "vestigios"
    ];
}

// Testa, com visual, a coordenação em que o AD espera ou desvia quando falta um item de figurino.
experiment stress_item_wait type: gui {
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "Locações (sets)" var: nb_sets <- 6;
    parameter "Estratégia" var: main_scheduling_strategy <- "adaptive";
    parameter "AD espera/desvia por falta de item" var: main_ad_items_aware <- true;
    parameter "Ruído EXT (ocorr.)" var: main_noise_prob_ext <- 0.0;
    parameter "Ruído INT (ocorr.)" var: main_noise_prob_int <- 0.0;
    parameter "Adversidade clima" var: main_weather_adversity <- 0.0;
    parameter "Falha equip /ciclo" var: main_equipment_failure_prob <- 0.0;
    parameter "EXT bloqueia na chuva" var: main_ext_rain_sensitive <- false;

    output {
        display "Mapa" type: 2d {
            species FilmSet aspect: base;
            species CrewMember aspect: base;
            species Actor aspect: base;
            species CostumeDesigner aspect: base;
            species CostumeItem aspect: base;
            species Director aspect: base;
            species DP aspect: base;
            species Runner aspect: base;
            species AssistantDirector aspect: base;
            species Environment aspect: base;
        }
        display "Itens: esquecidos vs. entregues" type: 2d refresh: every(30#cycle) {
            chart "Logística de figurino (acumulado)" type: series {
                data "Esquecidos (audit)" value: empty(Logger) ? 0 : first(Logger).total_items_forgotten color: #red;
                data "Entregues (Runner)" value: empty(Runner) ? 0 : first(Runner).items_fetched_total color: #blue;
                data "Largados no set" value: empty(Logger) ? 0 : first(Logger).total_items_dropped color: #orange;
            }
        }
        monitor "Diária atual" value: bb_day_count;
        monitor "Fase" value: bb_phase;
        monitor "Cena ativa" value: (bb_current_scene = nil) ? -1 : bb_current_scene.id;
        monitor "Cenas bloqueadas por item" value: length(bb_item_blocked_scenes);
        monitor "Itens esquecidos (audit)" value: empty(Logger) ? 0 : first(Logger).total_items_forgotten;
        monitor "Itens entregues (Runner)" value: empty(Runner) ? 0 : first(Runner).items_fetched_total;
        monitor "Runner carregando" value: empty(Runner) ? 0 : length(first(Runner).carried_items);
        monitor "Cenas aprovadas" value: length(Scene where each.is_approved);
        monitor "Cenas pendentes" value: length(Scene where (not each.is_approved));
    }
}

// Compara ligar e desligar a espera do AD por itens de figurino, com locações distantes.
experiment oat_ad_items_aware type: batch repeat: 1 keep_seed: true
    until: ((not empty(Logger)) and (first(Logger).summary_written)) or (cycle > 1000000) {
    parameter "Tag" var: run_tag <- "oat_ad_items_aware";
    parameter "Seed" var: main_seed among: [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0];
    parameter "Cenas" var: nb_scenes <- 24;
    parameter "Locações" var: nb_sets <- 6;
    parameter "Estratégia" var: main_scheduling_strategy <- "adaptive";
    parameter "Ruído EXT" var: main_noise_prob_ext <- 0.0;
    parameter "Ruído INT" var: main_noise_prob_int <- 0.0;
    parameter "Adversidade clima" var: main_weather_adversity <- 0.0;
    parameter "Falha equip /ciclo" var: main_equipment_failure_prob <- 0.0;
    parameter "EXT bloqueia na chuva" var: main_ext_rain_sensitive <- false;
    parameter "Espaçamento entre sets (unid.)" var: main_set_spacing <- 600.0;
    parameter "AD espera/desvia por item" var: main_ad_items_aware among: [false, true];
}
