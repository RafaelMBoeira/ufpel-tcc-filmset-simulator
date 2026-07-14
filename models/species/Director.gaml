/**
* Name: Director
* Author: rafae
* Description: Diretor que avalia a qualidade de cada take gravado e decide se
*              aceita ou manda refilmar. A nota junta desempenho dos atores,
*              parte técnica, preparo e a dificuldade da cena, com um pouco de
*              variação. Cenas difíceis exigem nota mais alta; com o elenco
*              cansado a exigência afrouxa; e há um teto de takes por cena.
*/

model Director

import "Scene.gaml"
import "FilmSet.gaml"
import "Actor.gaml"
import "CrewMember.gaml"
import "DP.gaml"
import "Logger.gaml"
import "../../includes/globals.gaml"

species Director skills: [moving] control: simple_bdi parent: CrewMember {

    // Pesos e ajustes da nota de qualidade
    float w_performance <- 0.40;
    float w_technical   <- 0.20;
    float w_preparation <- 0.20;
    float w_difficulty  <- 0.20;
    float difficulty_quality_penalty <- 0.2;
    float difficulty_bar_slope <- 0.025;
    float noise_amplitude   <- 0.05;
    int   preparation_saturation <- 3;

    // Regras para aceitar ou rejeitar um take
    float quality_threshold <- 0.70;
    float threshold_relief_if_tired <- 0.10;
    int   max_takes_per_scene <- 5;

    // Quanto o diretor gosta de tentar takes extras mesmo com a nota já boa
    float experimentalism <- 0.3;

    // Tempo de pausa entre um take e outro
    int inter_take_cooldown_min <- 60;
    int inter_take_cooldown_max <- 300;
    float difficulty_cooldown_factor <- 0.20;
    int cooldown_remaining <- 0;
    int noise_resetup_secs <- 0;

    // Sorteia a pausa entre takes, mais longa em cenas mais difíceis
    int sample_cooldown {
        int diff <- (bb_current_scene != nil) ? bb_current_scene.difficulty : 1;
        float mult <- 1.0 + difficulty_cooldown_factor * (diff - 1);
        return int(rnd(inter_take_cooldown_min, inter_take_cooldown_max) * mult);
    }

    // Estado interno do diretor
    int   cycles_in_current_take <- 0;
    Scene last_seen_scene <- nil;
    int   total_accepted <- 0;
    int   total_rejected <- 0;
    int   total_aborted <- 0;
    float last_quality <- 0.0;
    float perceived_technical_quality <- 0.70;

    // Aviso de que um take acabou de terminar
    predicate take_just_finished <- new_predicate("take_just_finished");

    // Diz se a gravação pode acontecer agora
    bool can_roll {
        return bb_phase = "SHOOTING" and bb_current_scene != nil
            and not bb_on_meal_break and bb_equipment_ok and cooldown_remaining <= 0;
    }
    bool shooting_live {
        return bb_phase = "SHOOTING" and not bb_on_meal_break and bb_equipment_ok;
    }

    // Calcula a nota mínima exigida, maior em cenas difíceis e menor com elenco cansado
    float effective_quality_threshold {
        int dif <- (bb_current_scene != nil) ? bb_current_scene.difficulty : 3;
        float bar <- quality_threshold + difficulty_bar_slope * (dif - 3);
        bar <- bar - (bb_cast_at_limit ? threshold_relief_if_tired : 0.0);
        return min(0.98, max(0.1, bar));
    }

    // Cancela o take que estava em andamento e prepara nova tentativa
    action abort_current_take(string reason) {
        int lost <- cycles_in_current_take;
        cycles_in_current_take <- 0;
        total_aborted <- total_aborted + 1;
        cooldown_remaining <- sample_cooldown();
        if (reason = "noise" and noise_resetup_secs > 0) {
            cooldown_remaining <- cooldown_remaining + noise_resetup_secs;
        }
        int sid <- (bb_current_scene != nil) ? bb_current_scene.id : -1;
        ask first(Logger) { do log_take_aborted(sid, reason, lost); }
        write name + ": take ABORTADO (" + reason + ") na cena " + sid
            + " — " + lost + "s perdidos, vai refilmar.";
    }

    // Conta o tempo de cada take e avisa quando ele chega ao fim
    reflex track_take when: can_roll() {
        if (bb_current_scene != last_seen_scene) {
            cycles_in_current_take <- 0;
            bb_current_scene.takes_since_improvement <- 0;
            last_seen_scene <- bb_current_scene;
        }

        cycles_in_current_take <- cycles_in_current_take + 1;

        if (cycles_in_current_take >= bb_current_scene.duration) {
            bb_current_scene.takes_count <- bb_current_scene.takes_count + 1;
            cycles_in_current_take <- 0;
            do add_belief(take_just_finished);
        }
    }

    // Cancela o take se algo o interrompe no meio (refeição, falha ou ruído)
    reflex disrupt_take when:
        bb_phase = "SHOOTING" and bb_current_scene != nil
        and cycles_in_current_take > 0
        and (bb_on_meal_break or not bb_equipment_ok or bb_noise_event) {
        string reason <- (not bb_equipment_ok) ? "equipment"
            : (bb_on_meal_break ? "meal" : "noise");
        do abort_current_take(reason);
    }

    // Limpa o aviso de ruído logo depois de tratá-lo
    reflex consume_noise when: bb_noise_event {
        bb_noise_event <- false;
    }

    // Desconta o tempo da pausa entre takes
    reflex tick_cooldown when: shooting_live() and cooldown_remaining > 0 {
        cooldown_remaining <- cooldown_remaining - 1;
    }

    // Marca quando um take está realmente sendo gravado
    reflex sync_take_progress {
        bb_take_in_progress <- can_roll();
    }

    // Divulga a nota mínima exigida para o resto da equipe
    reflex publish_quality_threshold {
        bb_quality_threshold <- effective_quality_threshold();
    }

    // Observa o diretor de fotografia para saber a qualidade técnica
    perceive target: list(DP) {
        float reported <- technical_quality;
        ask myself {
            perceived_technical_quality <- reported;
        }
    }

    // Zera os contadores quando as filmagens da cena terminam
    reflex reset_on_phase_change when: bb_phase != "SHOOTING" {
        cycles_in_current_take <- 0;
        cooldown_remaining <- 0;
    }

    // Calcula a nota de qualidade do take atual
    float compute_scene_quality {
        if (bb_current_scene = nil) { return 0.0; }

        list<Actor> scene_actors <- bb_current_scene.actors;
        float perf <- empty(scene_actors)
            ? 0.5
            : mean(scene_actors collect (each.compute_performance()));

        float tech <- perceived_technical_quality;

        int takes <- bb_current_scene.takes_count;
        float prep <- min(1.0, takes / float(preparation_saturation));

        float diff_norm <- (bb_current_scene.difficulty - 1) / 4.0;
        float diff_factor <- 1.0 - difficulty_quality_penalty * diff_norm;

        float noise <- rnd(-noise_amplitude, noise_amplitude);

        float q <- w_performance * perf
                 + w_technical   * tech
                 + w_preparation * prep
                 + w_difficulty  * diff_factor
                 + noise;

        return min(1.0, max(0.0, q));
    }

    // Quando um take termina, gera a vontade de avaliá-lo
    rule belief: take_just_finished new_desire: take_just_finished strength: 9.0;

    // Avalia o take terminado e decide entre aceitar a cena ou refilmar
    plan evaluate_take intention: take_just_finished {
        float q <- compute_scene_quality();
        last_quality <- q;
        int takes <- bb_current_scene.takes_count;

        if (q > bb_current_scene.best_quality) {
            bb_current_scene.best_quality <- q;
            bb_current_scene.best_take_number <- takes;
            bb_current_scene.takes_since_improvement <- 0;
        } else {
            bb_current_scene.takes_since_improvement <- bb_current_scene.takes_since_improvement + 1;
        }

        list<Actor> scene_actors <- bb_current_scene.actors;
        bool team_struggling <- bb_cast_at_limit;

        float effective_threshold <- effective_quality_threshold();

        bool force_accept <- (takes >= max_takes_per_scene);
        bool quality_ok <- bb_current_scene.best_quality >= effective_threshold;

        float pure_retry_prob <- experimentalism * (1.0 - takes / float(max_takes_per_scene));
        float effective_retry_prob <- pure_retry_prob * (1.0 - bb_ad_pressure);
        bool experimental_retry <- false;
        if (quality_ok and not force_accept) {
            experimental_retry <- flip(effective_retry_prob);
        }
        bool reined_in_by_ad <- (not experimental_retry)
            and (pure_retry_prob > 0.15)
            and (bb_ad_pressure > 0.3);

        float fat_avg_log <- empty(scene_actors) ? 0.0 : mean(scene_actors collect each.fatigue);
        int scene_id_log <- bb_current_scene.id;
        int diff_log <- bb_current_scene.difficulty;
        string env_log <- bb_current_scene.environment;
        int best_take_log <- bb_current_scene.best_take_number;
        float best_q_log <- bb_current_scene.best_quality;

        if ((quality_ok and not experimental_retry) or force_accept) {
            bb_current_scene.quality <- int(bb_current_scene.best_quality * 100);
            bb_current_scene.is_approved <- true;
            total_accepted <- total_accepted + 1;

            bool under_relief <- bb_cast_at_limit and not force_accept;
            ask first(Logger) {
                do log_take_evaluated(scene_id_log, takes, q, effective_threshold,
                    "accepted", fat_avg_log, force_accept, false, reined_in_by_ad);
                do log_scene_approved(scene_id_log, takes, best_take_log, best_q_log,
                    diff_log, env_log);
                if (under_relief) { total_accept_under_relief <- total_accept_under_relief + 1; }
            }

            bool used_earlier_take <- (bb_current_scene.best_take_number != takes);
            write name + ": ACEITO cena " + bb_current_scene.id
                + " no take " + takes
                + " (Q atual=" + (q with_precision 3)
                + (used_earlier_take
                    ? ", mas usando take " + bb_current_scene.best_take_number
                      + " com Q=" + (bb_current_scene.best_quality with_precision 3)
                    : "")
                + ", limiar=" + (effective_threshold with_precision 2)
                + (force_accept ? ", FORÇADO por max_takes" : "")
                + (team_struggling and not force_accept ? ", limiar reduzido por exaustão" : "")
                + (reined_in_by_ad ? ", aceitei por pressão do AD (p=" + (bb_ad_pressure with_precision 2) + ")" : "")
                + ")";
        } else if (experimental_retry) {
            total_rejected <- total_rejected + 1;
            cooldown_remaining <- sample_cooldown();
            ask first(Logger) {
                do log_take_evaluated(scene_id_log, takes, q, effective_threshold,
                    "rejected_experimental", fat_avg_log, false, true, false);
            }
            write name + ": Q aceitável (" + (q with_precision 3)
                + " ≥ " + (effective_threshold with_precision 2)
                + ") mas quero explorar mais (exp=" + (experimentalism with_precision 2)
                + ", p_retry=" + (effective_retry_prob with_precision 2)
                + (bb_ad_pressure > 0.0 ? ", AD p=" + (bb_ad_pressure with_precision 2) : "")
                + ") — pausa " + cooldown_remaining + "s antes do take " + (takes + 1);
        } else {
            total_rejected <- total_rejected + 1;
            cooldown_remaining <- sample_cooldown();
            ask first(Logger) {
                do log_take_evaluated(scene_id_log, takes, q, effective_threshold,
                    "rejected_quality", fat_avg_log, false, false, false);
            }
            write name + ": REJEITADO take " + takes
                + " da cena " + bb_current_scene.id
                + " (Q=" + (q with_precision 3)
                + " < " + (effective_threshold with_precision 2)
                + ", melhor até agora: take " + bb_current_scene.best_take_number
                + " com Q=" + (bb_current_scene.best_quality with_precision 3)
                + ") — pausa " + cooldown_remaining + "s antes do próximo";
        }

        do remove_belief(take_just_finished);
        do remove_intention(take_just_finished, true);
    }

    // Desenho do diretor na tela
    aspect base {
        draw square(4) color: rgb("darkred") border: rgb("black");
        draw "Dir" at: {location.x + 3, location.y + 3} color: rgb("black") size: 6;
    }
}
