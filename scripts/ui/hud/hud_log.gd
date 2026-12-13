class_name HudLog
extends Control
## Journal d'événements en direct (bas-droite, au-dessus du panneau temps) : les dernières
## entrées s'estompent après ~20 s ; le survol du journal les réaffiche toutes ; un clic sur
## une entrée centre la caméra si l'événement a une position. Alimenté par
## Game.history_logged (source de référence) et Game.toast_requested.
## Dédoublonnage déterministe : le jeu émet toujours le toast AVANT (ou juste après) l'entrée
## d'historique correspondante, dans la même image. Un toast est donc mis en attente jusqu'à la
## fin de l'image : si une entrée d'historique est arrivée dans la même image, le toast est
## écarté (l'historique prime) ; sinon (toast pur : sauvegarde, météo, quêtes…) il est ajouté.
## Le fondu suit une horloge propre qui s'arrête en pause. Quand un panneau central s'étend
## sous le journal, celui-ci passe en colonne étroite (zone réservée à droite).

const MAX_ENTRIES := 6
const FADE_AFTER_MS := 20000
const FADE_MS := 1500
const LOG_WIDTH := 360
const LOG_NARROW := int(HudStyle.RIGHT_COL_W)   # largeur dans la zone réservée à droite
const NARROW_MAX_ENTRIES := 3
const SEV_COLORS := {
	"crit": Color(0.93, 0.34, 0.28),
	"warn": Color(0.92, 0.66, 0.26),
	"good": Color(0.45, 0.82, 0.48),
	"info": Color(0.55, 0.72, 0.98),
	"plain": Color(0.62, 0.60, 0.55),
}

var hud: HUD
var entries: Array = []          # {text, sev, tick, born_ms, target, panel}
var _box: VBoxContainer
var _toggle: Button
var _shown := true
var _unread := 0
var _hover := false
var _narrow := false
var _clock_ms := 0               # horloge du journal (ms) : n'avance pas en pause
var _pending_toasts: Array = []  # {text, frame}
var _history_frame := -1         # image de la dernière entrée d'historique reçue


func setup(h: HUD) -> void:
	hud = h
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	anchor_left = 1.0
	anchor_top = 1.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	_apply_width()
	offset_top = -330
	offset_bottom = -98
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.add_theme_constant_override("separation", 2)
	add_child(_box)
	_toggle = Button.new()
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.flat = true
	_toggle.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toggle.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	_toggle.add_theme_constant_override("h_separation", 4)
	_toggle.add_theme_color_override("font_color", HUD.C_MUTED)
	_toggle.add_theme_color_override("font_hover_color", HUD.C_GOLD)
	_toggle.tooltip_text = "Journal d'événements : survolez pour tout revoir, clic pour masquer / afficher.\nHistorique complet : onglet Hist."
	_toggle.pressed.connect(_on_toggle)
	_box.add_child(_toggle)
	_update_toggle()
	Game.history_logged.connect(_on_history)
	Game.toast_requested.connect(_on_toast)
	Game.world_changed.connect(clear_entries)


# ---------------------------------------------------------------- alimentation

func _now_ms() -> int:
	return _clock_ms

func _apply_width() -> void:
	var w := LOG_NARROW if _narrow else LOG_WIDTH
	offset_left = -(w + 10)
	offset_right = -10

func _on_history(entry: Dictionary) -> void:
	_history_frame = Engine.get_process_frames()
	var text := String(entry.get("text", ""))
	# un toast de la même image est le doublon de cette entrée : on l'écarte
	_pending_toasts.clear()
	add_entry(text, _sev_of(text, String(entry.get("type", "info"))), int(entry.get("tick", Game.tick)))

func _on_toast(text: String) -> void:
	var frame := Engine.get_process_frames()
	if frame == _history_frame:
		return   # l'entrée d'historique correspondante vient d'être ajoutée
	_pending_toasts.append({"text": text, "frame": frame})

## Ajoute les toasts en attente (sans entrée d'historique dans leur image). Appelé chaque image.
func flush_pending(force := false) -> void:
	var frame := Engine.get_process_frames()
	var keep: Array = []
	for t: Dictionary in _pending_toasts:
		if force or int(t.frame) < frame:
			add_entry(String(t.text), _sev_of(String(t.text), ""), Game.tick)
		else:
			keep.append(t)
	_pending_toasts = keep

func _sev_of(text: String, type: String) -> String:
	var up := text.to_upper()
	if type == "raid" or type == "death" or up.contains("RAID") or up.contains("ALERTE") \
			or up.contains("PESTE") or up.contains("INFESTATION") or up.contains("ENRAGÉ"):
		return "crit"
	if type == "disease" or type == "event" or up.contains("ÉPIDÉMIE") or up.contains("ÉVÉNEMENT") \
			or up.contains("INCENDIE") or up.contains("EXPLOS"):
		return "warn"
	if type == "quest" or type == "research" or type == "trade" or up.contains("REJOINT") \
			or up.contains("ACCOMPLIE") or up.contains("ACHEVÉE") or up.contains("NAISSANCE") \
			or up.contains("APPRIVOIS"):
		return "good"
	if type == "info" or type == "":
		return "plain" if type == "info" else "info"
	return "info"

## Ajoute une entrée (dédoublonnée sur les dernières). `target` optionnel : Pawn, Vector2i…
func add_entry(text: String, sev := "info", tick := -1, target = null) -> void:
	if text.is_empty():
		return
	for e in entries:
		if e.text == text and _now_ms() - int(e.born_ms) < 3000:
			return
	if target == null:
		target = _guess_target(text)
	var e := {"text": text, "sev": sev, "tick": Game.tick if tick < 0 else tick,
			"born_ms": _now_ms(), "target": target, "panel": null, "ts": null, "lbl": null}
	e.panel = _make_panel(e)
	entries.append(e)
	_box.add_child(e.panel)
	_box.move_child(e.panel, _box.get_child_count() - 2)   # avant le bouton
	while entries.size() > MAX_ENTRIES:
		var old: Dictionary = entries.pop_front()
		(old.panel as Node).queue_free()
	if not _shown:
		_unread += 1
		_update_toggle()
	_apply_visibility()

func clear_entries() -> void:
	_pending_toasts.clear()
	for e in entries:
		(e.panel as Node).queue_free()
	entries.clear()
	_unread = 0
	_update_toggle()

## Position associée à un événement d'après son texte (colon nommé, pillards, incendie…).
func _guess_target(text: String):
	if Game.world == null:
		return null
	for p: Pawn in Game.pawns:
		if not p.dead and (text.contains(p.pname) or text.contains(String(p.pname).split(" ")[0])):
			return p
	var up := text.to_upper()
	if up.contains("RAID") or up.contains("PILLARD"):
		for r: Raider in Game.raiders:
			if is_instance_valid(r) and not r.dead and not r.friendly:
				return r
	if up.contains("INCENDIE") and not Game.world.fires.is_empty():
		return Game.world.xy(Game.world.fires.keys()[0])
	if up.contains("INFESTATION") or up.contains("RUCHE"):
		var hives: Array = hud._m_bars.hive_tiles()
		if not hives.is_empty():
			return hives[0]
	if up.contains("ENRAGÉ"):
		for a: Animal in Game.animals:
			if is_instance_valid(a) and not a.dead and a.manhunter:
				return a
	return null

# ---------------------------------------------------------------- affichage

func _timestamp(tick: int) -> String:
	var h := fmod(6.0 + float(tick) / Defs.TICKS_PER_HOUR, 24.0)
	var d := 1 + int((tick + 6.0 * Defs.TICKS_PER_HOUR) / Defs.TICKS_PER_DAY)
	return "J%d %02d:%02d" % [d, int(h), int(fmod(h, 1.0) * 60.0)]

func _make_panel(e: Dictionary) -> PanelContainer:
	var col: Color = SEV_COLORS.get(e.sev, SEV_COLORS.info)
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.095, 0.82)
	sb.border_color = col
	sb.border_width_left = 3
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 7
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	pc.add_theme_stylebox_override("panel", sb)
	var has_target: bool = e.target != null
	pc.tooltip_text = "%s — %s%s" % [_timestamp(e.tick), e.text,
			"\nClic : centrer la caméra" if has_target else ""]
	pc.mouse_filter = Control.MOUSE_FILTER_STOP
	if has_target:
		pc.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var hb := HBoxContainer.new()
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 6)
	var ts := Label.new()
	ts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ts.text = _timestamp(e.tick)
	ts.add_theme_font_size_override("font_size", HudStyle.FS_SMALL)
	e.ts = ts
	ts.add_theme_color_override("font_color", HUD.C_MUTED)
	ts.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hb.add_child(ts)
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = e.text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.lbl = l
	l.add_theme_font_size_override("font_size", HudStyle.FS_BODY)
	l.add_theme_color_override("font_color", col.lerp(Color.WHITE, 0.55) if e.sev != "plain" else HUD.C_TEXT)
	hb.add_child(l)
	pc.add_child(hb)
	_size_entry(e, pc)
	var ent: Dictionary = e
	pc.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT \
				and ent.target != null:
			hud._m_bars.focus_target(ent.target))
	return pc

## Largeur d'une entrée selon le mode (large / colonne étroite sans horodatage).
func _size_entry(e: Dictionary, pc: PanelContainer) -> void:
	var w := LOG_NARROW if _narrow else LOG_WIDTH
	pc.custom_minimum_size = Vector2(w, 0)
	(e.ts as Label).visible = not _narrow
	(e.lbl as Label).custom_minimum_size = Vector2(w - (24 if _narrow else 96), 0)

func _on_toggle() -> void:
	_shown = not _shown
	if _shown:
		_unread = 0
	_update_toggle()
	_apply_visibility()

func _update_toggle() -> void:
	if _toggle == null:
		return
	_toggle.text = "Journal %s%s" % ["[-]" if _shown else "[+]",
			(" (%d)" % _unread) if _unread > 0 and not _shown else ""]

## Opacité d'une entrée : 1 jusqu'à FADE_AFTER_MS, puis fondu ; 1 si le journal est survolé.
func _alpha_of(e: Dictionary) -> float:
	if _hover:
		return 1.0
	var age := _now_ms() - int(e.born_ms)
	return clampf(1.0 - float(age - FADE_AFTER_MS) / float(FADE_MS), 0.0, 1.0)

func _apply_visibility() -> void:
	var budget := NARROW_MAX_ENTRIES if _narrow else MAX_ENTRIES
	for i in range(entries.size() - 1, -1, -1):
		var e: Dictionary = entries[i]
		var pc: PanelContainer = e.panel
		var a := _alpha_of(e) if _shown else 0.0
		var show_it := a > 0.01 and budget > 0
		if show_it:
			budget -= 1
		pc.modulate.a = a
		pc.visible = show_it

## Vrai si un panneau central visible déborde sous la zone du journal (large).
func _panel_under_log() -> bool:
	var vs := get_viewport_rect().size
	var left := vs.x - (LOG_WIDTH + 10.0) - 4.0
	for p in hud.center_panels():
		if p != null and p.visible and (p as Control).get_global_rect().end.x > left:
			return true
	return false

func _process(d: float) -> void:
	if Game.speed > 0:
		_clock_ms += int(d * 1000.0)
	flush_pending()
	var narrow := _panel_under_log() if hud != null else false
	if narrow != _narrow:
		_narrow = narrow
		_apply_width()
		for e in entries:
			_size_entry(e, e.panel)
	var over := false
	if _toggle != null and _toggle.is_visible_in_tree():
		var m := get_global_mouse_position()
		over = _toggle.get_global_rect().has_point(m)
		if not over:
			for e in entries:
				var pc: PanelContainer = e.panel
				if pc.visible and pc.get_global_rect().has_point(m):
					over = true
					break
	_hover = over
	_apply_visibility()
