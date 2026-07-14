/**
* Name: CostumeItem
* Author: rafae
* Description: Peça de figurino que pode ser carregada por um agente,
*              esquecida no set ou depositada. Segue quem a carrega e,
*              quando esquecida, fica visível para ser buscada.
*/


model CostumeItem
import "CostumeDesigner.gaml"
import "FilmSet.gaml"

species CostumeItem {
    string item_name <- "Costume";
    int importance <- 3;
    list<Scene> required_for_scenes <- [];
    bool forgotten <- false;

    CostumeDesigner owner <- nil;

    FilmSet home_set <- nil;

    point set_offset <- {0, 0};

    bool is_carried <- true;

    point carry_offset <- {0, 0};
    bool _was_carried <- false;

    // Sorteia a posição em torno de quem carrega o item ao começar a produção.
    init {
        if (is_carried) {
            carry_offset <- {rnd(-8.0, 8.0), rnd(-8.0, 8.0)};
            _was_carried <- true;
        }
    }

    // Quando o item passa a ser carregado, escolhe uma nova posição em torno do agente.
    reflex refresh_carry_offset {
        if (is_carried and not _was_carried) {
            carry_offset <- {rnd(-8.0, 8.0), rnd(-8.0, 8.0)};
        }
        _was_carried <- is_carried;
    }

    // Enquanto carregado, acompanha o agente dono.
    reflex follow_owner when: is_carried and owner != nil {
        location <- owner.location + carry_offset;
    }

    // Quando não está sendo carregado, fica parado junto ao set.
    reflex stick_to_set when: (not is_carried) and home_set != nil {
        location <- home_set.location + set_offset;
    }

    // Desenha o item só quando esquecido, para chamar atenção.
    aspect base {
        if (forgotten) {
            float sz <- 1.8 + importance * 0.5;
            draw circle(sz) color: #red border: #black;
            draw item_name + " [" + importance + "]"
                at: {location.x + sz + 0.3, location.y + sz + 0.3}
                color: #black size: 5;
        }
    }
}