/**
* Name: CrewMember
* Author: rafae
* Description: Agente base de todos os membros da equipe. Cuida da
*              movimentação entre sets e do controle de quem está presente.
*/

model CrewMember
import "FilmSet.gaml"
import "Scene.gaml"

species CrewMember skills: [moving] {
	string name <- "CrewMember";
	Scene current_scene <- nil;
	FilmSet current_set <- nil;
    FilmSet target_set <- nil;
    bool is_ready <- false;

    // Casa para onde o membro volta no fim do dia
    point home_location <- {0.0, 0.0};
    bool has_home <- false;

    // Caminha até o set indicado
    reflex move_to_target when: target_set != nil and target_set != current_set {
        do goto target: target_set speed: 2.0;
    }

    // No fim do dia, quem tem casa volta pra ela
    reflex go_home when: has_home and not world.bb_window_open {
        if (current_set != nil) {
            do leave_current_set;
        }
        target_set <- nil;
        if (distance_to(self.location, home_location) > 1.0) {
            do goto target: home_location speed: 2.0;
        }
    }

    // Registra a chegada do membro ao set
    reflex arrived when: (target_set != nil) and (distance_to(self.location, target_set.location) < 1.0) and (current_set != target_set) {
        current_set <- target_set;
        ask current_set {
        	people_on_set <- people_on_set + 1;
        	add myself to: on_set;
        }
        is_ready <- true;
        location <- target_set.location + {rnd(-7.0, 7.0), rnd(-7.0, 7.0)};
    }

    // Registra a saída do membro quando o destino muda
    reflex leaving when: (current_set != nil) and (target_set != nil) and (target_set != current_set) and (current_set.on_set contains self) {
    	ask current_set {
    		people_on_set <- people_on_set - 1;
        	remove myself from: on_set;
    	}
    	is_ready <- false;
    }

    // Faz o membro deixar o set atual
    action leave_current_set {
        if (current_set != nil) {
            ask current_set {
                if (myself in on_set) {
                    people_on_set <- people_on_set - 1;
                    remove myself from: on_set;
                }
            }
            current_set <- nil;
            is_ready <- false;
        }
    }

    // Desenho do membro no mapa
    aspect base {
        draw circle(2) color: rgb("purple") border: rgb("black");
    }
}
