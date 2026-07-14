/**
* Name: AssistantDirector
* Author: rafae
* Description: Agente central que monta o cronograma do dia e coordena a equipe,
*              decidindo qual cena gravar, quando descansar e quando encerrar.
*/

model AssistantDirector
import "Scene.gaml"
import "FilmSet.gaml"
import "CrewMember.gaml"
import "Actor.gaml"
import "Logger.gaml"
import "../../includes/globals.gaml"

species AssistantDirector skills: [moving] control: simple_bdi parent: CrewMember {

	// Tempo
	int second <- 0;
	int minute <- 0;
	int hour <- 6;

	int current_time_period <- 0;
	map<int, int> period_duration <- [0::10*60, 1::3*60, 2::5*60];

	// Referências a outros agentes
	list<Scene> scenes <- [];
	list<FilmSet> sets <- [];
	list<CrewMember> crew_members <- [];
	list<Actor> actors <- [];

	// Estado de planejamento
	list<Scene> todays_plan <- [];
	list<FilmSet> visited_today <- [];
	int plan_index <- 0;
	bool bootstrapped <- false;

	// Estratégia de escalonamento
	string scheduling_strategy <- "by_location";

	// Pesos da estratégia híbrida
	float hybrid_w_difficulty <- 0.4;
	float hybrid_w_continuity <- 0.3;
	float hybrid_w_duration   <- 0.3;

	// Parâmetros da estratégia adaptativa
	int   adaptive_K <- 5;
	int   adaptive_patience <- 2;
	float accept_margin <- 0.2;
	int   rest_chunk <- 600;
	int   wait_chunk <- 300;
	int   item_wait_timeout <- 1200;
	int   item_wait_started <- -1;
	int   rest_remaining <- 0;
	string last_block_reason <- "none";
	bool   in_idle_streak <- false;
	Scene forced_next <- nil;

	// Pré-classificação da próxima ação
	Scene  pending_choice <- nil;
	string scene_block_reason <- "none";

	// Janelas de trabalho por tipo de diária
	int day_call_hour <- 8;     int day_wrap_hour <- 18;
	int night_call_hour <- 18;  int night_wrap_hour <- 24;
	bool type_decided_today <- false;
	bool day_done <- false;

	// Encerramento do dia
	string wrap_reason <- "none";
	int day_soft_wrap_offset <- 2;
	float crew_exhaustion_level <- 0.6;

	// Preparação de cada plano (câmera, luz e marcação)
	int   plan_setup_base <- 1200;
	float plan_setup_diff_factor <- 0.2;
	int   setup_remaining <- 0;

	// Situações que o AD reconhece
	predicate day_started <- new_predicate("day_started");
	predicate interrupt_scene <- new_predicate("interrupt_scene");
	predicate scene_needed <- new_predicate("scene_needed");
	predicate scene_transition <- new_predicate("scene_transition");
	predicate set_ready <- new_predicate("set_ready");
	predicate day_complete <- new_predicate("day_complete");
	predicate day_type_needed <- new_predicate("day_type_needed");
	predicate wrap_needed <- new_predicate("wrap_needed");

	// Avança o relógio da simulação e atualiza o período do dia.
	reflex update_time {
    	second <- (second + 1) mod 60;

    	if (second = 0) {
        	minute <- (minute + 1) mod 60;

        	if (minute = 0) {
            	hour <- (hour + 1) mod 24;
        	}
    	}

    	if (hour >= 6 and hour < 16) {
    		current_time_period <- 0;
    	} else if (hour >= 16 and hour < 19) {
    		current_time_period <- 1;
    	} else {
    		current_time_period <- 2;
    	}

    	bb_time_period <- current_time_period;
    	bb_hour <- hour;
    	bb_minute <- minute;
	}

	// Controla o relógio da diária: abre a janela de trabalho e sinaliza quando é hora de decidir o tipo do dia ou encerrar.
	reflex day_controller {
		if (hour = 4 and minute = 0 and second = 0) {
			type_decided_today <- false;
			day_done <- false;
		}
		if (not type_decided_today and hour >= 5 and not bb_window_open
			and not has_belief(day_type_needed)) {
			do add_belief(day_type_needed);
		}

		bool now_open <- window_is_open_now();
		if (now_open and not bb_window_open and not day_done and type_decided_today) {
			bb_window_open <- true;
			bb_day_count <- bb_day_count + 1;
			write "AD: === DIÁRIA " + bb_day_count + " (" + bb_day_type + ") iniciada às " + hour + "h ===";
			int dc <- bb_day_count;
			string dt <- bb_day_type;
			ask first(Logger) { do log_event("day_start", "\"day\":" + dc + ",\"type\":\"" + dt + "\""); }
			do add_belief(day_started);
		}

		if (bb_window_open and not has_belief(wrap_needed)) {
			int wrap_h <- (bb_day_type = "night") ? night_wrap_hour : day_wrap_hour;
			float spent_frac <- empty(actors) ? 0.0 : (actors count each.is_spent) / float(length(actors));
			if (not window_is_open_now()) {
				wrap_reason <- "hard_stop";
				do add_belief(wrap_needed);
			} else if (hour >= (wrap_h - day_soft_wrap_offset) and spent_frac >= crew_exhaustion_level) {
				wrap_reason <- "protect_crew";
				do add_belief(wrap_needed);
			}
		}
	}

	// A janela de trabalho está aberta agora, conforme o tipo do dia.
	bool window_is_open_now {
		if (bb_day_type = "night") {
			return (hour >= night_call_hour and hour < night_wrap_hour);
		}
		return (hour >= day_call_hour and hour < day_wrap_hour);
	}

	// Uma cena é noturna quando é externa e precisa de luz de noite.
	bool scene_is_night(Scene s) {
		return (s.environment = "EXT") and (s.required_light = "night");
	}
	bool scene_day_compatible(Scene s) { return not scene_is_night(s); }

	// A cena combina com o tipo do dia atual.
	bool scene_fits_today(Scene s) {
		return (bb_day_type = "night") ? scene_is_night(s) : scene_day_compatible(s);
	}

	// Encerra a diária e coloca o dia em pausa até a próxima.
	action wrap_day {
		bb_window_open <- false;
		day_done <- true;
		write "AD: --- WRAP da diária " + bb_day_count + " (" + bb_day_type + ") às " + hour + "h ---";
		int dc <- bb_day_count;
		ask first(Logger) { do log_event("day_wrap", "\"day\":" + dc + ",\"hour\":" + myself.hour); }
		bb_current_scene <- nil;
		bb_phase <- "IDLE";
		plan_index <- 0;
		rest_remaining <- 0;
		in_idle_streak <- false;
		if (has_belief(scene_needed)) { do remove_belief(scene_needed); }
		do remove_intention(scene_needed, true);
		if (has_belief(set_ready)) { do remove_belief(set_ready); }
		do remove_intention(set_ready, true);
		pending_choice <- nil;
		scene_block_reason <- "none";
	}

	// Mede a pressão sobre o diretor a partir do atraso da cena e do aperto do cronograma.
	reflex apply_pressure when: bb_phase = "SHOOTING" and bb_current_scene != nil {
		int takes <- bb_current_scene.takes_count;
		int expected_takes <- min(3, max(1, bb_current_scene.expected_shooting_time / max(1, bb_current_scene.duration)));
		float overrun <- max(0.0, (takes - expected_takes) / float(max(1, 5 - expected_takes)));

		int wrap_h <- (bb_day_type = "night") ? night_wrap_hour : day_wrap_hour;
		int seconds_to_wrap <- max(1, ((wrap_h - hour) * 3600) - (minute * 60) - second);

		list<Scene> remaining_today <- todays_plan where (not each.is_approved);
		int required_time <- sum(remaining_today collect each.expected_shooting_time);

		float schedule_tightness <- (required_time = 0)
			? 0.0
			: min(1.0, required_time / float(seconds_to_wrap));

		bb_ad_pressure <- min(1.0, overrun + 0.5 * schedule_tightness);

		bb_cast_at_limit <- cast_at_limit(bb_current_scene);
	}

	// O elenco da cena está no seu limite (alguém já não entrega bem).
	bool cast_at_limit(Scene s) {
		if (s = nil or empty(s.actors)) { return false; }
		return (s.actors count (each.readiness_for(s) != "CAN")) > 0;
	}

	// Zera a pressão quando não está filmando.
	reflex clear_pressure when: bb_phase != "SHOOTING" {
		bb_ad_pressure <- 0.0;
		bb_cast_at_limit <- false;
	}

	// Conta a pausa em andamento e, ao terminar, volta a procurar cena.
	reflex tick_rest when: rest_remaining > 0 {
		rest_remaining <- rest_remaining - 1;
		if (rest_remaining <= 0) {
			write "AD: pausa encerrada — reavaliando cenas.";
			do add_belief(scene_needed);
		}
	}

	// Lê a situação atual e decide se precisa de cena, se o set está pronto ou se convém interromper a gravação.
	perceive target: self {
		if (not bootstrapped) {
			bb_scheduling_strategy <- scheduling_strategy;
			bootstrapped <- true;
		}

		if (bb_window_open and rest_remaining <= 0
			and (bb_current_scene = nil or (bb_current_scene != nil and bb_current_scene.is_approved))) {
			if (not has_belief(scene_needed) and not empty(todays_plan)) {
				do add_belief(scene_needed);
			}
		}

		if (has_belief(scene_needed) and pending_choice = nil) {
			do compute_next_choice;
		}

		if (bb_active_set != nil and bb_active_set.current_state = "READY"
			and bb_phase = "SETUP" and setup_remaining <= 0 and not has_belief(set_ready)) {
			if (not scene_item_blocked(bb_current_scene)) {
				item_wait_started <- -1;
				do add_belief(set_ready);
			} else {
				if (item_wait_started < 0) { item_wait_started <- cycle; }
				if ((cycle - item_wait_started) >= item_wait_timeout) {
					item_wait_started <- -1;
					do add_belief(set_ready);
					ask first(Logger) {
						do log_event("ad_item_wait_timeout", "\"scene\":" + bb_current_scene.id);
					}
				}
			}
		}

		if (scheduling_strategy = "adaptive" and bb_phase = "SHOOTING"
			and bb_current_scene != nil and not bb_current_scene.is_approved
			and not has_belief(interrupt_scene)) {

			if (not scene_viable_now(bb_current_scene)) {
				do add_belief(interrupt_scene);
			}
			else if (bb_current_scene.takes_since_improvement >= adaptive_K
				and bb_current_scene.best_quality < bb_quality_threshold) {
				do add_belief(interrupt_scene);
			}
			else if (bb_current_scene.environment = "INT"
				and bb_current_scene.takes_count >= 1) {
				list<Scene> window <- todays_plan where (
					(not each.is_approved) and (each.environment = "EXT")
					and (each.target_set = bb_active_set)
					and (each.required_weather != "any")
					and scene_viable_now(each) and cast_can_deliver(each));
				if (not empty(window)) {
					forced_next <- first(window);
					do add_belief(interrupt_scene);
				}
			}
		}
	}

	// Converte as situações reconhecidas em objetivos, por ordem de prioridade.
	rule belief: wrap_needed new_desire: wrap_needed strength: 11.0;
	rule belief: day_type_needed new_desire: day_type_needed strength: 10.5;
	rule belief: day_started new_desire: day_started strength: 10.0;
	rule belief: interrupt_scene new_desire: interrupt_scene strength: 9.0;
	rule belief: scene_needed new_desire: scene_needed strength: 8.0;
	rule belief: scene_transition new_desire: scene_transition strength: 7.0;
	rule belief: set_ready new_desire: set_ready strength: 6.0;

	// Ordena as cenas disponíveis do período de acordo com a estratégia escolhida.
	list<Scene> order_pool_for_period(list<Scene> pool, FilmSet prev_set) {
		if (scheduling_strategy = "random") {
			return shuffle(pool);
		}
		if (scheduling_strategy = "by_difficulty_easy") {
			return pool sort_by each.difficulty;
		}
		if (scheduling_strategy = "by_difficulty_hard") {
			return reverse(pool sort_by each.difficulty);
		}
		if (scheduling_strategy = "hybrid") {
			return pool sort_by (hybrid_score(each, prev_set));
		}
		return order_by_location(pool, prev_set);
	}

	// A cena pode ser gravada agora, dado o clima e a luz do momento.
	bool scene_viable_now(Scene s) {
		if (s.environment != "EXT") { return true; }
		bool weather_ok <- (s.required_weather != "any")
			? (s.required_weather = bb_weather)
			: ((not bb_ext_rain_sensitive) or (bb_weather != "rain"));
		bool light_ok <- (s.required_light = "any") or (s.required_light = bb_daylight);
		return weather_ok and light_ok;
	}

	// O elenco da cena diz que consegue entregá-la (ninguém está esgotado demais).
	bool cast_can_deliver(Scene s) {
		if (empty(s.actors)) { return true; }
		return (s.actors count (each.readiness_for(s) = "CANNOT")) = 0;
	}

	// A cena está esperando um item que ainda não chegou ao set.
	bool scene_item_blocked(Scene s) {
		return bb_ad_items_aware and (bb_item_blocked_scenes contains s);
	}

	// Escolhe a melhor cena que dá para gravar agora, ou nada se estiver tudo bloqueado, anotando o motivo.
	Scene adaptive_choose {
		if (forced_next != nil and not forced_next.is_approved
			and scene_viable_now(forced_next) and cast_can_deliver(forced_next)
			and not scene_item_blocked(forced_next)) {
			Scene fn <- forced_next;
			forced_next <- nil;
			return fn;
		}
		forced_next <- nil;

		list<Scene> pending_all <- todays_plan where (not each.is_approved);
		if (empty(pending_all)) { last_block_reason <- "none"; return nil; }

		if (bb_active_set != nil) {
			list<Scene> here_viable <- pending_all where
				((each.target_set = bb_active_set) and scene_viable_now(each));
			if (not empty(here_viable)) {
				list<Scene> here_deliverable <- here_viable where cast_can_deliver(each);
				if (not empty(here_deliverable)) {
					list<Scene> here_ready <- here_deliverable where (not scene_item_blocked(each));
					if (not empty(here_ready)) {
						return here_ready with_min_of (todays_plan index_of each);
					}
					return here_deliverable with_min_of (todays_plan index_of each);
				} else {
					last_block_reason <- "fatigue";
					return nil;
				}
			}
		}

		list<Scene> viable <- pending_all where scene_viable_now(each);
		list<Scene> deliverable <- viable where cast_can_deliver(each);
		if (not empty(deliverable)) {
			list<Scene> ready <- deliverable where (not scene_item_blocked(each));
			if (not empty(ready)) {
				return ready with_min_of (todays_plan index_of each);
			}
			return deliverable with_min_of (todays_plan index_of each);
		}

		last_block_reason <- empty(viable) ? "weather" : "fatigue";
		return nil;
	}

	// Prepara com antecedência a próxima ação: qual cena gravar ou por que não dá.
	action compute_next_choice {
		pending_choice <- nil;
		scene_block_reason <- "none";
		if (scheduling_strategy = "adaptive") {
			pending_choice <- adaptive_choose();
			if (pending_choice = nil) {
				scene_block_reason <- (last_block_reason = "none") ? "work_done" : last_block_reason;
			}
		} else {
			loop while: plan_index < length(todays_plan) {
				Scene candidate <- todays_plan[plan_index];
				if (not candidate.is_approved) { pending_choice <- candidate; break; }
				plan_index <- plan_index + 1;
			}
			if (pending_choice = nil) { scene_block_reason <- "work_done"; }
		}
	}

	// Coloca a equipe em pausa para descanso quando o elenco está cansado.
	action start_rest {
		rest_remaining <- rest_chunk;
		bb_current_scene <- nil;
		bb_phase <- "IDLE";
		if (not in_idle_streak) {
			write "AD: elenco cansado — pausando para recuperação.";
			ask first(Logger) {
				do log_event("ad_rest_called", "\"reason\":\"fatigue\"");
				total_rest_calls <- total_rest_calls + 1;
			}
			in_idle_streak <- true;
		}
	}

	// Coloca a equipe em espera quando nenhuma cena pode ser gravada por causa do clima ou da luz.
	action start_wait {
		rest_remaining <- wait_chunk;
		bb_current_scene <- nil;
		bb_phase <- "IDLE";
		if (not in_idle_streak) {
			write "AD: nenhuma cena viável (clima/luz) — aguardando o ambiente.";
			ask first(Logger) {
				do log_event("ad_waiting", "\"reason\":\"weather\"");
				total_wait_calls <- total_wait_calls + 1;
			}
			in_idle_streak <- true;
		}
	}

	// Ordena as cenas por locação: mantém a continuidade e agrupa por set, das mais curtas às mais longas.
	list<Scene> order_by_location(list<Scene> pool, FilmSet prev_set) {
		list<Scene> ordered <- [];
		list<FilmSet> locations <- remove_duplicates(pool collect each.target_set);
		locations <- reverse(locations sort_by (length(each.scenes)));

		if (prev_set != nil and locations contains prev_set) {
			remove prev_set from: locations;
			locations <- [prev_set] + locations;
		}

		loop loc over: locations {
			loop s over: ((pool where (each.target_set = loc)) sort_by each.duration) {
				add s to: ordered;
			}
		}
		return ordered;
	}

	// Nota da estratégia híbrida, combinando dificuldade, continuidade e duração (menor é preferido).
	float hybrid_score(Scene s, FilmSet prev_set) {
		float diff_norm <- (s.difficulty - 1) / 4.0;
		float cont_penalty <- (s.target_set = prev_set) ? 0.0 : 1.0;
		float dur_norm <- min(1.0, max(0.0, (s.duration - 60) / 120.0));
		return hybrid_w_difficulty * diff_norm
		     + hybrid_w_continuity * cont_penalty
		     + hybrid_w_duration   * dur_norm;
	}

	// Decide se o dia será de gravação diurna ou noturna, conforme as cenas que faltam.
	plan choose_day_type intention: day_type_needed {
		list<Scene> day_pending <- scenes where ((not each.is_approved) and scene_day_compatible(each));
		list<Scene> night_pending <- scenes where ((not each.is_approved) and scene_is_night(each));

		if (not empty(day_pending)) {
			bb_day_type <- "day";
		} else {
			bb_day_type <- "night";
		}
		type_decided_today <- true;

		write "AD: decidiu diária " + bb_day_type
			+ " (pendentes: " + length(day_pending) + " diurnas, " + length(night_pending) + " noturnas)";
		string dt <- bb_day_type;
		int dp <- length(day_pending); int np <- length(night_pending);
		ask first(Logger) {
			do log_event("day_type_decided", "\"type\":\"" + dt + "\",\"day_pending\":" + dp + ",\"night_pending\":" + np);
		}

		do remove_belief(day_type_needed);
		do remove_intention(day_type_needed, true);
	}

	// Decide se encerra o dia agora ou empurra um pouco para terminar o que falta.
	plan resolve_wrap intention: wrap_needed {
		bool do_it <- true;
		string decision <- wrap_reason;

		if (wrap_reason = "protect_crew") {
			int remaining <- length(todays_plan where (not each.is_approved));
			if (remaining <= 1) {
				do_it <- false;
				decision <- "push_overtime";
			}
		}

		write "AD: deliberação de wrap — motivo=" + wrap_reason + " → " + (do_it ? "ENCERRAR" : "empurrar");
		string dec <- decision;
		ask first(Logger) { do log_wrap_decision(dec); }

		do remove_belief(wrap_needed);
		do remove_intention(wrap_needed, true);
		wrap_reason <- "none";

		if (do_it) { do wrap_day; }
	}

	// Monta o plano do dia com as cenas que faltam e combinam com o tipo da diária, já ordenadas.
	plan build_day_plan intention: day_started {
		plan_index <- 0;

		list<Scene> pool <- scenes where
			((not each.is_approved) and (each.target_set != nil) and scene_fits_today(each));

		todays_plan <- order_pool_for_period(pool, nil);

		write "AD: Plano da diária " + bb_day_count + " (" + bb_day_type
			+ ") com " + length(todays_plan) + " cenas pendentes.";

		int planned_count <- length(todays_plan);
		int remaining_count <- length(scenes where (not each.is_approved));
		ask first(Logger) {
			do log_day_started(planned_count, remaining_count);
		}

		do remove_belief(day_started);
		do remove_intention(day_started, true);

		if (not empty(todays_plan)) {
			do add_belief(scene_needed);
		} else {
			wrap_reason <- "work_done";
			do add_belief(wrap_needed);
		}
	}

	// Cena escolhida: envia a equipe para o set e começa a transição.
	plan go_shoot intention: scene_needed priority: 4 when: pending_choice != nil {
		Scene chosen <- pending_choice;
		pending_choice <- nil;
		do remove_belief(scene_needed);
		do remove_intention(scene_needed, true);

		in_idle_streak <- false;
		item_wait_started <- -1;
		bb_current_scene <- chosen;
		bb_active_set <- chosen.target_set;
		bb_phase <- "TRAVELING";

		write "AD: Próxima cena " + chosen.id + " no set " + chosen.target_set.name;
		ask first(Logger) {
			do log_scene_transition(chosen.id, chosen.target_set.name,
				chosen.difficulty, chosen.environment);
		}

		do add_belief(new_predicate("scene_transition", ["scene"::chosen]));
	}

	// Elenco cansado em todas as cenas viáveis: manda descansar.
	plan go_rest intention: scene_needed priority: 3
			when: pending_choice = nil and scene_block_reason = "fatigue" {
		do remove_belief(scene_needed);
		do remove_intention(scene_needed, true);
		do start_rest;
	}

	// Nenhuma cena viável por clima ou luz: manda esperar.
	plan go_wait intention: scene_needed priority: 3
			when: pending_choice = nil and scene_block_reason = "weather" {
		do remove_belief(scene_needed);
		do remove_intention(scene_needed, true);
		do start_wait;
	}

	// Não há mais cenas para hoje: encaminha o encerramento do dia.
	plan finish_day intention: scene_needed priority: 2
			when: pending_choice = nil and scene_block_reason = "work_done" {
		write "AD: Sem cenas compatíveis restantes na diária " + bb_day_count + ".";
		wrap_reason <- "work_done";
		do remove_belief(scene_needed);
		do remove_intention(scene_needed, true);
		do add_belief(wrap_needed);
	}

	// Interrompe a cena atual: ou aceita o melhor resultado obtido, ou a deixa para depois.
	plan interrupt_current_scene intention: interrupt_scene {
		if (bb_current_scene != nil) {
			Scene s <- bb_current_scene;
			string motivo <- (not scene_viable_now(s)) ? "condicoes"
				: ((s.takes_since_improvement >= adaptive_K) ? "estagnacao" : "oportunidade");

			if (motivo = "estagnacao" and cast_can_deliver(s)) {
				bool within_margin <- s.best_quality >= (bb_quality_threshold - accept_margin);
				if (not within_margin) {
					s.giveups <- s.giveups + 1;
				}
				if ((within_margin or s.giveups >= adaptive_patience) and s.best_quality > 0.0) {
					s.quality <- int(s.best_quality * 100);
					s.is_approved <- true;
					int sid2 <- s.id;
					int tk2 <- s.takes_count;
					int bt2 <- s.best_take_number;
					float bq2 <- s.best_quality;
					int diff2 <- s.difficulty;
					string env2 <- s.environment;
					int gu2 <- s.giveups;
					string why2 <- within_margin ? "dentro da margem" : "paciência esgotada";
					write "AD: ACEITANDO cena " + sid2 + " (" + why2
						+ ", bestQ=" + (bq2 with_precision 3)
						+ ", régua=" + (bb_quality_threshold with_precision 2)
						+ ", desistências=" + gu2 + ").";
					ask first(Logger) {
						do log_ad_force_accept(sid2, tk2, bt2, bq2, diff2, env2, gu2);
					}
					bb_current_scene <- nil;
					bb_phase <- "IDLE";
					do remove_belief(interrupt_scene);
					do remove_intention(interrupt_scene, true);
					do add_belief(scene_needed);
					return;
				}
			}

			write "AD: INTERROMPENDO cena " + s.id + " (" + motivo
				+ ", takes=" + s.takes_count + ", bestQ=" + (s.best_quality with_precision 3) + ")";
			int sid <- s.id;
			int tk <- s.takes_count;
			float bq <- s.best_quality;
			ask first(Logger) {
				total_scene_interrupts <- total_scene_interrupts + 1;
				do log_event("scene_interrupted", "\"scene\":" + sid
					+ ",\"reason\":\"" + motivo + "\""
					+ ",\"takes\":" + tk
					+ ",\"best_q\":" + (bq with_precision 3));
			}
		}
		bb_current_scene <- nil;
		bb_phase <- "IDLE";
		do remove_belief(interrupt_scene);
		do remove_intention(interrupt_scene, true);
		do add_belief(scene_needed);
	}

	// Leva toda a equipe até o set da cena escolhida e prepara o setup.
	plan direct_crew intention: scene_transition {
		mental_state msb <- get_belief_with_name("scene_transition");
		Scene target_scene <- (msb != nil and msb.predicate != nil and msb.predicate.values != nil)
			? Scene(msb.predicate.values["scene"]) : nil;
		FilmSet dest <- (target_scene != nil) ? target_scene.target_set : bb_active_set;

		write "AD: [trace] direct_crew disparado (alvo=" + dest.name + ")";
		loop member over: crew_members {
			ask member {
				target_set <- dest;
			}
		}
		loop actor over: actors {
			ask actor {
				target_set <- dest;
			}
		}

		target_set <- dest;
		setup_remaining <- 0;
		bb_phase <- "SETUP";

		write "AD: Equipe direcionada ao set " + dest.name;

		do remove_belief(scene_transition);
		do remove_intention(scene_transition, true);
	}

	// Set pronto: inicia o setup do plano antes de começar a gravar.
	plan begin_shooting intention: set_ready {
		setup_remaining <- plan_setup_time(bb_current_scene);
		if (setup_remaining <= 0) {
			bb_phase <- "SHOOTING";
			write "AD: Set " + bb_active_set.name + " pronto. Filmagem iniciada!";
		} else {
			write "AD: Set " + bb_active_set.name + " pronto — setup do plano ("
				+ setup_remaining + "s) antes de gravar.";
		}
		do remove_belief(set_ready);
		do remove_intention(set_ready, true);
	}

	// Tempo de preparação do plano, maior para cenas mais difíceis.
	int plan_setup_time(Scene s) {
		int diff <- (s != nil) ? s.difficulty : 1;
		return int(plan_setup_base * (1.0 + plan_setup_diff_factor * (diff - 1)));
	}

	// Conta o tempo de setup e, ao terminar, começa a gravação.
	reflex tick_plan_setup when: bb_phase = "SETUP" and setup_remaining > 0 {
		setup_remaining <- setup_remaining - 1;
		if (setup_remaining <= 0) {
			bb_phase <- "SHOOTING";
			write "AD: Setup do plano concluído — filmagem iniciada!";
		}
	}

	// Desenho do AD no mapa.
	aspect base {
		draw square(4) color: rgb("pink") border: rgb("black");
		draw "AD" at: {location.x + 3, location.y + 3} color: rgb("black") size: 6;
	}
}
