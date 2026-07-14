/**
* Name: globals
* Author: rafae
* Description: Guarda as variáveis compartilhadas (o "quadro de avisos") que
*              vários agentes leem e escrevem. Ficam reunidas aqui para que as
*              species possam importar este arquivo e usá-las sem erro no editor.
*/

model globals

import "../models/species/Scene.gaml"
import "../models/species/FilmSet.gaml"

global {
    // Quadro de avisos — estado que os agentes compartilham
    Scene bb_current_scene <- nil;
    FilmSet bb_active_set <- nil;
    string bb_phase <- "IDLE";
    int bb_time_period <- 0;

    // Pressão do assistente de direção sobre a filmagem
    float bb_ad_pressure <- 0.0;

    // Estado do ambiente
    string bb_weather <- "sunny";

    string bb_daylight <- "day";

    bool bb_on_meal_break <- false;

    bool bb_equipment_ok <- true;

    int bb_hour <- 6;
    int bb_minute <- 0;

    string bb_scheduling_strategy <- "by_location";

    float bb_seed_used <- 0.0;

    float bb_technical_quality <- 0.70;

    bool bb_take_in_progress <- false;

    // Controle de dias de filmagem
    int bb_day_count <- 0;
    string bb_day_type <- "day";
    bool bb_window_open <- false;

    bool bb_noise_event <- false;

    bool bb_cast_at_limit <- false;

    float bb_quality_threshold <- 0.70;

    // Dados dos filmes reais carregados
    string bb_film_slug <- "";
    map<int,int> ds_shoot_day <- [];

    // Cópias dos parâmetros do experimento
    string bb_run_tag <- "baseline";
    float  bb_night_scene_frac <- 0.0;
    float  bb_difficulty_bias <- 0.0;
    float  bb_ext_sunny_required_prob <- 0.4;
    float bb_p_quality_threshold <- 0.70;
    float bb_p_experimentalism <- 0.3;
    int   bb_p_max_takes <- 50;
    int   bb_p_intertake_min <- 60;
    int   bb_p_intertake_max <- 300;
    float bb_p_diff_cooldown <- 0.20;
    int   bb_p_plan_setup <- 0;
    float bb_p_crew_exhaustion <- 0.6;
    int   bb_p_soft_wrap_offset <- 2;
    float bb_p_noise_ext <- 0.0005;
    float bb_p_noise_int <- 0.0001;
    int   bb_p_noise_resetup <- 0;
    float bb_p_weather_adversity <- 0.0;
    float bb_p_equip_severe <- 0.0;
    float  bb_p_lambda_f <- 0.0004;
    float  bb_p_lambda_r <- 0.00007;
    float  bb_p_idle_bonus <- 3.3;
    string bb_p_strategy <- "adaptive";
    bool   bb_ext_rain_sensitive <- false;

    // Coordenação de itens entre figurinista e assistente de direção
    bool        bb_ad_items_aware <- false;
    list<Scene> bb_item_blocked_scenes <- [];
}
