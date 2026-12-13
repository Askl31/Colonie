class_name HudBars
extends RefCounted
## Barres colons/draft, colonne droite (ressources, alertes, leçon), alertes de colonie.
## Module du HUD : l'état partagé reste dans le HUD (référence `hud`), qui garde des
## méthodes de délégation pour l'API publique.
##  - barre des colons : mise à jour incrémentale (les boutons ne sont recréés qu'à
##    l'arrivée / au départ d'un colon : le survol et l'infobulle survivent)
##  - alertes : triées par gravité, colons nommés, clic = cycle entre les cibles
##  - ressources : résumé de colonie (colons, jours de vivres, richesse) + section repliable

var hud: HUD
# tendance des ressources : un échantillon toutes les ~30 min de jeu, fenêtre ~3 h
const MAX_ALERTS := 6
const RES_SAMPLE_TICKS := 1250
const RES_WINDOW_TICKS := 7500
const COL_WIDTH := int(HudStyle.RIGHT_COL_W)   # largeur de la colonne droite (constante partagée avec HudStyle)
const WEALTH_BUILDINGS_EVERY := 500   # ticks entre deux recomptes de la valeur des bâtiments

# couleurs locales (gravité des alertes)
const SEV_CRIT := 0
const SEV_WARN := 1
const SEV_INFO := 2
const SEV_BG := [Color(0.42, 0.08, 0.07, 0.96), Color(0.36, 0.22, 0.07, 0.95), Color(0.15, 0.22, 0.33, 0.95)]
const SEV_EDGE := [Color(0.93, 0.30, 0.24), Color(0.92, 0.58, 0.22), Color(0.50, 0.70, 0.96)]
const SEV_TEXT := [Color(1.0, 0.88, 0.84), Color(1.0, 0.92, 0.80), Color(0.86, 0.93, 1.0)]
const C_OK := Color(0.42, 0.84, 0.45)
const C_WARN := Color(0.92, 0.72, 0.28)
const C_BAD := Color(0.90, 0.34, 0.28)
const C_INFO := Color(0.55, 0.72, 0.98)

const FOOD_IDS := [Defs.RICE, Defs.POTATO, Defs.CORN, Defs.BERRIES, Defs.MEAT,
		Defs.MILK, Defs.EGG, Defs.MEAL, Defs.SURVIVAL, Defs.FINE_MEAL, Defs.LUXURY_MEAL]
const SECONDARY_RES := [Defs.CLOTH, Defs.LEATHER, Defs.WOOL, Defs.COMPONENT, Defs.AMMO,
		Defs.CHEMFUEL, Defs.GOLD, Defs.JADE, Defs.PLASTEEL, Defs.URANIUM]

var _res_history: Array = []
var _last_sample_tick := 0
var _res_trend_labels := {}
var _res_rows_box := {}
var _res_names := {}
var _sec_rows := {}              # ressources secondaires : id -> Label (valeur)
var _sec_box: VBoxContainer = null
var _sec_toggle: Button = null
var _sec_open := false
var _sum_colonists: Label = null
var _sum_food: Label = null
var _sum_wealth: Label = null
var _res_cursor := {}            # id -> index de la dernière pile visitée
var _wealth_bld := 0.0
var _wealth_bld_tick := -999999

# barre des colons incrémentale
var _cb := {}                    # instance_id du colon -> entrée {btn, name_l, mood, hp, status, status_name, sword, sig}
var _cb_ids: Array = []
var _draft_btn: Button = null

# alertes
var _alert_sig := ""
var _alert_targets := {}         # clé d'alerte -> Array de cibles (Pawn, Raider, Animal ou Vector2i)
var _alert_cursor := {}          # clé d'alerte -> index de la dernière cible visitée


func _init(h: HUD) -> void:
	hud = h


## Centre la caméra sur une position en tuiles (Vector2, fractionnaire) — API partagée
## avec le journal et les indicateurs hors écran.
func center_tiles(p: Vector2) -> void:
	if hud.view == null:
		return
	var cam := hud.view.get_viewport().get_camera_2d()
	if cam != null:
		cam.position = p * Defs.TILE


## Cible (Pawn / Raider / Animal / Vector2i / Vector2) : position en tuiles, ou (-1,-1) si périmée.
static func target_tiles(t) -> Vector2:
	if t is Vector2i:
		return Vector2(t) + Vector2(0.5, 0.5)
	if t is Vector2:
		return t
	if t is Object and is_instance_valid(t) and "pos" in t:
		return t.pos
	return Vector2(-1, -1)


## Centre la caméra sur une cible ; sélectionne le colon si c'en est un. Faux si périmée.
func focus_target(t) -> bool:
	var p := target_tiles(t)
	if p.x < 0.0:
		return false
	if t is Pawn:
		Game.select(t)
	center_tiles(p)
	return true


# ---------------------------------------------------------------- barre des colons

func _build_colonist_bar() -> void:
	hud.colonist_bar = HBoxContainer.new()
	hud.colonist_bar.add_theme_constant_override("separation", 6)
	hud._anchored(hud.colonist_bar, 0.0, 0.0, 0.7, 0.0, 10, 6, 0, 0)
	hud.ui_root.add_child(hud.colonist_bar)
	Game.selection_changed.connect(_refresh_colonist_bar)

func _build_draft_bar() -> void:
	## Conteneur du bouton « Libérer tous (R) » (sous la barre des colons) : visible
	## tant qu'au moins un colon est mobilisé (les portraits portent un badge épée).
	hud.draft_bar = HBoxContainer.new()
	hud.draft_bar.add_theme_constant_override("separation", 5)
	hud._anchored(hud.draft_bar, 0.0, 0.0, 0.0, 0.0, 10, 80, 186, 108)
	hud.draft_bar.visible = false
	_draft_btn = hud._button("Libérer tous (R)", func(): Game.draft_squad(false), HudStyle.FS_SMALL)
	_draft_btn.custom_minimum_size = Vector2(176, 28)
	_draft_btn.icon = TexGen.ui_icon("sword")
	_draft_btn.expand_icon = true
	_draft_btn.add_theme_constant_override("icon_max_width", 14)
	_draft_btn.add_theme_constant_override("h_separation", 5)
	hud.draft_bar.add_child(_draft_btn)
	hud.ui_root.add_child(hud.draft_bar)

func _refresh_draft_bar() -> void:
	if hud.draft_bar == null:
		return
	var drafted := Game.drafted_pawns()
	hud.draft_bar.visible = not drafted.is_empty()
	if _draft_btn != null:
		var names := []
		for p: Pawn in drafted:
			names.append(p.pname.split(" ")[0])
		_draft_btn.tooltip_text = "Démobiliser %d colon%s mobilisé%s : %s\nClic droit sur la carte : ordre de déplacement / attaque" % [
				drafted.size(), "s" if drafted.size() > 1 else "", "s" if drafted.size() > 1 else "",
				", ".join(names)]

func _refresh_colonist_bar() -> void:
	if hud.colonist_bar == null:
		return
	var ids := []
	for p in Game.pawns:
		ids.append(p.get_instance_id())
	if ids != _cb_ids or hud.colonist_bar.get_child_count() != ids.size():
		_rebuild_colonist_bar(ids)
	for p in Game.pawns:
		var e: Dictionary = _cb.get(p.get_instance_id(), {})
		if not e.is_empty():
			_update_colonist(p, e)
	_refresh_draft_bar()

func _rebuild_colonist_bar(ids: Array) -> void:
	for c in hud.colonist_bar.get_children():
		hud.colonist_bar.remove_child(c)
		c.queue_free()
	_cb.clear()
	_cb_ids = ids
	var compact: bool = Game.pawns.size() > 11
	var w := 66.0 if compact else 76.0
	for p in Game.pawns:
		var e := _make_colonist_button(p, w)
		_cb[p.get_instance_id()] = e
		hud.colonist_bar.add_child(e.btn)

func _make_colonist_button(p: Pawn, w: float) -> Dictionary:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(w, 68)
	btn.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_BORDER_HOVER, 4, 3))
	btn.add_theme_stylebox_override("pressed", HUD.style_button(HUD.C_CARD_ACT, HUD.C_GOLD, 4, 3))
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var pawn_ref: Pawn = p
	btn.pressed.connect(func():
		if not is_instance_valid(pawn_ref):
			return
		if Input.is_key_pressed(KEY_SHIFT):
			Game.select_add(pawn_ref)
		else:
			Game.select(pawn_ref)
		center_tiles(pawn_ref.pos))

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 4
	vbox.offset_right = -4
	vbox.offset_top = 3
	vbox.offset_bottom = -3

	# Portrait + badges (épée = mobilisé à gauche, état à droite)
	var port_box := Control.new()
	port_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	port_box.custom_minimum_size = Vector2(w - 8, 38)
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.texture = TexGen.pawn_portrait(p.shirt, p.skin, p.hair, p.visual_hair_style(), p.appearance())
	icon.set_anchors_preset(Control.PRESET_CENTER)
	icon.custom_minimum_size = Vector2(36, 36)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.offset_left = -18
	icon.offset_top = -18
	icon.offset_right = 18
	icon.offset_bottom = 18
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	port_box.add_child(icon)
	var sword := TextureRect.new()
	sword.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sword.texture = TexGen.ui_icon("sword")
	sword.modulate = Color(0.55, 0.78, 1.0)
	sword.custom_minimum_size = Vector2(15, 15)
	sword.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sword.size = Vector2(15, 15)
	sword.position = Vector2(0, 0)
	sword.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sword.visible = false
	port_box.add_child(sword)
	var st := TextureRect.new()
	st.mouse_filter = Control.MOUSE_FILTER_IGNORE
	st.custom_minimum_size = Vector2(14, 14)
	st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	st.size = Vector2(14, 14)
	st.position = Vector2(w - 8 - 14, 0)
	st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	st.visible = false
	port_box.add_child(st)
	vbox.add_child(port_box)

	var name_l := hud._label(p.pname.split(" ")[0], HudStyle.FS_SMALL, HUD.C_TEXT)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	vbox.add_child(name_l)

	var bw := w - 10.0
	var mood := _mini_bar(bw, 4, 1.0, C_OK)
	var hp := _mini_bar(bw, 4, 1.0, C_OK)
	vbox.add_child(mood)
	vbox.add_child(hp)
	btn.add_child(vbox)
	return {"btn": btn, "name_l": name_l, "mood": mood, "hp": hp, "status": st,
			"status_name": "", "sword": sword, "sig": "", "bw": bw}

func _update_colonist(p: Pawn, e: Dictionary) -> void:
	var btn: Button = e.btn
	var is_sel: bool = Game.is_selected(p) or Game.selected_pawns.has(p)
	var state := _pawn_state(p)   # [texte, couleur de bord] — ordre de gravité
	btn.tooltip_text = "%s%s\nSanté : %d%% · Humeur : %d%%\nClic : sélectionner et centrer · Maj+Clic : multi-sélection · Tab : colon suivant" % [
		p.pname, (" — " + state[0]) if not String(state[0]).is_empty() else "", roundi(p.hp), roundi(p.mood)]
	var low_mood: bool = p.mood < 30.0
	var edge: Color = HUD.C_GOLD if is_sel else (state[1] if state[1] != null else HUD.C_BORDER)
	var sig := "%s|%s|%s|%s" % [is_sel, low_mood, p.drafted, edge]
	if sig != e.sig:
		e.sig = sig
		var bg := Color(0.17, 0.19, 0.24, 0.96) if is_sel else (
				Color(0.22, 0.11, 0.11, 0.95) if low_mood else (
				Color(0.12, 0.16, 0.24, 0.95) if p.drafted else Color(0.115, 0.125, 0.145, 0.94)))
		btn.add_theme_stylebox_override("normal", HUD.style_button(bg, edge, 4, 3))
		(e.name_l as Label).add_theme_color_override("font_color", HUD.C_GOLD if is_sel else HUD.C_TEXT)
	(e.sword as Control).visible = p.drafted
	# icône d'état (combat / crise / blessé / sommeil)
	var status_ic := ""
	if p.job.get("kind", "") == "fight":
		status_ic = "sword"
	elif not p.break_id.is_empty():
		status_ic = "warning"
	elif not p.health.hediffs.is_empty():
		status_ic = "med"
	elif p.state == Pawn.ST_SLEEP:
		status_ic = "sleep"
	if status_ic != e.status_name:
		e.status_name = status_ic
		var st: TextureRect = e.status
		st.visible = not status_ic.is_empty()
		if not status_ic.is_empty():
			st.texture = TexGen.ui_icon(status_ic)
	_set_bar(e.mood, e.bw, p.mood / 100.0, C_OK if p.mood > 65 else (
			Color(0.90, 0.76, 0.30) if p.mood > 35 else Color(0.90, 0.32, 0.28)))
	_set_bar(e.hp, e.bw, p.hp / 100.0, Color(0.38, 0.80, 0.44) if p.hp > 50 else Color(0.92, 0.44, 0.24))

func _mini_bar(width: float, height: float, frac: float, col: Color) -> Panel:
	var bg := Panel.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.custom_minimum_size = Vector2(width, height)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.055, 0.065, 0.95)
	sb.border_color = Color(0.25, 0.24, 0.22, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	bg.add_theme_stylebox_override("panel", sb)
	var fg := Panel.new()
	fg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fg.anchor_left = 0.0
	fg.anchor_right = 0.0
	fg.anchor_top = 0.0
	fg.anchor_bottom = 1.0
	fg.offset_left = 1
	fg.offset_top = 1
	fg.offset_bottom = -1
	var fsb := StyleBoxFlat.new()
	fsb.set_corner_radius_all(1)
	fg.add_theme_stylebox_override("panel", fsb)
	bg.add_child(fg)
	bg.set_meta("width", width)
	_set_bar(bg, width, frac, col)
	return bg

## Met à jour une mini-barre existante (sans la recréer).
func _set_bar(bar: Panel, width: float, frac: float, col: Color) -> void:
	var fg: Panel = bar.get_child(0)
	fg.offset_right = 1 + maxf(0.0, (width - 2.0) * clampf(frac, 0.0, 1.0))
	(fg.get_theme_stylebox("panel") as StyleBoxFlat).bg_color = col

# ---------------------------------------------------------------- colonne droite : ressources + alertes

func _build_right_column() -> void:
	hud.right_column = VBoxContainer.new()
	hud.right_column.add_theme_constant_override("separation", 4)
	hud._anchored(hud.right_column, 1.0, 0.0, 1.0, 0.0, -(COL_WIDTH + HudStyle.RIGHT_COL_MARGIN), 6, -HudStyle.RIGHT_COL_MARGIN, 0)
	hud.ui_root.add_child(hud.right_column)

	hud.resource_panel = PanelContainer.new()
	hud.resource_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 5, 5))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)

	# Résumé de colonie : colons · jours de vivres · richesse
	var sum := HBoxContainer.new()
	sum.add_theme_constant_override("separation", 6)
	_sum_colonists = hud._label("Colons : 0", HudStyle.FS_SMALL, HUD.C_TEXT)
	_sum_colonists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sum_colonists.mouse_filter = Control.MOUSE_FILTER_PASS
	_sum_colonists.tooltip_text = "Colons vivants de la colonie"
	sum.add_child(_sum_colonists)
	_sum_food = hud._label("Vivres : — j", HudStyle.FS_SMALL, HUD.C_TEXT)
	_sum_food.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sum_food.mouse_filter = Control.MOUSE_FILTER_PASS
	_sum_food.tooltip_text = "Jours de nourriture restants"
	sum.add_child(_sum_food)
	rows.add_child(sum)
	_sum_wealth = hud._label("Richesse : 0", HudStyle.FS_SMALL, HUD.C_MUTED)
	_sum_wealth.mouse_filter = Control.MOUSE_FILTER_PASS
	_sum_wealth.tooltip_text = "Richesse de la colonie"
	rows.add_child(_sum_wealth)
	var sep := ColorRect.new()
	sep.color = Color(HUD.C_BORDER.r, HUD.C_BORDER.g, HUD.C_BORDER.b, 0.6)
	sep.custom_minimum_size = Vector2(0, 1)
	var sep_m := MarginContainer.new()
	sep_m.add_theme_constant_override("margin_top", 3)
	sep_m.add_theme_constant_override("margin_bottom", 3)
	sep_m.add_child(sep)
	rows.add_child(sep_m)

	for res in [["food", "Nourriture"], [Defs.WOOD, "Bois"], [Defs.STONE, "Pierre"],
			[Defs.STEEL, "Acier"], [Defs.MED, "Médecine"], [Defs.SILVER, "Argent"]]:
		rows.add_child(_make_res_row(res[0], res[1], true))

	_sec_toggle = Button.new()
	_sec_toggle.flat = true
	_sec_toggle.focus_mode = Control.FOCUS_NONE
	_sec_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_sec_toggle.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	_sec_toggle.add_theme_color_override("font_color", HUD.C_MUTED)
	_sec_toggle.add_theme_color_override("font_hover_color", HUD.C_GOLD)
	_sec_toggle.tooltip_text = "Afficher / masquer les ressources secondaires (tissu, composants, munitions…)"
	_sec_toggle.pressed.connect(func():
		_sec_open = not _sec_open
		_update_sec_toggle())
	rows.add_child(_sec_toggle)
	_sec_box = VBoxContainer.new()
	_sec_box.add_theme_constant_override("separation", 0)
	for id in SECONDARY_RES:
		_sec_box.add_child(_make_res_row(id, String(Defs.ITEMS[id].name), false))
	rows.add_child(_sec_box)
	_update_sec_toggle()

	hud.resource_panel.add_child(rows)
	hud.right_column.add_child(hud.resource_panel)

	# Alerte raid : fusionnée dans le bloc d'alertes (première ligne). `alert_panel` reste une
	# variable valide mais cachée en permanence (compatibilité tests / tutoriel).
	hud.alert_panel = Button.new()
	hud.alert_panel.focus_mode = Control.FOCUS_NONE
	hud.alert_panel.visible = false
	hud.alert_label = hud._label("", HudStyle.FS_SMALL, Color(1.0, 0.85, 0.80))
	hud.alert_panel.add_child(hud.alert_label)
	hud.right_column.add_child(hud.alert_panel)

	hud.colony_alerts_box = VBoxContainer.new()
	hud.colony_alerts_box.add_theme_constant_override("separation", 4)
	hud.right_column.add_child(hud.colony_alerts_box)

	# vague 14 : learning helper — leçon contextuelle en haut-droite
	hud.lesson_panel = PanelContainer.new()
	hud.lesson_panel.add_theme_stylebox_override("panel", HUD.style_panel(
			Color(0.14, 0.13, 0.10, 0.96), HUD.C_GOLD, 6, 6))
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 3)
	var lh := HBoxContainer.new()
	lh.add_theme_constant_override("separation", 5)
	var lic := TextureRect.new()
	lic.texture = TexGen.ui_icon("help")
	lic.custom_minimum_size = Vector2(16, 16)
	lic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lh.add_child(lic)
	hud.lesson_title = hud._label("", HudStyle.FS_SMALL, HUD.C_GOLD)
	hud.lesson_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud.lesson_title.clip_text = true
	lh.add_child(hud.lesson_title)
	var lb_close := Button.new()
	lb_close.focus_mode = Control.FOCUS_NONE
	lb_close.text = "✓"
	lb_close.tooltip_text = "Compris — masquer la leçon"
	lb_close.custom_minimum_size = Vector2(22, 20)
	lb_close.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	lb_close.add_theme_stylebox_override("normal", HUD.style_button(HUD.C_CARD, HUD.C_BORDER, 4, 1))
	lb_close.add_theme_stylebox_override("hover", HUD.style_button(HUD.C_CARD_HOVER, HUD.C_GOLD, 4, 1))
	lb_close.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	lb_close.pressed.connect(func():
		Game.dismiss_lesson()
		_refresh_lesson())
	lh.add_child(lb_close)
	lv.add_child(lh)
	hud.lesson_body = hud._label("", HudStyle.FS_SMALL, HUD.C_TEXT)
	hud.lesson_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.lesson_body.custom_minimum_size = Vector2(COL_WIDTH - 20, 0)
	lv.add_child(hud.lesson_body)
	hud.lesson_panel.add_child(lv)
	hud.lesson_panel.visible = false
	hud.right_column.add_child(hud.lesson_panel)
	_refresh_lesson()

func _refresh_lesson() -> void:
	if hud.lesson_panel == null:
		return
	# vague 16 : le learning helper s'efface pendant le tutoriel guidé
	if Game.tutorial != null and Game.tutorial.is_active():
		hud.lesson_panel.visible = false
		return
	var l: Dictionary = Game.current_lesson()
	hud.lesson_panel.visible = not l.is_empty()
	if l.is_empty():
		return
	hud.lesson_title.text = l.get("title", "Leçon")
	hud.lesson_body.text = l.get("text", "")

## vague 16 : le panneau du tutoriel suit l'étape courante (cible UI encadrée).
func _on_tutorial_step(_step: Dictionary) -> void:
	if hud.tutorial_panel == null or Game.tutorial == null:
		return
	var tname: String = String(Game.tutorial.current_step().get("target_ui", ""))
	hud.tutorial_panel.refresh(Game.tutorial.step_index, tutorial_target(tname))
	_refresh_lesson()

## Résout une cible UI d'étape de tutoriel ("tab:zones", "architect_button"…).
func tutorial_target(tname: String) -> Control:
	if tname.is_empty():
		return null
	if tname.begins_with("tab:"):
		var key := tname.substr(4)
		if hud.menu_buttons.has(key):
			return hud.menu_buttons[key] as Control
		return null
	match tname:
		"colonist_bar":
			return hud.colonist_bar
		"draft_bar":
			return hud.draft_bar
		"resource_panel":
			return hud.resource_panel
		"time_panel":
			return hud.time_panel
		"architect_button":
			return hud.architect_button
		"tab_dock":
			return hud.tab_dock
	return null


# ---------------------------------------------------------------- alertes de colonie

func _first_name(p) -> String:
	return String(p.pname).split(" ")[0]

## « Lucie, Basile +2 » (au plus `max_names` prénoms).
func _name_list(pawns: Array, max_names := 2) -> String:
	var names := []
	for i in mini(pawns.size(), max_names):
		names.append(_first_name(pawns[i]))
	var s := ", ".join(names)
	if pawns.size() > max_names:
		s += " +%d" % (pawns.size() - max_names)
	return s

func _all_names(pawns: Array) -> String:
	var names := []
	for p in pawns:
		names.append(String(p.pname))
	return ", ".join(names)

## Ruches actives (tuiles).
func hive_tiles() -> Array:
	var out := []
	if Game.world == null:
		return out
	for idx in Game.world.bcat("hive"):   # index des ruches (entrées périmées possibles)
		var b: Building = Game.world.buildings.get(idx)
		if b != null and not b.blueprint and b.def().get("hive", false):
			out.append(Game.world.xy(idx))
	return out

## Liste triée par gravité des alertes courantes. Chaque alerte :
## {key, sev, icon, text, tip, targets}.
func compute_alerts() -> Array:
	var alerts := []
	if Game.world == null:
		return alerts
	# 1. Raid
	var raiders := []
	for r: Raider in Game.raiders:
		if is_instance_valid(r) and not r.dead and not r.friendly:
			raiders.append(r)
	if not raiders.is_empty():
		alerts.append({"key": "raid", "sev": SEV_CRIT, "icon": "warning",
				"text": "RAID : %d pillard%s" % [raiders.size(), "s" if raiders.size() > 1 else ""],
				"tip": "Des pillards attaquent la colonie !", "targets": raiders})
	# 2. Incendie
	if not Game.world.fires.is_empty():
		var tiles := []
		for idx in Game.world.fires:
			tiles.append(Game.world.xy(idx))
			if tiles.size() >= 12:
				break
		alerts.append({"key": "fire", "sev": SEV_CRIT, "icon": "fire",
				"text": "Incendie : %d foyer%s" % [Game.world.fires.size(), "s" if Game.world.fires.size() > 1 else ""],
				"tip": "Un incendie ravage la colonie : envoyez des colons l'éteindre.", "targets": tiles})
	# 3. Infestation
	var hives := hive_tiles()
	if not hives.is_empty():
		alerts.append({"key": "hive", "sev": SEV_CRIT, "icon": "warning",
				"text": "Infestation : %d ruche%s" % [hives.size(), "s" if hives.size() > 1 else ""],
				"tip": "Des ruches d'insectes ont percé le sol : détruisez-les.", "targets": hives})
	# 4. Bête enragée
	var mad := []
	for a: Animal in Game.animals:
		if is_instance_valid(a) and not a.dead and a.manhunter:
			mad.append(a)
	if not mad.is_empty():
		alerts.append({"key": "manhunter", "sev": SEV_CRIT, "icon": "warning",
				"text": "Bête enragée : %d" % mad.size(),
				"tip": "Des animaux enragés attaquent : protégez colons et bétail.", "targets": mad})
	# 5. Panne de courant
	if Game.power != null and Game.power.blackout_tile != Vector2i(-1, -1):
		alerts.append({"key": "power", "sev": SEV_WARN, "icon": "power", "text": "Panne de courant",
				"tip": "Le réseau électrique est en panne.", "targets": [Game.power.blackout_tile]})
	# 6-8. Famine, blessés, humeur
	var hungry := []
	var wounded := []
	var stressed := []
	for p: Pawn in Game.pawns:
		if p.dead:
			continue
		if p.needs.food < 15.0:
			hungry.append(p)
		if not p.health.hediffs.is_empty():
			wounded.append(p)
		if p.mood < 30.0:
			stressed.append(p)
	if not hungry.is_empty():
		alerts.append({"key": "hunger", "sev": SEV_WARN, "icon": "warning",
				"text": "Famine : %s" % _name_list(hungry),
				"tip": "Colons affamés : %s" % _all_names(hungry), "targets": hungry})
	elif Game.resource_counts().get("food", 0) == 0 and Game.tick > 12000:
		alerts.append({"key": "nofood", "sev": SEV_WARN, "icon": "warning", "text": "Plus de nourriture",
				"tip": "Plus aucune nourriture en stock !", "targets": []})
	if not wounded.is_empty():
		alerts.append({"key": "wounded", "sev": SEV_WARN, "icon": "med",
				"text": ("Blessé : %s" % _name_list(wounded)) if wounded.size() == 1
						else "%d blessés : %s" % [wounded.size(), _name_list(wounded)],
				"tip": "Colons blessés ou malades : %s" % _all_names(wounded), "targets": wounded})
	if not stressed.is_empty():
		alerts.append({"key": "mood", "sev": SEV_INFO, "icon": "warning",
				"text": "Humeur : %s" % _name_list(stressed),
				"tip": "Colons au bord de la crise : %s" % _all_names(stressed), "targets": stressed})
	return alerts

func _refresh_colony_alerts() -> void:
	if hud.colony_alerts_box == null or Game.world == null:
		return
	var alerts := compute_alerts()
	_alert_targets.clear()
	var sig := ""
	for a: Dictionary in alerts:
		_alert_targets[a.key] = a.targets
		sig += "%s|%s|%d|%s|%s;" % [a.key, a.text, a.sev, a.icon, a.tip]
	if sig == _alert_sig and (hud.colony_alerts_box.get_child_count() > 0) == (not alerts.is_empty()):
		return      # rien n'a changé : on garde les boutons (survol / infobulle conservés)
	_alert_sig = sig
	for c in hud.colony_alerts_box.get_children():
		hud.colony_alerts_box.remove_child(c)
		c.queue_free()
	for i in mini(alerts.size(), MAX_ALERTS):
		hud.colony_alerts_box.add_child(_make_alert_button(alerts[i]))
	if alerts.size() > MAX_ALERTS:
		var rest := alerts.slice(MAX_ALERTS)
		var n := rest.size()
		var more := hud._label("+ %d autre%s alerte%s" % [n, "s" if n > 1 else "", "s" if n > 1 else ""],
				HudStyle.FS_SMALL, HUD.C_MUTED)
		more.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		more.mouse_filter = Control.MOUSE_FILTER_STOP
		var lines := []
		for a: Dictionary in rest:
			lines.append("• " + String(a.text))
		more.tooltip_text = "Autres alertes :\n" + "\n".join(lines)
		hud.colony_alerts_box.add_child(more)

func _make_alert_button(a: Dictionary) -> Button:
	var sev: int = a.sev
	var multi: bool = (a.targets as Array).size() > 1
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(COL_WIDTH, 30)
	var clickable: bool = not (a.targets as Array).is_empty()
	b.tooltip_text = "%s\n%s" % [a.tip, "Clic : centrer sur la cible suivante (cycle)" if multi
			else ("Clic : centrer la caméra" if clickable else "")]
	var bg: Color = SEV_BG[sev]
	b.add_theme_stylebox_override("normal", HUD.style_button(bg, SEV_EDGE[sev], 6, 3))
	b.add_theme_stylebox_override("hover", HUD.style_button(bg.lightened(0.12), HUD.C_GOLD, 6, 3))
	b.add_theme_stylebox_override("pressed", HUD.style_button(bg, HUD.C_GOLD, 6, 3))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var key: String = a.key
	b.pressed.connect(func(): _on_alert_pressed(key))
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 5)
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 7
	hb.offset_right = -5
	var ic := TextureRect.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.texture = TexGen.ui_icon(a.icon)
	ic.custom_minimum_size = Vector2(14, 14)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(ic)
	var l := hud._label(a.text, HudStyle.FS_SMALL, SEV_TEXT[sev])
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	hb.add_child(l)
	if multi:
		var cyc := hud._label("(%d)" % (a.targets as Array).size(), HudStyle.FS_SMALL, SEV_EDGE[sev])
		cyc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(cyc)
	b.add_child(hb)
	return b

## Clic sur une alerte : cible suivante (cycle) ; les cibles périmées sont sautées.
func _on_alert_pressed(key: String) -> void:
	var arr: Array = _alert_targets.get(key, [])
	if arr.is_empty():
		return
	var cur: int = int(_alert_cursor.get(key, -1))
	for _i in arr.size():
		cur = (cur + 1) % arr.size()
		if focus_target(arr[cur]):
			break
	_alert_cursor[key] = cur

# ---------------------------------------------------------------- ressources

func _make_res_row(id: String, label: String, primary: bool) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.custom_minimum_size = Vector2(0, 20)
	hb.add_theme_constant_override("separation", 5)
	hb.tooltip_text = label
	var icon := TextureRect.new()
	icon.texture = TexGen.item(id)
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(icon)
	var name_l := hud._label(label, HudStyle.FS_BODY, HUD.C_MUTED)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	hb.add_child(name_l)
	var trend_l := hud._label("", HudStyle.FS_SMALL, HUD.C_MUTED)
	trend_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	trend_l.custom_minimum_size = Vector2(16, 0)
	hb.add_child(trend_l)
	var val_l := hud._label("0", HudStyle.FS_BODY, HUD.C_TEXT)
	val_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_l.custom_minimum_size = Vector2(46, 0)
	hb.add_child(val_l)
	if primary:
		hud.resource_rows[id] = val_l
	else:
		_sec_rows[id] = val_l
		hb.visible = false
	_res_trend_labels[id] = trend_l
	_res_rows_box[id] = hb
	_res_names[id] = label
	hb.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_focus_resource(id))
	return hb

func _update_sec_toggle() -> void:
	if _sec_toggle == null:
		return
	var n := 0
	for id in _sec_rows:
		if int((_sec_rows[id] as Label).text.to_int()) > 0:
			n += 1
	_sec_toggle.text = "%s Autres ressources (%d)" % ["[-]" if _sec_open else "[+]", n]
	_sec_toggle.visible = n > 0 or _sec_open
	_sec_box.visible = _sec_open and n > 0

## Tuiles contenant la ressource (« food » = toute la nourriture).
func _resource_tiles(id: String) -> Array:
	var tiles := []
	if Game.world == null:
		return tiles
	var ids: Array = FOOD_IDS if id == "food" else [id]
	for tile_idx in Game.world.items:
		for s in Game.world.items[tile_idx]:
			if ids.has(s.id):
				tiles.append(Game.world.xy(tile_idx))
				break
	return tiles

## Clic sur une ressource : centre sur une pile (les clics suivants parcourent les piles,
## de la plus proche à la plus lointaine de la caméra).
func _focus_resource(id: String) -> void:
	var tiles := _resource_tiles(id)
	if tiles.is_empty():
		return
	var origin := Vector2.ZERO
	if hud.view != null and hud.view.get_viewport().get_camera_2d() != null:
		origin = hud.view.get_viewport().get_camera_2d().position / float(Defs.TILE)
	tiles.sort_custom(func(a, b): return Vector2(a).distance_squared_to(origin) < Vector2(b).distance_squared_to(origin))
	var cur: int = (int(_res_cursor.get(id, -1)) + 1) % tiles.size()
	_res_cursor[id] = cur
	center_tiles(Vector2(tiles[cur]) + Vector2(0.5, 0.5))

func _refresh_resources() -> void:
	var counts := {"food": 0, Defs.WOOD: 0, Defs.STONE: 0, Defs.STEEL: 0, Defs.MED: 0, Defs.SILVER: 0}
	var sec := {}
	var nut_total := 0.0
	var wealth := 0.0
	if Game.world != null:
		for tile_idx in Game.world.items:
			for s in Game.world.items[tile_idx]:
				var idef: Dictionary = Defs.ITEMS.get(s.id, {})
				wealth += float(s.n) * float(idef.get("value", 1.0))
				if FOOD_IDS.has(s.id):
					counts["food"] += s.n
					nut_total += float(s.n) * float(idef.get("nut", 0.0))
				elif counts.has(s.id):
					counts[s.id] += s.n
				elif SECONDARY_RES.has(s.id):
					sec[s.id] = int(sec.get(s.id, 0)) + s.n
		if Game.tick - _wealth_bld_tick >= WEALTH_BUILDINGS_EVERY or Game.tick < _wealth_bld_tick:
			_wealth_bld_tick = Game.tick
			_wealth_bld = 0.0
			for b: Building in Game.world.buildings.values():
				if b == null or b.blueprint:
					continue
				var cost: Dictionary = b.def().get("cost", {})
				for item_id in cost:
					_wealth_bld += float(cost[item_id]) * float(Defs.ITEMS.get(item_id, {}).get("value", 1.0))
		wealth += _wealth_bld
	# tendance : on compare au plus ancien échantillon des ~3 h de jeu écoulées
	if Game.tick < _last_sample_tick:
		_res_history.clear()    # nouvelle partie / chargement : l'historique ne vaut plus
	if _res_history.is_empty() or Game.tick - _last_sample_tick >= RES_SAMPLE_TICKS:
		_res_history.append({"tick": Game.tick, "counts": counts.duplicate()})
		_last_sample_tick = Game.tick
		while _res_history.size() > 2 and Game.tick - int(_res_history[1].tick) > RES_WINDOW_TICKS:
			_res_history.pop_front()
	var base: Dictionary = _res_history[0].counts if not _res_history.is_empty() else counts
	var span: int = Game.tick - int(_res_history[0].tick) if not _res_history.is_empty() else 0
	var alive := 0
	for p: Pawn in Game.pawns:
		if not p.dead:
			alive += 1
	for id in hud.resource_rows:
		var n: int = counts.get(id, 0)
		var l: Label = hud.resource_rows[id]
		l.text = str(n)
		# couleur d'alerte : stock nul (nourriture/médecine) ou nourriture < ~1 repas par colon
		var low: bool = (n == 0 and (id == "food" or id == Defs.MED)) \
				or (id == "food" and n > 0 and n < alive * 2)
		l.add_theme_color_override("font_color", C_BAD if n == 0 and low
				else (C_WARN if low else HUD.C_TEXT))
		var delta: int = n - int(base.get(id, n)) if span >= RES_SAMPLE_TICKS else 0
		var tl: Label = _res_trend_labels[id]
		tl.text = "▲" if delta > 0 else ("▼" if delta < 0 else "")
		tl.add_theme_color_override("font_color", C_OK if delta > 0 else C_BAD)
		var tip := "%s : %d" % [_res_names[id], n]
		if span >= RES_SAMPLE_TICKS:
			tip += "\nTendance : %s%d sur %s" % ["+" if delta > 0 else "", delta, _span_text(span)]
		if low:
			tip += "\nStock bas !"
		tip += "\nClic : centrer sur une pile"
		(_res_rows_box[id] as Control).tooltip_text = tip
	for id in _sec_rows:
		var n2: int = int(sec.get(id, 0))
		(_sec_rows[id] as Label).text = str(n2)
		var row: Control = _res_rows_box[id]
		row.visible = n2 > 0
		row.tooltip_text = "%s : %d\nClic : centrer sur une pile" % [_res_names[id], n2]
	_update_sec_toggle()
	# résumé de colonie
	if _sum_colonists != null:
		_sum_colonists.text = "Colons : %d" % alive
		var days := -1.0
		if alive > 0:
			days = nut_total * 2.0 / float(alive)     # 1 colon = 0,5 de nutrition / jour (faim 100 en 2 j)
		_sum_food.text = "Vivres : —" if days < 0.0 else ("Vivres : %s j" % (
				">99" if days > 99.0 else str(snappedf(days, 0.1)).replace(".", ",")))
		_sum_food.add_theme_color_override("font_color", HUD.C_TEXT if days < 0.0 else (
				C_BAD if days < 2.0 else (C_WARN if days < 5.0 else C_OK)))
		_sum_food.tooltip_text = "Environ %s jour(s) de nourriture pour %d colon(s)\n(estimation : stock de vivres / consommation moyenne ; hors bétail)" % [
				("%.1f" % maxf(days, 0.0)).replace(".", ","), alive]
		_sum_wealth.text = "Richesse : %s" % _thousands(roundi(wealth))
		_sum_wealth.tooltip_text = "Valeur marchande des objets et bâtiments de la colonie : %s" % _thousands(roundi(wealth))

static func _thousands(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += " "
		out += s[i]
	return ("-" if n < 0 else "") + out

func _span_text(ticks: int) -> String:
	var h := float(ticks) / Defs.TICKS_PER_HOUR
	return "%.0f h de jeu" % h if h >= 1.0 else "moins d'1 h de jeu"

# ---------------------------------------------------------------- état des colons

## État dominant d'un colon : [libellé, couleur de bord ou null si rien à signaler].
func _pawn_state(p: Pawn) -> Array:
	if not p.break_id.is_empty():
		return ["crise mentale", C_BAD]
	if p.job.get("kind", "") == "fight":
		return ["au combat", C_BAD]
	if p.drafted:
		return ["mobilisé", C_INFO]
	if p.hp < 40.0:
		return ["gravement blessé", C_BAD]
	if not p.health.hediffs.is_empty():
		return ["blessé / malade", C_WARN]
	if p.mood < 30.0:
		return ["humeur critique", C_WARN]
	if p.state == Pawn.ST_SLEEP:
		return ["dort", null]
	return ["", null]
