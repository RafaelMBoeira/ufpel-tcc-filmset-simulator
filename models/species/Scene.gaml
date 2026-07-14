/**
* Name: Scene
* Author: rafae
* Description: Representa uma cena do roteiro a ser filmada, guardando seus
*              dados (dificuldade, duração, qualidade e histórico de takes),
*              o cenário e figurinos necessários, o elenco e as condições de
*              ambiente exigidas para a gravação.
*/


model Scene
import "FilmSet.gaml"
import "CostumeItem.gaml"
import "Actor.gaml"

species Scene {
	int id;
	int difficulty;
	int duration;
	int quality;
	float best_quality <- 0.0;
	int best_take_number <- 0;
	int takes_since_improvement <- 0;
	int giveups <- 0;
	int expected_shooting_time;
	int takes_count <- 0;

	FilmSet target_set <- nil;
	list<CostumeItem> costumes <- [];

	int time_period <- 0;
	string environment <- "INT";

	// Condições de ambiente exigidas para gravar
	string required_light <- "any";
	string required_weather <- "any";

	list<Actor> actors <- [];

	bool is_approved <- false;
}