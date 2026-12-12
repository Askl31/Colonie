class_name TutorialSystem
extends Node
## Tutoriel guidé (vague 16) : 14 étapes bloquantes pour apprendre les bases.
## Le jeu est mis en pause (speed 0) pendant tout le tutoriel ; `main.gd`
## verrouille les entrées monde selon `input_locked()` / `allowed_keys()` et
## `camera_rig.gd` bloque le pan/zoom hors des étapes qui l'autorisent.
## Les étapes `info` se valident par « Suivant » ; les étapes `do` attendent
## une action du joueur (détection par signaux `action_seen`, par poll des
## conditions du monde — zones, désignations, plans — ou par signaux `Game`).

signal started
signal step_changed(step: Dictionary)
signal finished(skipped: bool)

enum State { IDLE, RUNNING, DONE }

const POLL_INTERVAL := 0.25   # vérification des conditions « do » (s)
const CHOP_MIN := 3           # arbres à désigner pour l'étape « Ordres »

var state: int = State.IDLE
var step_index := -1
var saved_speed := 1          # vitesse restaurée à la fin du tutoriel
var _seen: Dictionary = {}    # actions ponctuelles vues pendant l'étape
var _poll_acc := 0.0

# ---------------------------------------------------------------- cycle

func start() -> void:
	## Démarre le tutoriel au début (nouvelle partie « Tutoriel guidé » ou
	## « Rejouer le tutoriel » depuis le menu d'aide).
	if Game.world == null:
		return
	reset()
	state = State.RUNNING
	# En début de nouvelle partie, Cuisine repart à 3 pour que l'étape « Qui fait quoi ? » reste interactive.
	if Game.tick == 0:
		for p in Game.pawns:
			if not p.dead:
				p.priorities[Defs.WORK_COOK] = 3
	saved_speed = maxi(1, Game.speed)
	Game.set_speed(0)
	step_index = 0
	_seen.clear()
	_poll_acc = POLL_INTERVAL   # premier poll immédiat (déjà validée ?)
	started.emit()
	step_changed.emit(current_step())

func reset() -> void:
	## Remet le tutoriel à zéro (nouvelle partie) sans toucher à la vitesse.
	state = State.IDLE
	step_index = -1
	_seen.clear()
	step_changed.emit({})

func stop(skipped := false) -> void:
	## Termine le tutoriel : restaure la vitesse d'avant et le note dans les
	## options globales (l'écran de démarrage peut cocher « terminé »).
	if state != State.RUNNING:
		return
	state = State.DONE
	step_index = -1
	_seen.clear()
	if Game.speed == 0:
		Game.set_speed(clampi(saved_speed, 1, 3))
	step_changed.emit({})
	finished.emit(skipped)
	GameOptions.set_value("tutorial_done", true)

func next() -> void:
	## Étape validée (action réussie ou « Suivant ») : passe à la suivante.
	if state != State.RUNNING:
		return
	if step_index >= Defs.TUTORIAL_STEPS.size() - 1:
		stop(false)
		return
	step_index += 1
	_seen.clear()
	_poll_acc = POLL_INTERVAL
	_apply_step()
	step_changed.emit(current_step())

func prev() -> void:
	## Retour à l'étape précédente (consultation, reste en pause).
	if state != State.RUNNING or step_index <= 0:
		return
	step_index -= 1
	_seen.clear()
	_apply_step()
	step_changed.emit(current_step())

func skip_step() -> void:
	## « Passer l'étape » : avance sans exiger l'action.
	next()

# ---------------------------------------------------------------- requêtes

func current_step() -> Dictionary:
	if state != State.RUNNING or step_index < 0 \
			or step_index >= Defs.TUTORIAL_STEPS.size():
		return {}
	return Defs.TUTORIAL_STEPS[step_index]

func is_active() -> bool:
	return state == State.RUNNING

## Vrai quand main.gd doit avaler les entrées monde (étape bloquante).
func input_locked() -> bool:
	return is_active() and current_step().get("block", true)

## Touches autorisées pendant l'étape courante (noms simples : "R", "F5"…).
func allowed_keys() -> Array:
	return current_step().get("allow_keys", [])

## La caméra peut-elle bouger pendant l'étape courante ?
func camera_allowed() -> bool:
	var s := current_step()
	return is_active() and s.get("allow_camera", s.get("kind", "info") == "do")

# ---------------------------------------------------------------- détection

## Signale une action ponctuelle (caméra déplacée, sauvegarde F5, clic…).
## Appelé par main.gd / hud.gd ; les conditions d'état (zones, plans…) sont
## détectées par le poll.
func action_seen(action_name: String) -> void:
	if not is_active():
		return
	_seen[action_name] = true
	_check_step()

func _process(delta: float) -> void:
	if not is_active():
		return
	_poll_acc += delta
	if _poll_acc < POLL_INTERVAL:
		return
	_poll_acc = 0.0
	_check_step()

func _check_step() -> void:
	var s := current_step()
	if s.get("kind", "info") != "do":
		return
	if _action_done(String(s.get("action", ""))):
		next()

func _action_done(action: String) -> bool:
	var w := Game.world
	match action:
		"camera":
			return _seen.has("camera")
		"select_pawn":
			return Game.selected is Pawn
		"speed_key":
			return Game.speed > 0
		"stock_zone":
			return w != null and not w.stock_zones.is_empty()
		"grow_zone":
			return w != null and not w.grow_zones.is_empty()
		"designate_chop":
			return w != null and w.designation_count("chop") >= CHOP_MIN
		"blueprint:bed":
			return _has_blueprint(Defs.B_BED)
		"blueprint:campfire":
			return _has_blueprint(Defs.B_FIRE)
		"work_priority":
			return _cook_priority_set()
		"draft":
			return not Game.drafted_pawns().is_empty() or _seen.has("save")
	return false

func _has_blueprint(def_id: String) -> bool:
	## Un plan de ce bâtiment est posé (pas encore construit, peu importe).
	var w := Game.world
	if w == null:
		return false
	for idx in w.blueprint_tiles():
		var b: Building = w.buildings.get(idx)
		if b != null and b.blueprint and b.def_id == def_id:
			return true
	return false

func _cook_priority_set() -> bool:
	## Au moins un colon a Cuisine en priorité 1-2 (défaut : 3).
	for p in Game.pawns:
		if not p.dead and p.priorities.get(Defs.WORK_COOK, 4) <= 2:
			return true
	return false

func _apply_step() -> void:
	## Toute étape du tutoriel se lit jeu en pause.
	if Game.speed > 0:
		Game.set_speed(0)

# ---------------------------------------------------------------- sérialisation

func serialize() -> Dictionary:
	return {"state": state, "step_index": step_index}

func restore(d: Dictionary) -> void:
	## Reprise après chargement : un tutoriel en cours repart à son étape,
	## en pause ; une partie sans tutoriel reste silencieuse.
	if not d.has("state"):
		reset()
		return
	state = int(d.get("state", State.IDLE))
	step_index = int(d.get("step_index", -1))
	_seen.clear()
	if state == State.RUNNING and step_index >= 0 \
			and step_index < Defs.TUTORIAL_STEPS.size():
		saved_speed = maxi(1, Game.speed)
		Game.set_speed(0)
		step_changed.emit(current_step())
	else:
		if state == State.RUNNING:
			state = State.IDLE
			step_index = -1
		step_changed.emit({})
