/**
* Name: Runner
* Author: rafae
* Description: Agente que corre atrás de itens esquecidos nos sets e os leva
*              até o set que está gravando. Ao contrário da equipe, não fica
*              parado num lugar fixo nem entra na contagem de pessoas do set:
*              só passa, pega o que falta e entrega onde a ação está
*              acontecendo, priorizando sempre o item mais importante.
*/

model Runner

import "FilmSet.gaml"
import "CostumeItem.gaml"
import "Logger.gaml"
import "../../includes/globals.gaml"

species Runner skills: [moving] control: simple_bdi {
    string name <- "Runner";
    point base_location <- {0, 0};
    point home_location <- {0, 0};
    bool  has_home <- false;
    float run_speed <- 3.0;
    float pickup_radius <- 2.0;
    int   max_carry <- 3;

    CostumeItem current_request <- nil;
    list<CostumeItem> carried_items <- [];

    // Estatísticas
    int items_fetched_total <- 0;
    float total_distance <- 0.0;
    point last_position <- {0, 0};

    // Situações que o Runner reconhece
    predicate request_available <- new_predicate("request_available");
    predicate at_pickup <- new_predicate("at_pickup");
    predicate at_delivery <- new_predicate("at_delivery");

    // Guarda a posição inicial.
    init {
        last_position <- location;
    }

    // Observa se há item para buscar e se já chegou ao ponto de pegar ou de entregar.
    perceive target: self {
        if (current_request = nil and empty(carried_items)) {
            list<CostumeItem> available <- CostumeItem where
                (each.forgotten and each.home_set != nil);
            if (not empty(available) and not has_belief(request_available)) {
                do add_belief(request_available);
            }
        }

        if (current_request != nil and empty(carried_items)
            and current_request.home_set != nil) {
            float d <- (self.location) distance_to (current_request.home_set.location);
            if (d < pickup_radius and not has_belief(at_pickup)) {
                do add_belief(at_pickup);
            }
        }

        if (not empty(carried_items) and bb_active_set != nil) {
            float d <- (self.location) distance_to (bb_active_set.location);
            if (d < pickup_radius and not has_belief(at_delivery)) {
                do add_belief(at_delivery);
            }
        }
    }

    // Ordem de prioridade: entregar vem antes de pegar, que vem antes de aceitar nova tarefa.
    rule belief: at_delivery new_desire: at_delivery strength: 9.0;
    rule belief: at_pickup new_desire: at_pickup strength: 8.0;
    rule belief: request_available new_desire: request_available strength: 5.0;

    // Escolhe qual item buscar: o mais importante e, em empate, o mais próximo.
    plan pick_request intention: request_available {
        list<CostumeItem> available <- CostumeItem where
            (each.forgotten and each.home_set != nil);

        if (not empty(available)) {
            int max_imp <- max(available collect each.importance);
            list<CostumeItem> top_tier <- available where (each.importance = max_imp);

            CostumeItem chosen <- top_tier with_min_of ((self.location) distance_to (each.location));
            if (chosen != nil and chosen.home_set != nil) {
                current_request <- chosen;
                write name + ": aceito buscar " + chosen.item_name
                    + " (imp=" + chosen.importance + ") em " + chosen.home_set.name;
            }
        }

        do remove_belief(request_available);
        do remove_intention(request_available, true);
    }

    // Ao chegar no set, pega o item alvo e outros esquecidos ali até encher a capacidade.
    plan pickup_item intention: at_pickup {
        if (current_request != nil and current_request.home_set != nil) {
            FilmSet here <- current_request.home_set;
            string here_name <- here.name;
            string target_name <- current_request.item_name;

            list<CostumeItem> here_items <- CostumeItem where
                (each.forgotten and each.home_set = here);
            here_items <- reverse(here_items sort_by each.importance);

            int capacity_left <- max_carry - length(carried_items);
            list<CostumeItem> to_grab <- first(capacity_left, here_items);

            loop item over: to_grab {
                ask item {
                    is_carried <- true;
                    owner <- nil;
                    home_set <- nil;
                    forgotten <- false;
                }
                add item to: carried_items;
            }

            int n_extras <- length(to_grab) - 1;
            write name + ": peguei " + length(to_grab) + " item(s) em " + here_name
                + " (alvo: " + target_name
                + (n_extras > 0 ? ", + " + n_extras + " oportunista(s)" : "")
                + ") — entregando em "
                + (bb_active_set != nil ? bb_active_set.name : "??");

            int n_grabbed <- length(to_grab);
            ask first(Logger) {
                do log_runner_pickup(n_grabbed, n_extras, here_name, target_name);
            }
        }
        current_request <- nil;

        do remove_belief(at_pickup);
        do remove_intention(at_pickup, true);
    }

    // Entrega tudo o que está carregando no set que está gravando.
    plan deliver_item intention: at_delivery {
        if (not empty(carried_items) and bb_active_set != nil) {
            int n <- length(carried_items);
            loop item over: copy(carried_items) {
                ask item {
                    is_carried <- false;
                    home_set <- bb_active_set;
                    set_offset <- {rnd(-4.0, 4.0), rnd(-4.0, 4.0)};
                    forgotten <- false;
                }
                items_fetched_total <- items_fetched_total + 1;
            }
            carried_items <- [];
            string active_set_name <- bb_active_set.name;
            write name + ": entreguei " + n + " item(s) em " + active_set_name;
            ask first(Logger) {
                do log_runner_delivery(n, active_set_name);
            }
        }

        do remove_belief(at_delivery);
        do remove_intention(at_delivery, true);
    }

    // No fim do dia, só vai pra casa depois de recolher e entregar tudo que faltava.
    reflex go_home when: has_home and not bb_window_open
        and current_request = nil and empty(carried_items)
        and empty(CostumeItem where (each.forgotten and each.home_set != nil)) {
        float d <- (self.location) distance_to home_location;
        if (d > pickup_radius) {
            do goto target: home_location speed: run_speed;
        }
    }

    // Vai até o set onde está o item que precisa pegar.
    reflex move_to_pickup when: current_request != nil and empty(carried_items)
        and current_request.home_set != nil {
        do goto target: current_request.home_set.location speed: run_speed;
    }

    // Leva os itens carregados até o set que está gravando.
    reflex move_to_delivery when: not empty(carried_items) and bb_active_set != nil {
        do goto target: bb_active_set.location speed: run_speed;
    }

    // Quando não tem tarefa, fica perto do set ativo em vez de num ponto fixo.
    reflex return_to_base when: bb_window_open and current_request = nil and empty(carried_items) {
        point home <- (bb_active_set != nil) ? bb_active_set.location : base_location;
        float d <- (self.location) distance_to home;
        if (d > pickup_radius) {
            do goto target: home speed: run_speed * 0.6;
        }
    }

    // Faz os itens carregados acompanharem o Runner na tela.
    reflex carry_visual when: not empty(carried_items) {
        loop item over: carried_items {
            ask item {
                location <- myself.location + carry_offset;
            }
        }
    }

    // Soma a distância percorrida.
    reflex track_distance {
        total_distance <- total_distance + ((self.location) distance_to last_position);
        last_position <- location;
    }

    // Desenho do Runner, com a cor indicando o estado.
    aspect base {
        rgb c <- (not empty(carried_items)) ? #gold
              : (current_request != nil ? #orange : #lightblue);
        draw triangle(4) color: c border: #black rotate: heading;

        string label <- (not empty(carried_items))
            ? ("→" + length(carried_items))
            : (current_request != nil
                ? ("→" + current_request.home_set.name)
                : "ocioso");
        draw "Run " + label
            at: {location.x + 3, location.y - 3} color: #black size: 6;
    }
}
