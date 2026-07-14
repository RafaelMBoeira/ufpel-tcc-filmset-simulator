/**
* Name: Environment
* Author: rafae
* Description: Agente que representa as condições da produção e gera os
*              imprevistos do dia de filmagem: clima, luz natural, pausas
*              para refeição, falhas de equipamento e ruídos inesperados.
*              Não tem posição física e publica tudo no blackboard.
*/

model Environment

import "Logger.gaml"
import "../../includes/globals.gaml"

species Environment {

    // Clima
    list<string> weather_states <- ["sunny", "cloudy", "rain"];
    map<string, list<float>> weather_transitions <- [
        "sunny"::[0.85, 0.12, 0.03],
        "cloudy"::[0.25, 0.60, 0.15],
        "rain"::[0.05, 0.30, 0.65]
    ];
    int weather_check_interval <- 1800;
    float weather_adversity <- 0.0;

    // Pausas de refeição
    int lunch_hour <- 12;
    int lunch_duration_min <- 60;
    int snack_hour <- 17;
    int snack_duration_min <- 30;

    // Falhas de equipamento
    float equipment_failure_prob <- 0.00005;
    int repair_min_cycles <- 60;
    int repair_max_cycles <- 300;
    float equip_severe_frac <- 0.0;
    int   repair_severe_min <- 7200;
    int   repair_severe_max <- 21600;
    int repair_remaining <- 0;

    // Ruído imprevisto
    float noise_prob_ext <- 0.0005;
    float noise_prob_int <- 0.0001;

    // Estatísticas
    int events_weather_change <- 0;
    int events_meal_break_entered <- 0;
    int events_equipment_failure <- 0;
    int events_noise <- 0;

    // Atualiza periodicamente o clima, sorteando o próximo estado a partir do atual.
    reflex update_weather when: (cycle mod weather_check_interval) = 0 and cycle > 0 {
        list<float> base <- weather_transitions[bb_weather];
        float p_sun <- base[0] * (1.0 - weather_adversity);
        float p_cloud <- base[1];
        float p_rain <- base[2] + base[0] * weather_adversity;
        list<float> probs <- [p_sun, p_cloud, p_rain];
        float r <- rnd(1.0);
        float accum <- 0.0;
        string new_weather <- bb_weather;

        loop i from: 0 to: length(weather_states) - 1 {
            accum <- accum + probs[i];
            if (r <= accum) {
                new_weather <- weather_states[i];
                break;
            }
        }

        if (new_weather != bb_weather) {
            write "[Environment] Clima: " + bb_weather + " → " + new_weather
                + " (hora " + bb_hour + ":" + (bb_minute < 10 ? "0" : "") + bb_minute + ")";
            string old_w <- bb_weather;
            ask first(Logger) { do log_weather_change(old_w, new_weather); }
            bb_weather <- new_weather;
            events_weather_change <- events_weather_change + 1;
        }
    }

    // Define a luz natural (dia, entardecer ou noite) conforme o horário.
    reflex update_daylight {
        string new_daylight;
        if (bb_hour >= 6 and bb_hour < 18) {
            new_daylight <- "day";
        } else if ((bb_hour = 5) or (bb_hour = 18)) {
            new_daylight <- "twilight";
        } else {
            new_daylight <- "night";
        }

        if (new_daylight != bb_daylight) {
            write "[Environment] Luz: " + bb_daylight + " → " + new_daylight
                + " (hora " + bb_hour + ")";
            string old_l <- bb_daylight;
            ask first(Logger) { do log_daylight_change(old_l, new_daylight); }
            bb_daylight <- new_daylight;
        }
    }

    // Liga e desliga as pausas de almoço e lanche nos horários fixos.
    reflex check_meal_breaks {
        bool was_on_break <- bb_on_meal_break;
        int now_min <- bb_hour * 60 + bb_minute;

        int lunch_start <- lunch_hour * 60;
        int lunch_end <- lunch_start + lunch_duration_min;
        int snack_start <- snack_hour * 60;
        int snack_end <- snack_start + snack_duration_min;

        bool in_lunch <- (now_min >= lunch_start) and (now_min < lunch_end);
        bool in_snack <- (now_min >= snack_start) and (now_min < snack_end);

        bb_on_meal_break <- in_lunch or in_snack;

        if (bb_on_meal_break and not was_on_break) {
            string which <- in_lunch ? "ALMOÇO" : "LANCHE";
            write "[Environment] Pausa de " + which + " iniciada (hora " + bb_hour
                + ":" + (bb_minute < 10 ? "0" : "") + bb_minute + ")";
            events_meal_break_entered <- events_meal_break_entered + 1;
            ask first(Logger) { do log_meal_break("start", which); }
        }
        if (was_on_break and not bb_on_meal_break) {
            write "[Environment] Pausa encerrada — retomando atividades";
            ask first(Logger) { do log_meal_break("end", ""); }
        }
    }

    // Durante as filmagens, pode ocorrer uma falha de equipamento que exige reparo.
    reflex roll_equipment_failure when: bb_phase = "SHOOTING" and bb_equipment_ok {
        if (flip(equipment_failure_prob)) {
            bb_equipment_ok <- false;
            if (flip(equip_severe_frac)) {
                repair_remaining <- rnd(repair_severe_min, repair_severe_max);
            } else {
                repair_remaining <- rnd(repair_min_cycles, repair_max_cycles);
            }
            events_equipment_failure <- events_equipment_failure + 1;
            write "[Environment] FALHA DE EQUIPAMENTO! Reparo previsto: "
                + repair_remaining + " ciclos";
            int rep_cyc <- repair_remaining;
            ask first(Logger) { do log_equipment_failure("failure", rep_cyc); }
        }
    }

    // Durante um take, pode surgir um ruído inesperado que estraga a gravação.
    reflex roll_noise when: bb_take_in_progress and bb_current_scene != nil {
        float p <- (bb_current_scene.environment = "EXT") ? noise_prob_ext : noise_prob_int;
        if (flip(p)) {
            bb_noise_event <- true;
            events_noise <- events_noise + 1;
            write "[Environment] RUÍDO imprevisto durante o take (cena "
                + bb_current_scene.id + ", " + bb_current_scene.environment + ")!";
        }
    }

    // Conta o tempo de reparo e devolve o equipamento quando termina.
    reflex tick_repair when: not bb_equipment_ok {
        repair_remaining <- repair_remaining - 1;
        if (repair_remaining <= 0) {
            bb_equipment_ok <- true;
            repair_remaining <- 0;
            write "[Environment] Equipamento reparado — produção pode continuar";
            ask first(Logger) { do log_equipment_failure("repaired", 0); }
        }
    }

    // Painel visual com clima, luz e indicadores de pausa e falha.
    aspect base {
        rgb weather_color <- bb_weather = "sunny" ? #gold
                          : (bb_weather = "cloudy" ? #lightgray : #steelblue);
        rgb light_color   <- bb_daylight = "day" ? #lightyellow
                          : (bb_daylight = "twilight" ? #orange : #midnightblue);

        draw circle(5) at: location color: weather_color border: #black;
        draw square(5) at: location + {8, 0} color: light_color border: #black;
        if (bb_on_meal_break) {
            draw triangle(5) at: location + {16, 0} color: #yellow border: #black;
        }
        if (not bb_equipment_ok) {
            draw circle(5) at: location + {24, 0} color: #red border: #black;
        }

        draw "Env: " + bb_weather + "/" + bb_daylight
            + (bb_on_meal_break ? " [PAUSA]" : "")
            + (not bb_equipment_ok ? " [FALHA]" : "")
            at: location + {0, 9} color: #black size: 10;
    }
}
