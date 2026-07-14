/**
* Name: Actor
* Author: rafae
* Description: Ator que ganha cansaço enquanto trabalha e se recupera nas
*              pausas e à noite. O cansaço vai se acumulando ao longo dos
*              dias, afeta a atuação em cada tomada e faz o ator avisar
*              quando precisa descansar ou já está pronto para gravar.
*/

model Actor
import "CrewMember.gaml"
import "Logger.gaml"
import "../../includes/globals.gaml"

species Actor parent: CrewMember control: simple_bdi {

    // Ritmo com que o cansaço sobe no esforço e cai no descanso
    float fatigue <- 0.0;
    float lambda_fatigue <- 0.0004;
    float lambda_recovery <- 0.00007;
    float lambda_idle_bonus <- 3.3;
    float presence_intensity <- 0.03;
    float lambda_overnight <- 0.00002;

    // Peso de cada coisa que deixa a cena mais cansativa
    float weight_difficulty <- 0.50;
    float weight_takes <- 0.30;
    float weight_time_since_break <- 0.20;

    float base_intensity <- 0.35;
    int max_time_without_break <- 21600;
    int takes_saturation <- 5;

    float resilience <- 1.0;

    // Talento, preparo e efeito do cansaço na qualidade da atuação
    float skill_level <- 0.9;
    float preparation <- 0.9;
    float fatigue_weight <- 0.6;
    float performance_sigma <- 0.05;

    // Estado atual e números para acompanhar o ator
    int time_since_break <- 0;
    float disposicao <- 1.0;

    int acting_seconds <- 0;
    float peak_fatigue <- 0.0;
    int exhaustion_episodes <- 0;
    list<int> acted_scene_ids <- [];

    float threshold_exhaustion <- 0.75;
    float threshold_recovered <- 0.40;

    // Avisos que o ator dá: precisa descansar ou está pronto
    predicate ready_to_shoot <- new_predicate("ready_to_shoot");
    predicate needs_rest <- new_predicate("needs_rest");

    // Quanto de energia cada cena exige, conforme a dificuldade
    float readiness_base_demand <- 0.4;
    float readiness_diff_slope <- 0.4;
    float readiness_margin <- 0.1;

    // Diz se o ator consegue dar conta desta cena agora
    string readiness_for(Scene s) {
        int diff <- (s = nil) ? 1 : s.difficulty;
        float energy <- 1.0 - fatigue;
        float demand <- readiness_base_demand + readiness_diff_slope * (diff - 1) / 4.0;
        if (energy >= demand) { return "CAN"; }
        if (energy >= demand - readiness_margin) { return "MARGINAL"; }
        return "CANNOT";
    }

    // Diz se o ator já está esgotado por hoje
    bool is_spent {
        return has_belief(needs_rest);
    }

    // Rótulo simples do nível de energia do ator
    string energy_state {
        if (fatigue < 0.2) { return "FRESCO"; }
        if (fatigue < 0.5) { return "OK"; }
        if (fatigue < threshold_exhaustion) { return "CANSADO"; }
        return "ESGOTADO";
    }

    // A cada instante, ajusta o cansaço conforme o que o ator está fazendo
    reflex update_fatigue {
        float dt <- 1.0;

        bool acting_now <- bb_take_in_progress
            and (bb_current_scene != nil)
            and (bb_current_scene.actors contains self);
        bool on_call <- bb_window_open;

        if (bb_on_meal_break or not bb_equipment_ok) {
            fatigue <- fatigue * exp(-lambda_recovery * lambda_idle_bonus * dt);
            if (bb_on_meal_break) { time_since_break <- 0; }

        } else if (acting_now) {
            float I <- compute_intensity();
            fatigue <- fatigue + lambda_fatigue * (1.0 - fatigue) * I * dt;
            time_since_break <- time_since_break + 1;
            acting_seconds <- acting_seconds + 1;
            if (not (acted_scene_ids contains bb_current_scene.id)) {
                add bb_current_scene.id to: acted_scene_ids;
            }

        } else if (on_call and bb_phase != "IDLE") {
            fatigue <- fatigue + lambda_fatigue * (1.0 - fatigue) * presence_intensity * dt;
            time_since_break <- time_since_break + 1;

        } else if (on_call and bb_phase = "IDLE") {
            fatigue <- fatigue * exp(-lambda_recovery * lambda_idle_bonus * dt);
            time_since_break <- 0;

        } else {
            fatigue <- fatigue * exp(-lambda_overnight * dt);
            time_since_break <- 0;
        }

        fatigue <- min(1.0, max(0.0, fatigue));
        disposicao <- 1.0 - fatigue;
        peak_fatigue <- max(peak_fatigue, fatigue);
    }

    // Mede o quanto a cena atual exige de esforço do ator
    float compute_intensity {
        if (bb_current_scene = nil) { return base_intensity; }

        float diff_norm <- (bb_current_scene.difficulty - 1) / 4.0;
        float takes_f <- min(1.0, bb_current_scene.takes_count / float(takes_saturation));
        float time_f <- min(1.0, time_since_break / float(max_time_without_break));

        float I <- base_intensity
            + weight_difficulty * diff_norm
            + weight_takes * takes_f
            + weight_time_since_break * time_f;

        return I * resilience;
    }

    // Sorteia a qualidade da atuação na tomada, pior quando o ator está cansado
    float compute_performance {
        float base <- skill_level * preparation * (1.0 - fatigue * fatigue_weight);
        float sigma_up <- performance_sigma;
        float sigma_down <- performance_sigma * (1.0 + 3.0 * fatigue);
        float varied <- base + rnd(-sigma_down, sigma_up);
        return min(1.0, max(0.0, varied));
    }

    // Observa o cansaço e liga/desliga os avisos de descanso e de pronto
    perceive target: self {
        if (fatigue >= threshold_exhaustion and not has_belief(needs_rest)) {
            do add_belief(needs_rest);
            if (has_belief(ready_to_shoot)) {
                do remove_belief(ready_to_shoot);
            }
            write name + ": exausto (F=" + (fatigue with_precision 3) + ") — preciso de pausa.";
            string actor_name <- name;
            float fat_now <- fatigue;
            ask first(Logger) { do log_exhaustion(actor_name, fat_now); }
            exhaustion_episodes <- exhaustion_episodes + 1;
        }
        if (fatigue <= threshold_recovered) {
            if (has_belief(needs_rest)) {
                do remove_belief(needs_rest);
            }
            if (not has_belief(ready_to_shoot)) {
                do add_belief(ready_to_shoot);
            }
        }
    }

    // Transforma os avisos de cansaço e de pronto em vontades de agir
    rule belief: needs_rest new_desire: needs_rest strength: 9.0;
    rule belief: ready_to_shoot new_desire: ready_to_shoot strength: 3.0;

    // Fecha o aviso de que precisa descansar
    plan signal_exhaustion intention: needs_rest {
        do remove_intention(needs_rest, false);
    }

    // Fecha o aviso de que está pronto para gravar
    plan confirm_ready intention: ready_to_shoot {
        do remove_intention(ready_to_shoot, false);
    }

    // Desenha o ator com cor do verde (descansado) ao vermelho (exausto)
    aspect base {
        rgb col <- rgb(int(255 * fatigue), int(255 * (1 - fatigue)), 60);
        draw circle(2.5) color: col border: rgb("black");
        draw energy_state() at: {location.x + 3, location.y - 2} color: #black size: 5;
    }
}
