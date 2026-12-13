class_name HUD
extends CanvasLayer
## Interface façon RimWorld (ardoise sombre, liserés laiton, portraits HD, icônes dédiées) :
##   haut-gauche : barre des colons · haut-droite : ressources + alertes
##   bas-droite : temps/vitesse/sauvegarde · bas-gauche : Architecte + inspection
##   bas-centre : onglets Ordres / Zones / Travail (grande table)

const C_BG := Color(0.105, 0.115, 0.130, 0.95)
const C_CARD := Color(0.155, 0.168, 0.190, 0.96)
const C_CARD_HOVER := Color(0.225, 0.240, 0.265, 0.98)
const C_CARD_ACT := Color(0.255, 0.225, 0.155, 0.98)
const C_BORDER := Color(0.39, 0.36, 0.30, 0.95)
const C_BORDER_HOVER := Color(0.66, 0.58, 0.42, 1.0)
const C_GOLD := Color(0.92, 0.76, 0.34, 1.0)
const C_TEXT := Color(0.94, 0.91, 0.86)
const C_MUTED := Color(0.66, 0.64, 0.59)

var view: WorldView = null

# --- éléments
var ui_root: Control
var colonist_bar: HBoxContainer
var draft_bar: HBoxContainer
var right_column: VBoxContainer
var resource_panel: PanelContainer
var resource_rows := {}
var alert_panel: Button
var alert_label: Label
var colony_alerts_box: VBoxContainer
var lesson_panel: PanelContainer
var lesson_title: Label
var lesson_body: Label
var tutorial_panel: TutorialPanel     # vague 16 : tutoriel guidé
var hover_panel: PanelContainer
var hover_label: Label
var system_menu: SystemMenu
var world_map_panel: WorldMapPanel
var time_panel: PanelContainer
var day_icon: TextureRect
var date_label: Label
var weather_label: Label
var speed_buttons: Array = []
var architect_button: Button
var bottom_bar: HBoxContainer
var tab_dock: PanelContainer
var tab_bar: HBoxContainer
var architect_panel: PanelContainer
var sub_panel: PanelContainer
var sub_content: VBoxContainer
var work_panel: PanelContainer
var work_content: VBoxContainer
var schedule_panel: PanelContainer
var schedule_content: VBoxContainer
var research_panel: PanelContainer
var research_content: VBoxContainer
var faction_panel: PanelContainer
var faction_content: VBoxContainer
var quest_panel: PanelContainer
var quest_content: VBoxContainer
var animals_panel: PanelContainer
var animals_content: VBoxContainer
var restrictions_panel: PanelContainer
var restrictions_content: VBoxContainer
var assign_panel: PanelContainer
var assign_content: VBoxContainer
var history_panel: PanelContainer
var history_content: VBoxContainer
var stats_panel: PanelContainer
var stats_content: VBoxContainer
var trade_panel: PanelContainer
var trade_content: VBoxContainer
var trade_caravan: Caravan = null
var inspect_panel: PanelContainer
var inspect_content: VBoxContainer
var toast_panel: PanelContainer
var toast_label: Label
var hint_panel: PanelContainer
var tool_hint: Label

var active_menu := ""        # "", "architect", "zones", "orders", "work", "schedule",
                             # "assign", "animals", "restrictions", "research",
                             # "factions", "quests", "history", "stats", "world"
var menu_buttons := {}
var tool := {}
var toast_until := 0  # échéance en ms réelles (Time.get_ticks_msec)
var _prev_raider_count := 0
# vague 8 : filtres de recherche & arborescence Travail
var arch_filter := ""
var arch_search: LineEdit = null
var arch_list: VBoxContainer = null
var animals_filter := ""
var animals_search: LineEdit = null
var trade_filter := ""
var trade_search: LineEdit = null
var bills_filter := ""
var history_filter := "all"
var expanded_pawns := {}
var _last_work_sig := ""

# Modules (code déplacé dans scripts/ui/hud/ ; l'état partagé reste ici)
var _m_style: HudStyle = HudStyle.new(self)
var _m_bars: HudBars = HudBars.new(self)
var offscreen: HudOffscreen   # flèches hors écran (pillards, incendies)
var event_log: HudLog         # journal d'événements en direct
var _m_overlay: HudOverlay = HudOverlay.new(self)
var _m_architect: HudArchitect = HudArchitect.new(self)
var _m_work_panels: HudWorkPanels = HudWorkPanels.new(self)
var _m_pawn_panels: HudPawnPanels = HudPawnPanels.new(self)
var _m_info_panels: HudInfoPanels = HudInfoPanels.new(self)
var _m_trade: HudTrade = HudTrade.new(self)
var _m_inspector: HudInspector = HudInspector.new(self)
var _m_inspector_tile: HudInspectorTile = HudInspectorTile.new(self)
var _m_tools: HudTools = HudTools.new(self)

static func style_panel(bg := C_BG, border := C_BORDER, radius := 5, pad := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.shadow_color = Color(0, 0, 0, 0.52)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	return sb

static func style_button(bg: Color, border: Color, pad_x := 10, pad_y := 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 2
	sb.set_corner_radius_all(4)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

## Casse les cycles de références (callables de mise à jour du colon capturant le module) à la sortie.
func _exit_tree() -> void:
	if _m_inspector != null:
		_m_inspector.release()


func _ready() -> void:
	layer = 10
	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Thème global pour infobulles soignées façon RimWorld
	var theme := Theme.new()
	theme.set_stylebox("panel", "TooltipPanel", style_panel(Color(0.08, 0.09, 0.105, 0.97), C_GOLD, 4, 7))
	theme.set_color("font_color", "TooltipLabel", C_TEXT)
	theme.set_font_size("font_size", "TooltipLabel", HudStyle.FS_BODY)
	ui_root.theme = theme
	add_child(ui_root)

	_build_colonist_bar()
	_build_draft_bar()
	_build_right_column()
	offscreen = HudOffscreen.new()
	offscreen.setup(self)
	ui_root.add_child(offscreen)
	event_log = HudLog.new()
	event_log.setup(self)
	ui_root.add_child(event_log)
	_build_toast()
	_build_tool_hint()
	_build_hover_readout()
	_build_bottom_tabs()
	_build_time_panel()
	_build_architect_panel()
	_build_sub_panel()
	_build_work_panel()
	_build_schedule_panel()
	_build_research_panel()
	_build_faction_panel()
	_build_quest_panel()
	_build_animals_panel()
	_build_restrictions_panel()
	_build_assign_panel()
	_build_history_panel()
	_build_stats_panel()
	_build_trade_panel()
	_build_inspect()

	system_menu = SystemMenu.new()
	system_menu.toast_requested.connect(show_toast)
	ui_root.add_child(system_menu)

	world_map_panel = WorldMapPanel.new()
	ui_root.add_child(world_map_panel)
	world_map_panel.closed.connect(_on_world_map_closed)

	# vague 16 : panneau du tutoriel guidé (plein écran, filtre IGNORE —
	# n'intercepte que les clics sur ses propres boutons)
	tutorial_panel = TutorialPanel.new()
	ui_root.add_child(tutorial_panel)
	if Game.tutorial != null:
		Game.tutorial.step_changed.connect(_on_tutorial_step)

	Game.stats_changed.connect(_on_stats)
	Game.selection_changed.connect(_refresh_inspect)
	Game.speed_changed.connect(_refresh_speed)
	Game.raid_changed.connect(_on_raid_changed)
	Game.quest_changed.connect(func():
		if quest_panel.visible:
			_rebuild_quest_panel())
	Game.history_logged.connect(func(_entry):
		if history_panel.visible:
			_rebuild_history_panel())
	Game.toast_requested.connect(show_toast)
	Game.lesson_unlocked.connect(func(_lesson): _refresh_lesson())
	Game.draft_changed.connect(func():
		_refresh_colonist_bar()
		_refresh_draft_bar()
		_refresh_inspect())
	Game.world_changed.connect(func():
		active_menu = ""
		sub_panel.visible = false
		work_panel.visible = false
		schedule_panel.visible = false
		assign_panel.visible = false
		research_panel.visible = false
		faction_panel.visible = false
		quest_panel.visible = false
		animals_panel.visible = false
		restrictions_panel.visible = false
		history_panel.visible = false
		stats_panel.visible = false
		trade_panel.visible = false
		trade_caravan = null
		architect_panel.visible = false
		architect_button.button_pressed = false
		_apply_button_styles(architect_button, false)
		for m in menu_buttons:
			menu_buttons[m].button_pressed = false
			_apply_button_styles(menu_buttons[m], false)
		if world_map_panel.is_open():
			world_map_panel.close()
		_clear_tool()
		_on_stats())

# La carte du monde a été fermée (Échap / bouton Fermer) : resynchronise l'onglet.
# (Si la fermeture vient de _toggle_menu, active_menu n'est déjà plus "world".)
func _on_world_map_closed() -> void:
	if active_menu != "world":
		return
	active_menu = ""
	for m in menu_buttons:
		menu_buttons[m].button_pressed = false
		_apply_button_styles(menu_buttons[m], false)
	_refresh_tool_hint()

func _process(_d: float) -> void:
	# le toast suit le temps réel (le tick n'avance pas en pause)
	if toast_panel.visible and Time.get_ticks_msec() > toast_until:
		toast_panel.visible = false
	_m_overlay.layout_top_banners()
	# inspecteur : suivi caméra + mise à jour légère ~2 fois/s (sans reconstruire sous la souris)
	_m_inspector.tick()
	if Game.world != null and day_icon != null:
		var is_day := WorldView.day_factor() >= 0.45
		day_icon.texture = TexGen.ui_icon("sun" if is_day else "moon")
	_refresh_hover_readout()
	_tick_banner()

func open_menu(tab := "saves") -> void:
	if system_menu != null:
		system_menu.open(tab)

func close_menu() -> void:
	if system_menu != null:
		system_menu.close()

func is_menu_open() -> bool:
	return system_menu != null and system_menu.is_open()

## Panneaux d'onglets / menus du bas (pour les calculs de recouvrement : journal, bandeaux).
func center_panels() -> Array:
	return [architect_panel, sub_panel, work_panel, schedule_panel, assign_panel, animals_panel,
			restrictions_panel, research_panel, faction_panel, quest_panel, history_panel,
			stats_panel, trade_panel]

func show_toast(text: String) -> void:
	toast_label.text = text
	toast_panel.visible = true
	toast_until = Time.get_ticks_msec() + 5000
	_m_overlay.layout_top_banners()

func _on_raid_changed() -> void:
	refresh_alert()
	if Game.raiders.size() > _prev_raider_count:
		show_toast("RAID : %d pillard%s approchent !" % [Game.raiders.size(),
				"s" if Game.raiders.size() > 1 else ""])
	_prev_raider_count = Game.raiders.size()

func refresh_alert() -> void:
	var count := Game.raiders.size()
	alert_panel.visible = false   # le raid est fusionné dans colony_alerts_box (HudBars)
	if count > 0:
		alert_label.text = "RAID : %d pillard%s" % [count, "s" if count > 1 else ""]
	_refresh_colony_alerts()

# ---------------------------------------------------------------- barre des colons (haut-gauche)

## Raccourcis clavier des onglets (touche affichée -> menu). Aucune touche déjà prise :
## F2/F3/F4/F6/F7/F8 sont libres ; H (historique) et M (monde) existaient déjà.
const TAB_KEYS := {"architect": "F2", "orders": "F3", "zones": "F4", "work": "F6",
		"schedule": "F7", "research": "F8", "history": "H", "world": "M"}
## Onglets groupés : Carte | Colons | Colonie  [clé, nom complet, icône, infobulle]
const TAB_GROUPS := [
	[["orders", "Ordres", "orders", "Ordres de colonie : abattre, miner, récolter, chasser… (lettres A D C T B F X panneau ouvert)"],
		["zones", "Zones", "zones", "Zones de stockage, culture et enclos (glisser un rectangle sur la carte)"]],
	[["work", "Travail", "work", "Priorités des métiers et arborescence"],
		["schedule", "Planning", "schedule", "Planning horaire 24 h"],
		["assign", "Tenues", "assign", "Tenues / uniformes des colons"],
		["restrictions", "Accès", "restrictions", "Restrictions de zones autorisées par colon"],
		["animals", "Animaux", "animals", "Bétail apprivoisé, dressage et production"]],
	[["research", "Recherche", "target", "Arbre de recherche"],
		["factions", "Factions", "flag", "Relations et diplomatie"],
		["quests", "Quêtes", "scroll", "Quêtes actives"],
		["history", "Historique", "history", "Journal historique de la colonie"],
		["stats", "Stats", "stats", "Courbes et statistiques dans le temps"],
		["world", "Monde", "globe", "Carte du monde et caravanes"]],
]
const TAB_FS := HudStyle.FS_SMALL
var _tab_compact := false
var _tab_laid := false
var _tab_badges: Array = []   # Labels de raccourci superposés aux onglets (masqués en mode compact)

func _tab_tip(menu: String, tip: String) -> String:
	return tip + (" [%s]" % TAB_KEYS[menu] if TAB_KEYS.has(menu) else "")

func _build_bottom_tabs() -> void:
	bottom_bar = HBoxContainer.new()
	bottom_bar.add_theme_constant_override("separation", 6)
	_anchored(bottom_bar, 0.0, 1.0, 1.0, 1.0, 10, -52, -10, -8)
	ui_root.add_child(bottom_bar)

	architect_button = _tab_button("Architecte", "architect", func(): _toggle_menu("architect"), HudStyle.FS_SMALL)
	architect_button.toggle_mode = true
	architect_button.tooltip_text = _tab_tip("architect", "Architecte : murs, sols, mobilier, production… (clic pour ouvrir/fermer)")
	architect_button.set_meta("pad_x", 6)
	architect_button.expand_icon = true
	architect_button.add_theme_constant_override("icon_max_width", 18)
	architect_button.add_theme_constant_override("h_separation", 4)
	_apply_button_styles(architect_button, false)
	architect_button.custom_minimum_size = Vector2(112, 44)
	architect_button.size_flags_vertical = Control.SIZE_FILL
	_add_tab_badge(architect_button, "architect")
	_style_tab(architect_button, false)
	bottom_bar.add_child(architect_button)

	tab_dock = PanelContainer.new()
	tab_dock.add_theme_stylebox_override("panel", style_panel(C_BG, C_BORDER, 4, 3))
	tab_dock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_dock.size_flags_vertical = Control.SIZE_FILL
	bottom_bar.add_child(tab_dock)

	tab_bar = HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 2)
	tab_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_bar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tab_dock.add_child(tab_bar)
	for gi in TAB_GROUPS.size():
		if gi > 0:
			var sep := VSeparator.new()
			sep.add_theme_constant_override("separation", 12)
			sep.modulate = Color(1, 1, 1, 0.8)
			tab_bar.add_child(sep)
		for entry in TAB_GROUPS[gi]:
			var key: String = entry[0]
			var b := _tab_button(entry[1], entry[2], func(): _toggle_menu(key), TAB_FS)
			b.toggle_mode = true
			b.tooltip_text = _tab_tip(key, entry[3])
			b.set_meta("pad_x", 4)
			b.set_meta("pad_y", 4)
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 14)
			b.add_theme_constant_override("h_separation", 3)
			_apply_button_styles(b, false)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.custom_minimum_size = Vector2(38, 36)
			_add_tab_badge(b, key)
			menu_buttons[key] = b
			tab_bar.add_child(b)
	bottom_bar.resized.connect(_layout_tabs)
	_layout_tabs.call_deferred()

## Petit badge de raccourci en haut à droite de l'onglet (si une touche lui est associée).
func _add_tab_badge(b: Button, menu: String) -> void:
	if not TAB_KEYS.has(menu):
		return
	var l := _label(TAB_KEYS[menu], HudStyle.FS_SMALL, C_MUTED)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# badge en exposant : il occupe le bandeau supérieur du bouton, le texte est abaissé (cf. _style_tab)
	var bw := int(ceil(l.get_theme_font("font").get_string_size(TAB_KEYS[menu],
			HORIZONTAL_ALIGNMENT_LEFT, -1, HudStyle.FS_SMALL).x)) + 3
	b.set_meta("badge_w", bw)
	_anchored(l, 1.0, 0.0, 1.0, 0.0, -bw - 4, -2, -4, 13)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	b.add_child(l)
	_tab_badges.append(l)

## Largeur à plat (une ligne) des onglets : bascule en mode compact (icône au-dessus du nom,
## sur deux lignes) si elle dépasse la place disponible ; le nom reste toujours complet.
func _layout_tabs() -> void:
	if tab_bar == null or bottom_bar == null or time_panel == null or menu_buttons.is_empty():
		return
	var font := architect_button.get_theme_font("font", "Button")
	var need := 0.0
	for k in menu_buttons:
		var b: Button = menu_buttons[k]
		need += font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAB_FS).x + 14 + 3 + 2 * 4 + 6
	need += (TAB_GROUPS.size() - 1) * 14.0 + (menu_buttons.size() - 1) * 2.0 + 14.0
	var avail := bottom_bar.size.x - architect_button.get_combined_minimum_size().x \
			- time_panel.get_combined_minimum_size().x - 12.0
	var compact := need > avail
	if _tab_laid and compact == _tab_compact:
		return
	_tab_compact = compact
	_tab_laid = true
	for k in menu_buttons:
		var b: Button = menu_buttons[k]
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP if compact else VERTICAL_ALIGNMENT_CENTER
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER if compact else HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("pad_y", 2 if compact else 4)
		b.custom_minimum_size = Vector2(38, 36)
		_style_tab(b, k == active_menu)
	for l: Label in _tab_badges:
		if l.get_parent() != architect_button:
			l.visible = not compact

## Style d'un onglet : l'onglet actif a un fond chaud, un cadre doré et un filet inférieur épais.
func _style_tab(b: Button, active: bool) -> void:
	_apply_button_styles(b, active)
	# le contenu est abaissé sous le badge de raccourci en exposant (sauf en mode compact : badge masqué)
	if b == architect_button or not _tab_compact:
		for st in ["normal", "hover", "pressed"]:
			var sbm := b.get_theme_stylebox(st) as StyleBoxFlat
			if sbm != null:
				sbm.content_margin_top += 10
				sbm.content_margin_bottom = 1.0
	if not active:
		return
	for st in ["normal", "hover", "pressed"]:
		var sb := b.get_theme_stylebox(st) as StyleBoxFlat
		if sb != null:
			sb.bg_color = Color(0.32, 0.26, 0.13, 0.99)
			sb.border_color = C_GOLD
			sb.border_width_bottom = 4

func _toggle_menu(menu: String) -> void:
	if active_menu == menu:
		active_menu = ""
		_clear_tool()
		if menu == "trade":
			trade_panel.visible = false
			trade_caravan = null
	else:
		active_menu = menu
	sub_panel.visible = active_menu == "zones" or active_menu == "orders"
	work_panel.visible = active_menu == "work"
	schedule_panel.visible = active_menu == "schedule"
	assign_panel.visible = active_menu == "assign"
	animals_panel.visible = active_menu == "animals"
	restrictions_panel.visible = active_menu == "restrictions"
	research_panel.visible = active_menu == "research"
	faction_panel.visible = active_menu == "factions"
	quest_panel.visible = active_menu == "quests"
	history_panel.visible = active_menu == "history"
	stats_panel.visible = active_menu == "stats"
	architect_panel.visible = active_menu == "architect"
	# la carte du monde est un panneau plein écran (pause auto à l'ouverture)
	var want_world: bool = active_menu == "world"
	if want_world and not world_map_panel.is_open():
		world_map_panel.open()
	elif not want_world and world_map_panel.is_open():
		world_map_panel.close()
	architect_button.button_pressed = active_menu == "architect"
	_style_tab(architect_button, active_menu == "architect")
	for m in menu_buttons:
		menu_buttons[m].button_pressed = m == active_menu
		_style_tab(menu_buttons[m], m == active_menu)
	_rebuild_panels()
	_refresh_tool_hint()

func _rebuild_panels() -> void:
	for c in sub_content.get_children():
		c.queue_free()
	match active_menu:
		"zones":
			_build_zones_menu()
		"orders":
			_build_orders_menu()
	if work_panel.visible:
		_rebuild_work_panel()
	if schedule_panel.visible:
		_rebuild_schedule_panel()
	if assign_panel.visible:
		_rebuild_assign_panel()
	if animals_panel.visible:
		_rebuild_animals_panel()
	if restrictions_panel.visible:
		_rebuild_restrictions_panel()
	if research_panel.visible:
		_rebuild_research_panel()
	if faction_panel.visible:
		_rebuild_faction_panel()
	if quest_panel.visible:
		_rebuild_quest_panel()
	if history_panel.visible:
		_rebuild_history_panel()
	if stats_panel.visible:
		_rebuild_stats_panel()
	_refresh_inspect()

# ---------------------------------------------------------------- Architecte (bas-gauche)

func _on_save() -> void:
	SaveLoad.save_game()
	# vague 16 : sauvegarder valide l'action de l'étape « défense » du tutoriel
	if Game.tutorial != null:
		Game.tutorial.action_seen("save")
	show_toast("Partie sauvegardée.")

func _on_load() -> void:
	if SaveLoad.load_game():
		show_toast("Partie chargée.")
	else:
		show_toast("Aucune sauvegarde trouvée.")

# ================================================================ rafraîchissements

# Liste récursivement les ScrollContainer d'un panneau (hors nœuds en suppression).
func _collect_scrolls(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is ScrollContainer:
			out.append(c)
		_collect_scrolls(c, out)

# Reconstruit un panneau en conservant la position de défilement de ses
# ScrollContainer (restaurée après la mise en page, par ordre d'apparition).
func _keep_scroll(root: Control, rebuild: Callable) -> void:
	var before: Array = []
	_collect_scrolls(root, before)
	var saved: Array[Vector2i] = []
	for sc in before:
		saved.append(Vector2i(sc.scroll_horizontal, sc.scroll_vertical))
	rebuild.call()
	if not saved.is_empty():
		_restore_scroll(root, saved)

func _restore_scroll(root: Control, saved: Array[Vector2i]) -> void:
	# deux frames : suppression des anciens nœuds puis taille du contenu connue
	for _i in 2:
		await get_tree().process_frame
		if not is_instance_valid(root):
			return
		var now: Array = []
		_collect_scrolls(root, now)
		for i in mini(now.size(), saved.size()):
			now[i].scroll_horizontal = saved[i].x
			now[i].scroll_vertical = saved[i].y

func _on_stats() -> void:
	_refresh_speed()
	_refresh_resources()
	_refresh_colonist_bar()
	refresh_alert()
	_refresh_inspect()
	if active_menu == "work":
		if _work_panel_sig() != _last_work_sig:
			_keep_scroll(work_panel, _rebuild_work_panel)
	elif active_menu == "architect":
		_keep_scroll(architect_panel, _rebuild_architect_menu)
	elif active_menu == "schedule":
		_keep_scroll(schedule_panel, _rebuild_schedule_panel)
	elif active_menu == "assign":
		_keep_scroll(assign_panel, _rebuild_assign_panel)
	elif active_menu == "animals":
		_keep_scroll(animals_panel, _rebuild_animals_panel)
	elif active_menu == "restrictions":
		_keep_scroll(restrictions_panel, _rebuild_restrictions_panel)
	elif active_menu == "research":
		_keep_scroll(research_panel, _rebuild_research_panel)
	elif active_menu == "factions":
		_keep_scroll(faction_panel, _rebuild_faction_panel)
	elif active_menu == "quests":
		_keep_scroll(quest_panel, _rebuild_quest_panel)
	elif active_menu == "history":
		_keep_scroll(history_panel, _rebuild_history_panel)
	elif active_menu == "stats":
		_keep_scroll(stats_panel, _rebuild_stats_panel)
	elif trade_panel.visible:
		_keep_scroll(trade_panel, _rebuild_trade_panel)
	if active_menu == "zones":
		for c in sub_content.get_children():
			c.queue_free()
		_build_zones_menu()


# ================================================================ délégation vers les modules (API conservée)

# --- HudStyle
func _apply_button_styles(b: Button, active := false) -> void:
	_m_style._apply_button_styles(b, active)
func _button(text: String, cb: Callable, fs := 13) -> Button:
	return _m_style._button(text, cb, fs)
func _tab_button(text: String, icon_name: String, cb: Callable, fs := 14) -> Button:
	return _m_style._tab_button(text, icon_name, cb, fs)
func _label(text: String, fs := 13, col := C_TEXT) -> Label:
	return _m_style._label(text, fs, col)
func _hint(text: String) -> Label:
	return _m_style._hint(text)
func _divider() -> ColorRect:
	return _m_style._divider()
func _anchored(control: Control, l: float, t: float, r: float, b: float,
		ol := 0.0, ot := 0.0, orr := 0.0, ob := 0.0) -> void:
	_m_style._anchored(control, l, t, r, b, ol, ot, orr, ob)
func _search_box(placeholder: String, initial: String, on_changed: Callable) -> LineEdit:
	return _m_style._search_box(placeholder, initial, on_changed)

# --- HudBars
func _build_colonist_bar() -> void:
	_m_bars._build_colonist_bar()
func _build_draft_bar() -> void:
	_m_bars._build_draft_bar()
func _refresh_draft_bar() -> void:
	_m_bars._refresh_draft_bar()
func _refresh_colonist_bar() -> void:
	_m_bars._refresh_colonist_bar()
func _mini_bar(width: float, height: float, frac: float, col: Color) -> Panel:
	return _m_bars._mini_bar(width, height, frac, col)
func _build_right_column() -> void:
	_m_bars._build_right_column()
func _refresh_lesson() -> void:
	_m_bars._refresh_lesson()
func _on_tutorial_step(_step: Dictionary) -> void:
	_m_bars._on_tutorial_step(_step)
func tutorial_target(tname: String) -> Control:
	return _m_bars.tutorial_target(tname)
func _refresh_colony_alerts() -> void:
	_m_bars._refresh_colony_alerts()
func _refresh_resources() -> void:
	_m_bars._refresh_resources()

# --- HudOverlay
func _build_toast() -> void:
	_m_overlay._build_toast()
func _build_tool_hint() -> void:
	_m_overlay._build_tool_hint()
func _refresh_tool_hint() -> void:
	_m_overlay._refresh_tool_hint()
func _build_hover_readout() -> void:
	_m_overlay._build_hover_readout()
func _refresh_hover_readout() -> void:
	_m_overlay._refresh_hover_readout()
func _build_time_panel() -> void:
	_m_overlay._build_time_panel()
func _refresh_speed() -> void:
	_m_overlay._refresh_speed()

# --- HudArchitect
func _build_architect_panel() -> void:
	_m_architect._build_architect_panel()
func _rebuild_architect_menu() -> void:
	_m_architect._rebuild_architect_menu()
func _build_sub_panel() -> void:
	_m_architect._build_sub_panel()
func _build_zones_menu() -> void:
	_m_architect._build_zones_menu()
func _build_orders_menu() -> void:
	_m_architect._build_orders_menu()

# --- HudWorkPanels
func _build_work_panel() -> void:
	_m_work_panels._build_work_panel()
func _work_panel_sig() -> String:
	return _m_work_panels._work_panel_sig()
func _rebuild_work_panel() -> void:
	_m_work_panels._rebuild_work_panel()
func _build_schedule_panel() -> void:
	_m_work_panels._build_schedule_panel()
func _rebuild_schedule_panel() -> void:
	_m_work_panels._rebuild_schedule_panel()

# --- HudPawnPanels
func _build_animals_panel() -> void:
	_m_pawn_panels._build_animals_panel()
func _rebuild_animals_panel() -> void:
	_m_pawn_panels._rebuild_animals_panel()
func _build_restrictions_panel() -> void:
	_m_pawn_panels._build_restrictions_panel()
func _rebuild_restrictions_panel() -> void:
	_m_pawn_panels._rebuild_restrictions_panel()
func _build_assign_panel() -> void:
	_m_pawn_panels._build_assign_panel()
func _rebuild_assign_panel() -> void:
	_m_pawn_panels._rebuild_assign_panel()

# --- HudInfoPanels
func _build_history_panel() -> void:
	_m_info_panels._build_history_panel()
func _rebuild_history_panel() -> void:
	_m_info_panels._rebuild_history_panel()
func _build_stats_panel() -> void:
	_m_info_panels._build_stats_panel()
func _rebuild_stats_panel() -> void:
	_m_info_panels._rebuild_stats_panel()
func _build_research_panel() -> void:
	_m_info_panels._build_research_panel()
func _rebuild_research_panel() -> void:
	_m_info_panels._rebuild_research_panel()
func _build_faction_panel() -> void:
	_m_info_panels._build_faction_panel()
func _rebuild_faction_panel() -> void:
	_m_info_panels._rebuild_faction_panel()
func _build_quest_panel() -> void:
	_m_info_panels._build_quest_panel()
func _rebuild_quest_panel() -> void:
	_m_info_panels._rebuild_quest_panel()

# --- HudTrade
func _build_trade_panel() -> void:
	_m_trade._build_trade_panel()
func open_trade(caravan: Caravan) -> void:
	_m_trade.open_trade(caravan)
func _rebuild_trade_panel() -> void:
	_m_trade._rebuild_trade_panel()

# --- HudInspector
func _build_inspect() -> void:
	_m_inspector._build_inspect()
func _refresh_inspect() -> void:
	_m_inspector._refresh_inspect()
func _bar(title: String, value: float, col: Color, text := "") -> void:
	_m_inspector._bar(title, value, col, text)

# --- HudInspectorTile
func _inspect_tile(v: Vector2i) -> void:
	_m_inspector_tile._inspect_tile(v)

# --- HudTools
func _set_tool(t: Dictionary) -> void:
	_m_tools._set_tool(t)
func _clear_tool() -> void:
	_m_tools._clear_tool()
func cancel_tool() -> void:
	_m_tools.cancel_tool()
func get_tool() -> Dictionary:
	return _m_tools.get_tool()
func apply_tool_rect(a: Vector2i, b: Vector2i) -> void:
	_m_tools.apply_tool_rect(a, b)
func _place_blueprint(v: Vector2i, def_id: String) -> void:
	_m_tools._place_blueprint(v, def_id)
func apply_tool_click(v: Vector2i) -> bool:
	return _m_tools.apply_tool_click(v)
func _tick_banner() -> void:
	_m_overlay._tick_banner()
