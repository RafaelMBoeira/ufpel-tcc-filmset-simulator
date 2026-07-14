/**
* Name: CostumeDesigner
* Author: rafae
* Description: Figurinista. Carrega itens de figurino entre os sets e, ao mudar
*              de set, pode acabar esquecendo alguns itens para trás. Quanto
*              menos importante o item, maior a chance de ser esquecido. O
*              esquecimento só é descoberto depois, na auditoria do próximo set.
*/

model CostumeDesigner
import "FilmSet.gaml"
import "CostumeItem.gaml"
import "Scene.gaml"
import "CrewMember.gaml"
import "Logger.gaml"
import "../../includes/globals.gaml"

species CostumeDesigner parent: CrewMember {
    list<CostumeItem> carried_items <- [];

    float base_forget_prob <- 0.30;

    FilmSet last_target_packed <- nil;

    Scene last_audited_scene <- nil;

    list<Scene> scenes_shot_here <- [];
    FilmSet _shot_list_set <- nil;

    // Estatísticas
    int items_dropped_total <- 0;
    int items_audit_flagged <- 0;

    // Avisa o assistente de direção sobre cenas cujo item ainda não chegou ao set certo.
    reflex publish_item_blocks when: bb_ad_items_aware {
        list<CostumeItem> reqd <- CostumeItem where (not empty(each.required_for_scenes));
        list<Scene> blocked <- [];
        loop it over: reqd {
            loop s over: it.required_for_scenes {
                bool in_place <- (it.home_set = s.target_set)
                    or (it.is_carried and it.owner != nil);
                if (not in_place) { blocked <- blocked + s; }
            }
        }
        bb_item_blocked_scenes <- remove_duplicates(blocked);
    }

    // Guarda quais cenas já foram gravadas no set atual.
    reflex track_shot_scene when:
        bb_current_scene != nil
        and current_set != nil
        and current_set = bb_active_set {

        if (current_set != _shot_list_set) {
            scenes_shot_here <- [];
            _shot_list_set <- current_set;
        }

        if (not (scenes_shot_here contains bb_current_scene)) {
            add bb_current_scene to: scenes_shot_here;
        }
    }

    // Ao trocar de set, pode deixar itens para trás sem perceber.
    reflex pack_for_departure when:
        (target_set != nil)
        and (current_set != nil)
        and (target_set != current_set)
        and (target_set != last_target_packed) {

        list<CostumeItem> eligible <- carried_items where (
            not empty(each.required_for_scenes inter scenes_shot_here)
        );

        loop item over: eligible {
            float drop_p <- base_forget_prob * (1.0 - (item.importance - 1) / 4.0);
            if (flip(drop_p)) {
                ask item {
                    is_carried <- false;
                    owner <- nil;
                    home_set <- myself.current_set;
                    set_offset <- {rnd(-4.0, 4.0), rnd(-4.0, 4.0)};
                }
                remove item from: carried_items;
                items_dropped_total <- items_dropped_total + 1;
                write name + ": deixou " + item.item_name
                    + " (imp=" + item.importance + ", p=" + (drop_p with_precision 2) + ")"
                    + " em " + current_set.name + " (não percebeu)";
                string item_n <- item.item_name;
                int item_i <- item.importance;
                string set_n <- current_set.name;
                ask first(Logger) {
                    do log_item_dropped(item_n, item_i, set_n, drop_p);
                }
            }
        }

        last_target_packed <- target_set;
    }

    // Recolhe os itens que estão no set onde o figurinista está parado.
    reflex pickup_items_here when:
        current_set != nil
        and (target_set = nil or target_set = current_set) {
        list<CostumeItem> here <- CostumeItem where
            ((not each.is_carried) and (each.home_set = current_set) and (not each.forgotten));
        loop item over: here {
            ask item {
                is_carried <- true;
                owner <- myself;
                home_set <- nil;
                forgotten <- false;
            }
            add item to: carried_items;
            write name + ": pegou " + item.item_name + " em " + current_set.name;
        }
    }

    // Ao chegar num set para uma cena nova, confere se todos os itens necessários estão presentes.
    reflex audit_scene_requirements when:
        bb_current_scene != nil
        and bb_current_scene != last_audited_scene
        and current_set != nil
        and current_set = bb_active_set {

        list<CostumeItem> required <- CostumeItem where
            (each.required_for_scenes contains bb_current_scene);

        list<CostumeItem> missing <- required where (
            not (carried_items contains each)
            and not (each.home_set = current_set)
            and not (each.is_carried and each.owner = nil)
        );

        loop item over: missing {
            if (item.home_set != nil) {
                if (not item.forgotten) {
                    ask item { forgotten <- true; }
                    items_audit_flagged <- items_audit_flagged + 1;
                    write name + ": AUDITORIA — " + item.item_name
                        + " (imp=" + item.importance + ") está em " + item.home_set.name
                        + ", precisa vir para " + current_set.name;
                    string flagged_n <- item.item_name;
                    int flagged_i <- item.importance;
                    string flagged_set <- item.home_set.name;
                    int needed_scene <- bb_current_scene.id;
                    ask first(Logger) {
                        do log_item_forgotten(flagged_n, flagged_i, flagged_set, needed_scene);
                    }
                }
            } else {
                write name + ": AUDITORIA — " + item.item_name + " não foi preparado!";
            }
        }

        if (empty(missing)) {
            write name + ": AUDITORIA — cena " + bb_current_scene.id
                + ": todos os " + length(required) + " itens necessários presentes";
        }

        int sc_id_log <- bb_current_scene.id;
        int req_n <- length(required);
        int miss_n <- length(missing);
        ask first(Logger) {
            do log_audit(sc_id_log, req_n, miss_n);
        }

        last_audited_scene <- bb_current_scene;
    }

    // Desenho do figurinista com a contagem de itens que carrega.
    aspect base {
        draw triangle(5) color: rgb("purple") border: rgb("black");
        draw "Fig (" + length(carried_items) + ")"
            at: {location.x + 3, location.y + 3}
            color: rgb("black") size: 6;
    }
}
