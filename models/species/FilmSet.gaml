/**
* Name: FilmSet
* Author: rafae
* Description: Locação de filmagem que passa por três fases até ficar pronta:
*              sem preparo, em preparação e pronta para gravar.
*/

model FilmSet

import "Scene.gaml"
import "CrewMember.gaml"

// Locação de filmagem que se prepara conforme a equipe chega.
species FilmSet control: fsm {
	string name;
	string current_state <- "UNPREPARED";
	
	int people_on_set <- 0;
	int staff_size <- 5;
	int set_size <- 1;
	float prep_progress <- 0.0;
	float prep_rate <- 0.1;
	
	list<CrewMember> on_set <- [];
	list<Scene> scenes <- [];
	
	// Sem preparo: começa a preparar quando chega gente ao set.
	state UNPREPARED initial: true {
		transition to: PREPARING when: (people_on_set > 0 and prep_progress < 100) {
			current_state <- "PREPARING";
		} 
	}	
	
	// Em preparação: fica pronta quando o preparo termina e a equipe está completa.
	state PREPARING {
		transition to: READY when: prep_progress >= 100 and people_on_set >= staff_size {
			current_state <- "READY";

			int crew_count <- length(on_set);
			float r <- max(10.0, 4.0 + crew_count * 0.8);
			loop i from: 0 to: crew_count - 1 {
				float angle <- (360.0 / crew_count) * i;
				ask on_set at i {
					location <- {myself.location.x + r*cos(angle), myself.location.y + r*sin(angle)};
				}
			}
		}
		transition to: UNPREPARED when: people_on_set <= 0 {
			current_state <- "UNPREPARED";
			prep_progress <- 0.0;
		}
	}
	
	// Avança o preparo conforme a equipe presente e o tamanho do set.
	reflex update_preparation when: current_state = "PREPARING" {

        float ratio <- (staff_size > 0) ? (float(people_on_set) / float(staff_size)) : 0.0;
        ratio <- min(1.0, ratio);

        float delta <- (ratio / float(max(1, set_size))) * prep_rate;
        prep_progress <- min(100.0, prep_progress + delta);
    }
    
	// Pronta: volta a ficar sem preparo se todos deixarem o set.
	state READY {
		transition to: UNPREPARED when: people_on_set <= 0 {
			current_state <- "UNPREPARED";
			prep_progress <- 0.0;
		}
	}

    // Desenha o set com cor por estado e etiquetas de inventário e progresso.
    aspect base {
    	float base_size <- 10.0;
    	rgb c <- rgb("red");

    	if (state = "PREPARING") { c <- rgb("orange"); }
    	if (state = "READY")     { c <- rgb("green"); }

        draw square(base_size * set_size) color: c border: rgb("black");
        draw name
            at: {location.x + 3.5, location.y + 3.5}
            color: rgb("black") size: 6;

        int deposited <- length(CostumeItem where
            (each.home_set = self and not each.is_carried and not each.forgotten));
        if (deposited > 0) {
            draw "inv:" + deposited
                at: {location.x - 4, location.y - 4}
                color: #darkblue size: 6;
        }

        if (bb_active_set = self and bb_current_scene != nil) {
            int required <- length(CostumeItem where
                (each.required_for_scenes contains bb_current_scene));
            if (required > 0) {
                int missing <- length(CostumeItem where
                    ((each.required_for_scenes contains bb_current_scene) and each.forgotten));
                int present <- required - missing;
                rgb badge_c <- (missing = 0) ? #darkgreen : #darkorange;
                draw "Cena " + bb_current_scene.id + ": " + present + "/" + required
                    at: {location.x - 4, location.y + base_size * set_size + 1}
                    color: badge_c size: 7;
            }
        }
    }
}

