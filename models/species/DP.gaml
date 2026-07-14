/**
* Name: DP (Diretor de Fotografia)
* Author: rafae
* Description: Cuida da qualidade técnica da imagem. Traduz o clima e a luz
*              gerados pelo Environment em quanto a cena filmada fica boa ou
*              ruim. Quando as condições estão ruins em cenas externas, decide
*              compensar com luz artificial, o que reduz parte da perda, mas
*              nunca por completo. O Diretor observa essa avaliação de qualidade.
*/

model DP

import "Scene.gaml"
import "FilmSet.gaml"
import "CrewMember.gaml"
import "../../includes/globals.gaml"

species DP control: simple_bdi parent: CrewMember {

    // Parâmetros da qualidade técnica
    float dp_competence <- 0.85;
    float light_penalty <- 0.35;
    float weather_penalty <- 0.30;
    float noise_amplitude <- 0.04;

    // Compensação com luz artificial
    float max_compensation <- 0.60;
    float compensation_rate <- 0.005;
    float compensation_level <- 0.0;

    // Avaliação técnica atual do DP
    float technical_quality <- 0.70;

    Scene last_seen_scene <- nil;

    // Marca de condições ruins
    predicate conditions_adverse <- new_predicate("conditions_adverse");

    // Calcula quanto as condições atuais atrapalham a cena (só afeta cenas externas).
    float raw_penalty {
        if (bb_current_scene = nil) { return 0.0; }
        if (bb_current_scene.environment = "INT") { return 0.0; }

        float p <- 0.0;
        if (bb_current_scene.required_light != "any"
            and bb_current_scene.required_light != bb_daylight) {
            p <- p + light_penalty;
        }
        if (bb_current_scene.required_weather != "any"
            and bb_current_scene.required_weather != bb_weather) {
            p <- p + weather_penalty;
        }
        return p;
    }

    // Calcula e publica a qualidade técnica da cena enquanto está filmando.
    reflex update_technical_quality when: bb_phase = "SHOOTING" and bb_current_scene != nil {
        if (bb_current_scene != last_seen_scene) {
            compensation_level <- 0.0;
            last_seen_scene <- bb_current_scene;
        }

        float penalty <- raw_penalty();
        float mitigated <- penalty * (1.0 - compensation_level);
        float tech <- dp_competence - mitigated + rnd(-noise_amplitude, noise_amplitude);
        technical_quality <- min(1.0, max(0.0, tech));
        bb_technical_quality <- technical_quality;
    }

    // Percebe quando as condições estão ruins e decide começar ou parar de compensar.
    perceive target: self {
        bool should_compensate <- (bb_phase = "SHOOTING")
            and (bb_current_scene != nil)
            and (raw_penalty() > 0.0)
            and (compensation_level < max_compensation);

        if (should_compensate and not has_belief(conditions_adverse)) {
            do add_belief(conditions_adverse);
            write name + ": condições adversas (penalidade=" + (raw_penalty() with_precision 2)
                + ") — iniciando compensação";
        }
        if (not should_compensate and has_belief(conditions_adverse)) {
            do remove_belief(conditions_adverse);
            do remove_intention(conditions_adverse, true);
        }
    }

    // Transforma a percepção de condições ruins em vontade de compensar.
    rule belief: conditions_adverse new_desire: conditions_adverse strength: 5.0;

    // Vai montando a luz artificial aos poucos enquanto a compensação é necessária.
    plan compensate intention: conditions_adverse {
        compensation_level <- min(max_compensation, compensation_level + compensation_rate);
    }

    // Desenho do DP com o nível de compensação em curso.
    aspect base {
        draw square(4) color: #teal border: #black;
        draw "DP"
            + (compensation_level > 0.0 ? " " + int(compensation_level * 100) + "%" : "")
            at: {location.x + 3, location.y + 3} color: #black size: 6;
    }
}
