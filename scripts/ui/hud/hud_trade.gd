class_name HudTrade
extends RefCounted
## Panneau de commerce caravane.
## Module du HUD : le code est déplacé tel quel depuis hud.gd ; l'état partagé reste dans
## le HUD (référence `hud`), qui garde des méthodes de délégation pour l'API publique.

var hud: HUD


func _init(h: HUD) -> void:
	hud = h


func _build_trade_panel() -> void:
	hud.trade_panel = PanelContainer.new()
	hud.trade_panel.add_theme_stylebox_override("panel", HUD.style_panel(HUD.C_BG, HUD.C_BORDER, 6, 12))
	hud._anchored(hud.trade_panel, 0.5, 1.0, 0.5, 1.0, -420, -445, 420, -54)
	hud.trade_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hud.trade_panel.visible = false
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 5)
	hud._trade_search = hud._search_box("Filtrer les articles à acheter ou vendre…", hud._trade_filter, func(txt: String):
		hud._trade_filter = txt
		_rebuild_trade_panel())
	outer.add_child(hud._trade_search)
	hud.trade_content = VBoxContainer.new()
	hud.trade_content.add_theme_constant_override("separation", 5)
	outer.add_child(hud.trade_content)
	hud.trade_panel.add_child(outer)
	hud.ui_root.add_child(hud.trade_panel)

func open_trade(caravan: Caravan) -> void:
	## Panneau d'échange avec une caravane présente (appelé depuis l'inspection).
	hud.trade_caravan = caravan
	for m in hud.menu_buttons:
		hud.menu_buttons[m].button_pressed = false
		hud._apply_button_styles(hud.menu_buttons[m], false)
	hud.active_menu = "trade"
	hud.sub_panel.visible = false
	hud.work_panel.visible = false
	hud.schedule_panel.visible = false
	hud.assign_panel.visible = false
	hud.animals_panel.visible = false
	hud.restrictions_panel.visible = false
	hud.research_panel.visible = false
	hud.faction_panel.visible = false
	hud.quest_panel.visible = false
	hud.history_panel.visible = false
	hud.stats_panel.visible = false
	hud.architect_panel.visible = false
	hud.architect_button.button_pressed = false
	hud.trade_panel.visible = true
	_rebuild_trade_panel()

func _rebuild_trade_panel() -> void:
	if not hud.trade_panel.visible:
		return
	for c in hud.trade_content.get_children():
		c.queue_free()
	var c := hud.trade_caravan
	if c == null or not c.is_trading():
		hud.trade_panel.visible = false
		return
	var q := hud._trade_filter.strip_edges().to_lower()
	hud.trade_content.add_child(hud._label("COMMERCE — %s" % Defs.FACTIONS[c.faction].name, 14, HUD.C_GOLD))
	var gw: float = Game.factions.get_goodwill(c.faction)
	hud.trade_content.add_child(hud._label("Trésorerie de la colonie : %d argent · opinion de la faction : %+.0f"
		% [Game.silver_count(), gw], 12, HUD.C_TEXT))
	var left_label := hud._label("En caisse du marchand : %d argent" % int(c.silver), 11, HUD.C_MUTED)
	hud.trade_content.add_child(left_label)
	hud.trade_content.add_child(hud._divider())
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	# colonne achat
	var buy_col := VBoxContainer.new()
	buy_col.add_theme_constant_override("separation", 4)
	buy_col.add_child(hud._label("ACHAT (stock du marchand)", 12, HUD.C_GOLD))
	var buy_scroll := ScrollContainer.new()
	buy_scroll.custom_minimum_size = Vector2(400, 260)
	var buy_v := VBoxContainer.new()
	buy_v.add_theme_constant_override("separation", 3)
	for s: ItemStack in c.stock:
		if s.n <= 0:
			continue
		if not q.is_empty() and Defs.ITEMS[s.id].name.to_lower().find(q) < 0:
			continue
		buy_v.add_child(_trade_row(s, c, true))
	for ai in c.animals.size():
		var ae: Dictionary = c.animals[ai]
		if not q.is_empty() and Defs.ANIMALS[ae.def_id].name.to_lower().find(q) < 0:
			continue
		var aprice: int = maxi(10, roundi(float(ae.price) * Game.factions.price_mult(c.faction)))
		var arow := PanelContainer.new()
		arow.add_theme_stylebox_override("panel", HUD.style_panel(Color(0.12, 0.13, 0.155, 0.95), HUD.C_BORDER, 3, 4))
		var ahb := HBoxContainer.new()
		ahb.add_theme_constant_override("separation", 6)
		var aic := TextureRect.new()
		aic.texture = TexGen.animal(ae.def_id)
		aic.custom_minimum_size = Vector2(20, 18)
		aic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		aic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ahb.add_child(aic)
		var albl := hud._label("%s (apprivoisé)" % Defs.ANIMALS[ae.def_id].name, 11, HUD.C_TEXT)
		albl.custom_minimum_size = Vector2(160, 0)
		ahb.add_child(albl)
		var apl := hud._label("%d ⟡" % aprice, 11, HUD.C_GOLD)
		apl.custom_minimum_size = Vector2(44, 0)
		ahb.add_child(apl)
		var ai_ref: int = ai
		var c_ref := c
		var abuy := hud._button("Acheter", func():
			if Game.buy_animal_from_caravan(c_ref, ai_ref) == null:
				hud.show_toast("Pas assez d'argent.")
			_rebuild_trade_panel(), 11)
		ahb.add_child(abuy)
		arow.add_child(ahb)
		buy_v.add_child(arow)
	buy_scroll.add_child(buy_v)
	buy_col.add_child(buy_scroll)
	cols.add_child(buy_col)
	# colonne vente
	var sell_col := VBoxContainer.new()
	sell_col.add_theme_constant_override("separation", 4)
	sell_col.add_child(hud._label("VENTE (stock de la colonie)", 12, HUD.C_GOLD))
	var sell_scroll := ScrollContainer.new()
	sell_scroll.custom_minimum_size = Vector2(400, 260)
	var sell_v := VBoxContainer.new()
	sell_v.add_theme_constant_override("separation", 3)
	for item_id in _sellable_items():
		var n: int = Game.world.total_item(item_id)
		if n <= 0:
			continue
		if not q.is_empty() and Defs.ITEMS[item_id].name.to_lower().find(q) < 0:
			continue
		var fake := ItemStack.new()
		fake.id = item_id
		fake.n = n
		fake.quality = -1
		sell_v.add_child(_trade_row(fake, c, false))
	sell_scroll.add_child(sell_v)
	sell_col.add_child(sell_scroll)
	cols.add_child(sell_col)
	hud.trade_content.add_child(cols)
	hud.trade_content.add_child(hud._divider())
	var close_b := hud._button("Fermer le comptoir", func():
		hud.trade_panel.visible = false
		hud.trade_caravan = null
		hud.active_menu = ""
	, 12)
	hud.trade_content.add_child(close_b)

func _sellable_items() -> Array:
	## Objets de la colonie négociables (par valeur décroissante d'intérêt).
	return [Defs.WOOD, Defs.STONE, Defs.STEEL, Defs.LEATHER, Defs.WOOL, Defs.CLOTH,
		Defs.COMPONENT, Defs.GOLD, Defs.JADE, Defs.PLASTEEL, Defs.URANIUM, Defs.CHEMFUEL,
		Defs.APPAREL_SHIRT, Defs.APPAREL_PANTS, Defs.APPAREL_CAP, Defs.APPAREL_VEST,
		Defs.BIONIC_PART, Defs.MILK, Defs.EGG, Defs.RICE, Defs.POTATO, Defs.CORN,
		Defs.BERRIES, Defs.MEAT, Defs.MEAL, Defs.SURVIVAL, Defs.FINE_MEAL,
		Defs.LUXURY_MEAL, Defs.MED, Defs.BANDAGE, Defs.MED2, Defs.AMMO,
		"weapon_bow", "weapon_crossbow", "weapon_pistol", "weapon_rifle",
		"weapon_sniper", "weapon_grenade_launcher"]

func _trade_row(s: ItemStack, c: Caravan, is_buy: bool) -> PanelContainer:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", HUD.style_panel(Color(0.12, 0.13, 0.155, 0.95), HUD.C_BORDER, 3, 4))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var ic := TextureRect.new()
	ic.texture = TexGen.item(s.id, s.quality)
	ic.custom_minimum_size = Vector2(18, 18)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(ic)
	var name_txt: String = Defs.ITEMS[s.id].name
	if s.quality >= 0:
		name_txt += " (%s)" % Defs.quality_name(s.quality)
	var lbl := hud._label("%d × %s" % [s.n, name_txt], 11, HUD.C_TEXT)
	lbl.custom_minimum_size = Vector2(160, 0)
	lbl.clip_text = true
	hb.add_child(lbl)
	var unit: float = c.price_of(s.id, s.quality) if is_buy else c.sale_price(s.id, s.quality)
	var price := hud._label("%d ⟡" % maxi(1, roundi(unit)), 11, HUD.C_GOLD)
	price.custom_minimum_size = Vector2(44, 0)
	hb.add_child(price)
	for count in [1, 10, s.n]:
		if count <= 0 or (count == 10 and s.n <= 10 and count != s.n):
			continue
		var n_ref: int = count
		var b := Button.new()
		b.text = "×1" if count == 1 else ("×10" if count == 10 else "tout")
		b.add_theme_font_size_override("font_size", 11)
		hud._apply_button_styles(b, false)
		var c_ref := c
		var s_ref: ItemStack = s
		var buy_ref := is_buy
		b.pressed.connect(func():
			if buy_ref:
				Game.buy_from_caravan(c_ref, s_ref.id, n_ref)
			else:
				Game.sell_to_caravan(c_ref, s_ref.id, n_ref)
			_rebuild_trade_panel())
		hb.add_child(b)
	row.add_child(hb)
	return row

# ---------------------------------------------------------------- inspection (bas-gauche)
