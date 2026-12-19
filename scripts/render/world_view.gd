class_name WorldView
extends Node2D
## Rendu HD du monde : terrain fondu par shader GPU (eau animée, rivages doux),
## bâtiments auto-raccordés, plantes HD animées par le vent, feux, braises, zones, désignations.

const TILE_F := float(Defs.TILE)
const Z_BASE := 100
const Z_OVERLAY_DESIG := 3100
const Z_OVERLAY_ITEMS := 3110
const Z_OVERLAY_POWER := 3120
const Z_OVERLAY_TOOL := 3130
const Z_OVERLAY_TRACER := 3200
const Z_OVERLAY_EXPLOSION := 3210
const Z_OVERLAY_FX := 3220
const Z_OVERLAY_SMOKE := 3230
const Z_OVERLAY_FLOAT := 3500

static func z_for_row(row_y: int, sub: int = 0) -> int:
	return Z_BASE + clampi(row_y, 0, 190) * 16 + sub

static func z_for_pos_y(pos_y: float, sub: int = 2) -> int:
	return Z_BASE + clampi(roundi(pos_y * TILE_F) + sub, 0, 3040)

var terrain_sprite: Sprite2D
var terrain_img: Image
var terrain_tex: ImageTexture
var terrain_mat: ShaderMaterial
var tree_sway_mat: ShaderMaterial

var tile_sprites := {}           # tile_idx -> Array[Sprite2D]
var seasonal_sprites := {}          # tile_idx -> [Sprite2D, def_id, variante] : arbres caducs (feuillage saisonnier)
var _plant_season := -1          # saison dont les textures sont affichées
var _pregen_sig := ""            # signature de la dernière pré-génération terminée
var _seasonal_kinds := {}        # "def|variante" -> [def_id, variante] : textures à pré-générer
var last_season_refresh_ms := 0.0   # durée du dernier rafraîchissement saisonnier (mesure)
var fires := {}                  # tile_idx -> {"flame": Sprite2D, "light": PointLight2D, "pos": Vector2}
var vapors := {}                 # tile_idx -> Sprite2D (panaches de geyser, vague 12)
# Braises : tableaux parallèles (bien plus rapides que des Dictionary par particule)
var _e_pos := PackedVector2Array()
var _e_vel := PackedVector2Array()
var _e_age := PackedFloat32Array()
var _e_life := PackedFloat32Array()
var lamp_lights := {}            # tile_idx -> PointLight2D (lampes branchées, vague 5)
var show_power := false          # aperçu du réseau électrique (touche P)

var zones_layer: Overlay
var desig_layer: Overlay
var items_layer: Overlay
var fx_layer: Overlay
var power_layer: Overlay
var smoke_layer: Overlay
var tool_layer: Overlay
var vignette_layer: CanvasLayer
var labels_layer: CanvasLayer
var labels_ctrl: LabelsOverlay
var weather_layer: CanvasLayer
var weather_fx: WeatherFX
var _lights_on := true            # option dynamic_lights (PointLight2D visibles)
var _sway_on := true              # option plant_sway
var _embers_on := true            # option fire_embers

var tool := {}                   # outil courant (mis par le HUD)
var drag_start := Vector2i(-1, -1)
# Suivi de redessin (perf) : on ne redessine que lorsque quelque chose change
var _last_periodic_tick := -1       # dernier tick ayant déclenché le redraw périodique
var _tool_was_drawn := false        # tool_layer contient un dessin à effacer
var _fx_was_drawn := false          # fx_layer contient un dessin à effacer
var _lbl_sig: Array = []            # signature des étiquettes (caméra, tick, options…)
var _lbl_sel: Variant = null
var _stack_cache: Array = []        # [[idx, total], …] piles à étiqueter
var _stack_cache_tick := -999999
var _tw_cache := {}                 # (quantité, taille) -> largeur du texte des piles
var _vis := Rect2()                 # zone monde visible par la caméra (px), recalculée à chaque frame
# Zone dessinée par calque d'overlay (0 zones, 1 désignations, 3 objets) : seuls les
# éléments de cette zone (écran + marge) sont dessinés ; taille nulle = pas de culling.
var _cull: Array[Rect2] = [Rect2(), Rect2(), Rect2(), Rect2()]
var _ring_tex: Texture2D = null
var _ember_tex: Texture2D = null    # disque lissé des braises (draw_circle est coûteux)
var _last_lamp_tick := -1             # dernier tick ayant resynchronisé les halos de lampes
var _last_elec_n := -1
const CULL_MARGIN := 0.35           # marge de redessin autour de l'écran (fraction de la taille visible)

## Instrumentation (banc --bench-render) : microsecondes cumulées par fonction.
var prof_enabled := false
var prof_us := {}
var prof_calls := {}

func _prof(key: String, t0: int) -> void:
	prof_us[key] = int(prof_us.get(key, 0)) + Time.get_ticks_usec() - t0
	prof_calls[key] = int(prof_calls.get(key, 0)) + 1

const TERRAIN_SHADER := """
shader_type canvas_item;

uniform sampler2D terrain_data : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(150.0, 150.0);
uniform int biome_id = 0;
uniform float snow = 0.0;   // couverture de neige au sol (0..1), saisonnière

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 3; i++) {
		v += a * noise2(p);
		p *= 2.07;
		a *= 0.5;
	}
	return v;
}

int read_terrain(vec2 cell) {
	vec2 uv = (clamp(cell, vec2(0.0), map_size - vec2(1.0)) + vec2(0.5)) / map_size;
	float r = texture(terrain_data, uv).r;
	return int(floor(r * 255.0 / 40.0 + 0.5));
}

vec3 snow_over(vec3 c, float amt, float n1, float n2, vec2 wp) {
	if (amt <= 0.001) {
		return c;
	}
	float patch = smoothstep(0.30, 0.62, n1 * 0.6 + n2 * 0.5 + (noise2(wp * 5.0) - 0.5) * 0.2);
	float k = clamp(amt * (0.35 + patch * 0.9), 0.0, 1.0);
	vec3 sn = vec3(0.90, 0.93, 0.97) - vec3(0.05, 0.03, 0.0) * n2;
	return mix(c, sn, k);
}

vec3 biome_color(int id, vec2 wp, float n1, float n2, float time) {
	vec3 c;
	if (id == 0) {
		// Terre : humus et plaques d'herbe, détails propres à chaque biome
		vec3 base = vec3(0.42, 0.34, 0.23);
		vec3 moss = vec3(0.35, 0.42, 0.21);
		vec3 dark = vec3(0.34, 0.27, 0.18);
		float moss_k = 0.52;
		if (biome_id == 1) { // désert
			base = vec3(0.56, 0.45, 0.30);
			moss = vec3(0.49, 0.42, 0.26);
			dark = vec3(0.46, 0.36, 0.23);
		} else if (biome_id == 2) { // brousse aride
			base = vec3(0.48, 0.39, 0.25);
			moss = vec3(0.43, 0.42, 0.23);
			dark = vec3(0.39, 0.31, 0.19);
		} else if (biome_id == 3) { // jungle
			base = vec3(0.36, 0.34, 0.21);
			moss = vec3(0.28, 0.43, 0.19);
			dark = vec3(0.28, 0.24, 0.15);
		} else if (biome_id == 4) { // toundra
			base = vec3(0.40, 0.39, 0.34);
			moss = vec3(0.46, 0.50, 0.43);
			dark = vec3(0.32, 0.31, 0.28);
		} else if (biome_id == 5) { // taïga : litière d'aiguilles et mousse
			base = vec3(0.33, 0.29, 0.21);
			moss = vec3(0.24, 0.35, 0.22);
			dark = vec3(0.23, 0.20, 0.15);
			moss_k = 0.6;
		} else if (biome_id == 6) { // marécage : vase verdâtre
			base = vec3(0.31, 0.31, 0.19);
			moss = vec3(0.22, 0.34, 0.19);
			dark = vec3(0.20, 0.21, 0.12);
			moss_k = 0.72;
		} else if (biome_id == 7) { // savane : herbe dorée
			base = vec3(0.56, 0.46, 0.25);
			moss = vec3(0.68, 0.60, 0.31);
			dark = vec3(0.45, 0.34, 0.18);
			moss_k = 0.66;
		} else if (biome_id == 8) { // glacier : neige tassée
			base = vec3(0.78, 0.84, 0.90);
			moss = vec3(0.90, 0.94, 0.98);
			dark = vec3(0.60, 0.69, 0.79);
			moss_k = 0.6;
		}
		c = mix(base, dark, smoothstep(0.34, 0.76, n1));
		float meadow = smoothstep(0.46, 0.78, n2);
		c = mix(c, moss, meadow * moss_k);
		float tuft = (noise2(wp * 15.0) - 0.5) * 0.055;
		float micro = (noise2(wp * 32.0) - 0.5) * 0.025;
		c += vec3(tuft + micro);
		// détails : cailloux, fissures, fleurs, aiguilles
		float pb = noise2(wp * 21.0 + vec2(4.0, 9.0));
		if (biome_id == 1 || biome_id == 2 || biome_id == 4 || biome_id == 7) {
			float peb = smoothstep(0.84, 0.90, pb);
			c = mix(c, base * (pb > 0.88 ? 1.22 : 0.7), peb * 0.55);
		}
		if (biome_id == 1 || biome_id == 2 || biome_id == 7) {
			float crack = 1.0 - smoothstep(0.0, 0.018, abs(noise2(wp * 5.5 + vec2(n1 * 2.0, 3.0)) - 0.5));
			c = mix(c, dark * 0.62, crack * (biome_id == 7 ? 0.28 : 0.5));
		}
		if (biome_id == 0 || biome_id == 3 || biome_id == 7) {
			float fl = noise2(wp * 27.0 + vec2(8.0, 1.0));
			float fk = smoothstep(0.935, 0.965, fl) * meadow;
			vec3 fc = hash21(floor(wp * 27.0)) > 0.5 ? vec3(0.93, 0.88, 0.45) : vec3(0.88, 0.62, 0.78);
			if (biome_id == 7) { fc = vec3(0.92, 0.84, 0.50); }
			c = mix(c, fc, fk * 0.7);
		}
		if (biome_id == 5 || biome_id == 6) {
			float nd = smoothstep(0.80, 0.86, noise2(wp * 40.0 + vec2(1.0, 6.0)));
			c = mix(c, dark * 0.72, nd * 0.5);
		}
		if (biome_id == 8) {
			float sp = smoothstep(0.88, 0.97, noise2(wp * 26.0));
			c = mix(c, vec3(1.0), sp * 0.55);
			float rid = sin(wp.x * 2.6 - wp.y * 1.4 + n1 * 5.0) * 0.5 + 0.5;
			c = mix(c, dark, smoothstep(0.78, 1.0, rid) * 0.22);
		}
	} else if (id == 1) {
		// Terre riche : limon sombre fertile
		vec3 base = vec3(0.28, 0.21, 0.13);
		vec3 rich = vec3(0.21, 0.16, 0.10);
		if (biome_id == 8) {
			base = vec3(0.50, 0.58, 0.66);
			rich = vec3(0.40, 0.50, 0.60);
		}
		c = mix(base, rich, smoothstep(0.3, 0.75, n1));
		float grain = (noise2(wp * 18.0) - 0.5) * 0.05;
		c += vec3(grain);
	} else if (id == 2) {
		// Sable : dunes douces (rides, éclats)
		vec3 base = vec3(0.79, 0.71, 0.51);
		vec3 light = vec3(0.87, 0.80, 0.59);
		float rip_f = 3.8;
		if (biome_id == 1) { base = vec3(0.85, 0.68, 0.40); light = vec3(0.93, 0.80, 0.53); rip_f = 5.0; }
		else if (biome_id == 7) { base = vec3(0.77, 0.67, 0.45); light = vec3(0.85, 0.76, 0.54); }
		else if (biome_id == 6) { base = vec3(0.47, 0.43, 0.30); light = vec3(0.56, 0.52, 0.37); rip_f = 2.2; }
		else if (biome_id == 5 || biome_id == 4) { base = vec3(0.64, 0.62, 0.52); light = vec3(0.74, 0.72, 0.61); }
		else if (biome_id == 8) { base = vec3(0.78, 0.87, 0.94); light = vec3(0.92, 0.96, 0.99); rip_f = 2.4; }
		float ripple = sin(wp.x * rip_f + wp.y * (rip_f * 0.58) + n1 * 4.5) * 0.5 + 0.5;
		c = mix(base, light, ripple * 0.42 + n2 * 0.24);
		float glint = smoothstep(0.92, 0.99, noise2(wp * 18.0)) * 0.07;
		c += vec3(glint);
		if (biome_id == 6) {
			c = mix(c, vec3(0.30, 0.34, 0.20), smoothstep(0.55, 0.8, n2) * 0.45);
		}
	} else if (id == 3) {
		// Gravier : cailloux nets et éclats de roche
		vec3 base = vec3(0.50, 0.47, 0.42);
		if (biome_id == 1 || biome_id == 2 || biome_id == 7) { base = vec3(0.58, 0.47, 0.35); }
		else if (biome_id == 8) { base = vec3(0.62, 0.67, 0.72); }
		else if (biome_id == 6) { base = vec3(0.38, 0.38, 0.33); }
		float cell = abs(noise2(wp * 11.5) - 0.5) * 2.0;
		float peb = noise2(wp * 24.0);
		c = mix(base * 0.82, base * 1.18, smoothstep(0.20, 0.65, cell));
		c += vec3((peb - 0.5) * 0.11);
		if (biome_id == 5 || biome_id == 6 || biome_id == 3) {
			c = mix(c, vec3(0.27, 0.36, 0.22), smoothstep(0.55, 0.78, n2) * 0.45);   // mousse sur les pierres
		}
	} else if (id == 4) {
		// Marais : tourbe olive et flaques sombres
		vec3 peat = vec3(0.29, 0.33, 0.20);
		vec3 puddle = vec3(0.17, 0.25, 0.33);
		if (biome_id == 6) { peat = vec3(0.21, 0.30, 0.15); puddle = vec3(0.13, 0.24, 0.21); }
		else if (biome_id == 8) { peat = vec3(0.64, 0.72, 0.78); puddle = vec3(0.40, 0.56, 0.68); }
		else if (biome_id == 4 || biome_id == 5) { peat = vec3(0.30, 0.34, 0.27); puddle = vec3(0.19, 0.28, 0.34); }
		float pool = smoothstep(0.55, 0.71, n1);
		float shimmer = sin(wp.x * 5.0 + time * 1.4) * 0.015 * pool;
		c = mix(peat, puddle, pool) + vec3(shimmer);
		if (biome_id == 6) {
			float reed = smoothstep(0.78, 0.86, noise2(vec2(wp.x * 30.0, wp.y * 6.0)));
			c = mix(c, vec3(0.38, 0.45, 0.22), reed * (1.0 - pool) * 0.6);
		}
	} else {
		// Eau : profondeur, caustiques animées
		vec3 deep = vec3(0.14, 0.27, 0.41);
		vec3 mid = vec3(0.21, 0.38, 0.54);
		if (biome_id == 6) { deep = vec3(0.12, 0.24, 0.21); mid = vec3(0.21, 0.36, 0.29); }
		else if (biome_id == 8) { deep = vec3(0.28, 0.46, 0.62); mid = vec3(0.50, 0.70, 0.82); }
		else if (biome_id == 7 || biome_id == 1) { deep = vec3(0.16, 0.30, 0.42); mid = vec3(0.26, 0.44, 0.56); }
		float wv1 = fbm(wp * 1.3 + vec2(time * 0.22, -time * 0.14));
		float wv2 = fbm(wp * 2.1 - vec2(time * 0.16, time * 0.20));
		float wave = wv1 * 0.55 + wv2 * 0.45;
		if (biome_id == 8) { wave = wave * 0.35 + 0.30; }   // glace : presque immobile
		c = mix(deep, mid, smoothstep(0.3, 0.72, wave));
		float sparkle = smoothstep(0.74, 0.88, wave) * 0.13;
		c += vec3(sparkle * 0.7, sparkle * 0.9, sparkle);
		if (biome_id == 6) {
			float alg = smoothstep(0.58, 0.74, fbm(wp * 0.9 + vec2(5.0, 2.0)));
			c = mix(c, vec3(0.25, 0.40, 0.17), alg * 0.55);
		} else if (biome_id == 8) {
			float cr = 1.0 - smoothstep(0.0, 0.03, abs(noise2(wp * 3.1) - 0.5));
			c = mix(c, vec3(0.86, 0.94, 0.98), cr * 0.55);
		}
		return c;
	}
	return snow_over(c, snow, n1, n2, wp);
}

void fragment() {
	vec2 tp = UV * map_size;
	// Déformation organique des frontières entre tuiles
	vec2 warp = vec2(fbm(tp * 0.85 + vec2(3.1, 7.4)), fbm(tp * 0.85 + vec2(11.7, 2.3))) - 0.5;
	vec2 wtp = tp + warp * 0.62;

	vec2 fp = wtp - vec2(0.5);
	vec2 i0 = floor(fp);
	vec2 f = fract(fp);
	vec2 u = f * f * (3.0 - 2.0 * f);
	// Frontières granuleuses : le seuil d'une case à l'autre est bruité puis affûté
	vec2 jit = vec2(noise2(tp * 4.7), noise2(tp * 4.7 + vec2(9.0, 3.0))) - 0.5;
	u = smoothstep(vec2(0.16), vec2(0.84), clamp(u + jit * 0.36, 0.0, 1.0));

	int id00 = read_terrain(i0);
	int id10 = read_terrain(i0 + vec2(1.0, 0.0));
	int id01 = read_terrain(i0 + vec2(0.0, 1.0));
	int id11 = read_terrain(i0 + vec2(1.0, 1.0));

	float n1 = fbm(tp * 0.55);
	float n2 = fbm(tp * 1.7 + vec2(19.2, 5.1));

	vec3 c00 = biome_color(id00, tp, n1, n2, TIME);
	vec3 c10 = biome_color(id10, tp, n1, n2, TIME);
	vec3 c01 = biome_color(id01, tp, n1, n2, TIME);
	vec3 c11 = biome_color(id11, tp, n1, n2, TIME);

	vec3 col = mix(mix(c00, c10, u.x), mix(c01, c11, u.x), u.y);

	// Rivages lissés et écume animée au bord de l'eau
	float w00 = id00 == 5 ? 1.0 : 0.0;
	float w10 = id10 == 5 ? 1.0 : 0.0;
	float w01 = id01 == 5 ? 1.0 : 0.0;
	float w11 = id11 == 5 ? 1.0 : 0.0;
	float water_w = mix(mix(w00, w10, u.x), mix(w01, w11, u.x), u.y);

	if (water_w > 0.02 && water_w < 0.98) {
		float shallow = smoothstep(0.95, 0.45, water_w) * step(0.45, water_w);
		col = mix(col, vec3(0.34, 0.56, 0.66), shallow * 0.42);
		float wet_bank = smoothstep(0.05, 0.46, water_w) * (1.0 - step(0.47, water_w));
		col = mix(col, col * 0.76, wet_bank * 0.65);
		float pulse = sin(TIME * 2.2 + n2 * 6.0) * 0.04;
		float foam = exp(-pow((water_w - (0.49 + pulse)) / 0.065, 2.0));
		col = mix(col, vec3(0.84, 0.91, 0.95), foam * 0.55);
	}

	// Variation macro très subtile sur l'ensemble de la carte pour éviter toute répétition
	float macro = fbm(tp * 0.12);
	col *= 0.94 + macro * 0.12;

	COLOR = vec4(col, 1.0);
}
"""

const SWAY_SHADER := """
shader_type canvas_item;
uniform float strength = 1.0;   // 0 = feuillage immobile (option plant_sway)

void vertex() {
	vec2 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	float phase = world_origin.x * 0.09 + world_origin.y * 0.07;
	float sway = (sin(TIME * 1.65 + phase) * 2.4 + cos(TIME * 2.9 + phase * 1.7) * 0.8) * strength;
	float h = clamp((0.88 - UV.y) / 0.88, 0.0, 1.0);
	VERTEX.x += sway * pow(h, 1.35);
}
"""

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var sh := Shader.new()
	sh.code = TERRAIN_SHADER
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = sh

	var sway_sh := Shader.new()
	sway_sh.code = SWAY_SHADER
	tree_sway_mat = ShaderMaterial.new()
	tree_sway_mat.shader = sway_sh
	_sway_on = bool(GameOptions.get_value("plant_sway"))
	tree_sway_mat.set_shader_parameter("strength", 1.0 if _sway_on else 0.0)
	_lights_on = bool(GameOptions.get_value("dynamic_lights"))
	_embers_on = bool(GameOptions.get_value("fire_embers"))

	zones_layer = Overlay.new()
	zones_layer.mode = 0
	zones_layer.view = self
	zones_layer.z_index = 2
	add_child(zones_layer)

	desig_layer = Overlay.new()
	desig_layer.mode = 1
	desig_layer.view = self
	desig_layer.z_index = Z_OVERLAY_DESIG
	add_child(desig_layer)

	items_layer = Overlay.new()
	items_layer.mode = 3
	items_layer.view = self
	items_layer.z_index = Z_OVERLAY_ITEMS
	add_child(items_layer)

	fx_layer = Overlay.new()
	fx_layer.mode = 2
	fx_layer.view = self
	fx_layer.z_index = Z_OVERLAY_FX
	add_child(fx_layer)

	power_layer = Overlay.new()
	power_layer.mode = 4
	power_layer.view = self
	power_layer.z_index = Z_OVERLAY_POWER
	power_layer.visible = false
	add_child(power_layer)

	smoke_layer = Overlay.new()
	smoke_layer.mode = 5
	smoke_layer.view = self
	smoke_layer.z_index = Z_OVERLAY_SMOKE
	add_child(smoke_layer)

	tool_layer = Overlay.new()
	tool_layer.mode = 6
	tool_layer.view = self
	tool_layer.z_index = Z_OVERLAY_TOOL
	add_child(tool_layer)

	_build_vignette()
	_build_labels_layer()
	_build_weather_layer()
	Game.world_changed.connect(_rebuild_all)

func _build_weather_layer() -> void:
	## Particules et teintes de météo (vague 4) — rendu écran, hors simulation.
	weather_layer = CanvasLayer.new()
	weather_layer.layer = 4
	weather_fx = WeatherFX.new()
	weather_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	weather_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weather_layer.add_child(weather_fx)
	add_child(weather_layer)

func _build_labels_layer() -> void:
	labels_layer = CanvasLayer.new()
	labels_layer.layer = 6
	labels_ctrl = LabelsOverlay.new()
	labels_ctrl.view = self
	labels_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	labels_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels_layer.add_child(labels_ctrl)
	add_child(labels_layer)

func _build_vignette() -> void:
	vignette_layer = CanvasLayer.new()
	vignette_layer.layer = 5
	var vrect := TextureRect.new()
	vrect.texture = TexGen.vignette()
	vrect.anchor_right = 1.0
	vrect.anchor_bottom = 1.0
	vrect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vrect.stretch_mode = TextureRect.STRETCH_SCALE
	vrect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_layer.add_child(vrect)
	add_child(vignette_layer)

func _rebuild_all() -> void:
	if Game.world == null:
		return
	tile_sprites.clear()
	seasonal_sprites.clear()
	_seasonal_kinds.clear()
	_pregen_sig = ""
	fires.clear()
	vapors.clear()
	lamp_lights.clear()
	_e_pos.clear()
	_e_vel.clear()
	_e_age.clear()
	_e_life.clear()
	for c in get_children():
		if c is Sprite2D or c is PointLight2D:
			c.queue_free()
	var w := Game.world
	terrain_img = Image.create(w.w, w.h, false, Image.FORMAT_RGBA8)
	for y in w.h:
		for x in w.w:
			var t: int = w.terrain[w.idx(x, y)]
			terrain_img.set_pixel(x, y, Color8(t * 40, 0, 0, 255))
	terrain_tex = ImageTexture.create_from_image(terrain_img)
	terrain_mat.set_shader_parameter("terrain_data", terrain_tex)
	terrain_mat.set_shader_parameter("map_size", Vector2(w.w, w.h))
	var b_idx: int = int(Defs.BIOMES.get(Game.biome, {}).get("shader", 0))
	terrain_mat.set_shader_parameter("biome_id", b_idx)
	FloraArt.ground_style = b_idx   # herbes/fleurs du sol propres au biome
	FloraArtExt.cold_winter = float(Defs.BIOMES.get(Game.biome, {}).get("temp", [10.0, 20.0, 10.0, 0.0])[3]) <= 1.0
	_plant_season = Game.season()
	_snow_cover = -1.0
	_update_snow_cover()

	terrain_sprite = Sprite2D.new()
	terrain_sprite.centered = false
	terrain_sprite.texture = terrain_tex
	terrain_sprite.scale = Vector2(TILE_F, TILE_F)
	terrain_sprite.material = terrain_mat
	terrain_sprite.z_index = 0
	add_child(terrain_sprite)

	_cull = [Rect2(), Rect2(), Rect2(), Rect2()]
	_last_lamp_tick = -1
	for i in w.w * w.h:
		w.dirty[i] = true
	w.dirty_terrain.clear()
	zones_layer.queue_redraw()
	desig_layer.queue_redraw()
	items_layer.queue_redraw()

func _process(d: float) -> void:
	var t0 := Time.get_ticks_usec() if prof_enabled else 0
	_process_body(d)
	if prof_enabled:
		_prof("_process", t0)

var _snow_cover := -1.0              # couverture de neige affichée (lissée)

func _snow_target() -> float:
	## Neige au sol : l'hiver des biomes froids, fonte progressive au printemps.
	var temps: Array = Defs.BIOMES.get(Game.biome, {}).get("temp", [10.0, 20.0, 10.0, 0.0])
	var winter: float = temps[3]
	if winter > 1.0:
		return 0.0
	var depth := clampf((1.0 - winter) / 14.0, 0.35, 1.0)   # plus c'est froid, plus c'est blanc
	match Game.season():
		3: return 0.85 * depth
		2: return 0.15 * depth if winter < -8.0 else 0.0
		0: return 0.3 * depth if winter < -8.0 else 0.0
	return 0.0

## Feuillage saisonnier : change la texture des arbres caducs déjà posés (une seule fois par
## saison, sans aucune génération d'image : la saison suivante est pré-générée en tâche de fond).
func _refresh_seasonal_plants(season: int) -> void:
	var t0 := Time.get_ticks_usec()
	_plant_season = season
	for idx in seasonal_sprites.keys():
		var e: Array = seasonal_sprites[idx]
		var s: Sprite2D = e[0]
		if not is_instance_valid(s):
			seasonal_sprites.erase(idx)
			continue
		s.texture = TexGen.plant(e[1], 4, e[2], season)
	last_season_refresh_ms = float(Time.get_ticks_usec() - t0) / 1000.0

## Pré-génère (budget ~2 ms par frame) les textures de la saison suivante pour les essences
## présentes sur la carte, afin que le changement de saison ne provoque aucun à-coup.
func _pregen_next_season() -> void:
	var sig := "%d:%d" % [_plant_season, _seasonal_kinds.size()]
	if sig == _pregen_sig:
		return
	var nxt := (_plant_season + 1) % 4
	var t0 := Time.get_ticks_usec()
	for k in _seasonal_kinds:
		var e: Array = _seasonal_kinds[k]
		if TexGen.plant_cached(e[0], 4, e[1], nxt):
			continue
		TexGen.plant(e[0], 4, e[1], nxt)
		if Time.get_ticks_usec() - t0 > 2000:
			return
	_pregen_sig = sig

func _update_snow_cover(d := 0.0) -> void:
	var tgt := _snow_target()
	if _snow_cover < 0.0 or d <= 0.0:
		_snow_cover = tgt
	else:
		_snow_cover = move_toward(_snow_cover, tgt, d * 0.05)
	terrain_mat.set_shader_parameter("snow", _snow_cover)

## Réglages graphiques (GameOptions) lus par le rendu : lumières dynamiques,
## balancement des plantes et braises. Appliqués au changement seulement.
func _sync_graphics_options() -> void:
	var lights := bool(GameOptions.get_value("dynamic_lights"))
	if lights != _lights_on:
		_lights_on = lights
		for idx in fires:
			var fl = fires[idx].get("light")
			if is_instance_valid(fl):
				fl.visible = lights
		for idx in lamp_lights:
			if is_instance_valid(lamp_lights[idx]):
				lamp_lights[idx].visible = lights
	var sway := bool(GameOptions.get_value("plant_sway"))
	if sway != _sway_on and tree_sway_mat != null:
		_sway_on = sway
		tree_sway_mat.set_shader_parameter("strength", 1.0 if sway else 0.0)
	_embers_on = bool(GameOptions.get_value("fire_embers"))

func _process_body(d: float) -> void:
	if vignette_layer != null:
		vignette_layer.visible = Game.show_vignette
	_sync_graphics_options()
	if Game.world == null:
		return
	if terrain_mat != null and absf(_snow_cover - _snow_target()) > 0.001:
		_update_snow_cover(d)
	if Game.season() != _plant_season:
		_refresh_seasonal_plants(Game.season())
	else:
		_pregen_next_season()
	var w := Game.world
	# Mise à jour incrémentale de la carte de terrain
	if not w.dirty_terrain.is_empty() and terrain_img != null:
		for idx in w.dirty_terrain.keys():
			var x: int = idx % w.w
			var y: int = w.xy(idx).y
			var t: int = w.terrain[idx]
			terrain_img.set_pixel(x, y, Color8(t * 40, 0, 0, 255))
		terrain_tex.update(terrain_img)
		w.dirty_terrain.clear()

	# Synchronisation des tuiles (budget par frame)
	var budget := 6000 if w.dirty.size() > 10000 else 500
	var done_tiles := []
	for idx in w.dirty.keys():
		if budget <= 0:
			break
		w.dirty.erase(idx)
		done_tiles.append(idx)
		budget -= 1
	for idx in done_tiles:
		var ts := Time.get_ticks_usec() if prof_enabled else 0
		_sync_tile(idx)
		if prof_enabled:
			_prof("_sync_tile", ts)

	# Zone visible (px monde) : sert au culling des calques et des animations
	var vp0 := get_viewport()
	if vp0 != null:
		_vis = vp0.get_canvas_transform().affine_inverse() * vp0.get_visible_rect()

	# Couches & lumières
	var periodic := Game.tick % 15 == 0 and Game.tick != _last_periodic_tick
	if periodic:
		_last_periodic_tick = Game.tick
	# zones / désignations / objets : redessinés sur changement, périodiquement, ou
	# quand l'écran sort de la zone déjà dessinée (caméra déplacée / dézoomée)
	if w.zones_dirty or periodic or not _cull[0].encloses(_vis):
		w.zones_dirty = false
		_cull[0] = _cull_rect()
		zones_layer.queue_redraw()
	if w.desig_dirty or periodic or not _cull[1].encloses(_vis):
		w.desig_dirty = false
		_cull[1] = _cull_rect()
		desig_layer.queue_redraw()
	if periodic or not _cull[3].encloses(_vis):
		_cull[3] = _cull_rect()
		items_layer.queue_redraw()
	if periodic:
		if show_power and power_layer != null:
			power_layer.queue_redraw()
		if smoke_layer != null and (not Game.smoke_zones.is_empty() or Game.smoke_dirty):
			smoke_layer.queue_redraw()
			Game.smoke_dirty = false

	var darkness := 1.0 - day_factor()
	if Game.tick % 30 == 0 and (Game.tick != _last_lamp_tick or w.bcat("elec").size() != _last_elec_n):
		_last_lamp_tick = Game.tick
		_last_elec_n = w.bcat("elec").size()
		var tl := Time.get_ticks_usec() if prof_enabled else 0
		_sync_lamp_lights(darkness)
		if prof_enabled:
			_prof("_sync_lamp_lights", tl)
	var t_sec := Time.get_ticks_msec() * 0.001
	var fi := floori(float(Game.tick) / 5.0) % 8
	# feux : animation seulement près de l'écran (rayon des halos <= 384 px)
	var near := _vis.grow(420.0)
	var ember_zone := _vis.grow(32.0)
	for idx in fires:
		var f: Dictionary = fires[idx]
		var fpos: Vector2 = f.pos
		var spawn := _embers_on and Game.speed > 0 and randf() < 0.16
		if not near.has_point(fpos):
			continue
		if f.get("fi", -1) != fi:
			f["fi"] = fi
			f.flame.texture = TexGen.flame_frame(fi)
		var flicker := 0.90 + sin(t_sec * 11.0 + float(idx)) * 0.07 + cos(t_sec * 17.0) * 0.04
		f.light.energy = (0.35 + darkness * 1.25) * flicker
		if spawn and ember_zone.has_point(fpos):
			_e_pos.append(fpos + Vector2(randf_range(-3.0, 3.0), -4.0))
			_e_vel.append(Vector2(randf_range(-4.0, 4.0), randf_range(-16.0, -9.0)))
			_e_age.append(0.0)
			_e_life.append(randf_range(0.55, 1.05))

	# Panaches des geysers (vague 12) : léger flottement et pulsation
	for idx in vapors:
		var vs: Sprite2D = vapors[idx]
		if not near.has_point(vs.position):
			continue
		var ph := t_sec * 1.4 + float(idx) * 0.7
		vs.offset = Vector2(sin(ph * 0.6) * 1.5, sin(ph) * 2.2 - 1.0)
		vs.modulate.a = 0.55 + 0.18 * sin(ph * 0.8)

	# Braises montantes des feux de camp
	var t5 := t_sec * 5.0
	for i in range(_e_pos.size() - 1, -1, -1):
		var age: float = _e_age[i] + d
		if age >= _e_life[i]:
			var last := _e_pos.size() - 1   # retrait par échange avec le dernier (déjà traité)
			_e_pos[i] = _e_pos[last]
			_e_vel[i] = _e_vel[last]
			_e_age[i] = _e_age[last]
			_e_life[i] = _e_life[last]
			_e_pos.resize(last)
			_e_vel.resize(last)
			_e_age.resize(last)
			_e_life.resize(last)
		else:
			_e_age[i] = age
			var vel := _e_vel[i]
			_e_pos[i] += vel * d
			vel.x += sin(t5 + float(i)) * 8.0 * d
			_e_vel[i] = vel
	# Effets : seulement si des braises existent (+ un dernier passage pour effacer)
	if not _e_pos.is_empty() or _fx_was_drawn:
		fx_layer.queue_redraw()
		_fx_was_drawn = not _e_pos.is_empty()
	# Outil : seulement si un outil est actif ou un glisser en cours (+ effacement)
	if tool_layer != null:
		var tool_on := not tool.is_empty() or drag_start != Vector2i(-1, -1)
		if tool_on or _tool_was_drawn:
			tool_layer.queue_redraw()
		_tool_was_drawn = tool_on
	# Étiquettes : seulement si caméra, tick, sélection ou options ont changé
	if labels_ctrl != null:
		var vp := get_viewport()
		var cam := vp.get_camera_2d() if vp != null else null
		var sig: Array = [
			cam.get_screen_center_position() if cam != null else Vector2.ZERO,
			cam.zoom if cam != null else Vector2.ONE,
			vp.get_visible_rect().size if vp != null else Vector2.ZERO,
			Game.tick, Game.show_names, Game.selected_pawns.size()]
		if sig != _lbl_sig or not is_same(Game.selected, _lbl_sel):
			_lbl_sig = sig
			_lbl_sel = Game.selected
			labels_ctrl.queue_redraw()

## Zone à dessiner pour un calque : écran visible + marge (hystérésis de redessin).
func _cull_rect() -> Rect2:
	return _vis.grow(maxf(_vis.size.x, _vis.size.y) * CULL_MARGIN)

## Le rectangle (px monde) touche-t-il la zone dessinée du calque `mode` ?
func _in_cull(mode: int, r: Rect2) -> bool:
	var c: Rect2 = _cull[mode]
	return c.size == Vector2.ZERO or c.intersects(r)

static func day_factor() -> float:
	## 1.0 = plein jour, 0.0 = nuit profonde.
	if Game.world == null:
		return 1.0
	# vague 14 : une éclipse assombrit la carte en plein jour
	if Game.events != null and Game.events.is_active("eclipse"):
		return 0.25
	var h := Game.hour()
	if h >= 7.0 and h <= 18.0:
		return 1.0
	if h > 18.0 and h < 21.0:
		return 1.0 - (h - 18.0) / 3.0
	if h >= 21.0 or h < 5.0:
		return 0.0
	return (h - 5.0) / 2.0

# ------------------------------------------------------------- sprites de tuile

func _wall_mask(w: GWorld, v: Vector2i, def_id: String) -> int:
	var is_rock := def_id == Defs.ROCK or def_id == Defs.ORE_STEEL
	var is_wall := def_id == Defs.B_WALL_WOOD or def_id == Defs.B_WALL_STONE
	var is_cable := def_id == Defs.B_CABLE
	var is_fence := def_id == Defs.B_FENCE
	if not is_rock and not is_wall and not is_cable and not is_fence:
		return 0
	var mask := 0
	var dirs := [[Vector2i(0, -1), 1], [Vector2i(1, 0), 2], [Vector2i(0, 1), 4], [Vector2i(-1, 0), 8]]
	for d in dirs:
		var nb: Building = w.building_at(v + d[0])
		if nb == null:
			continue
		if is_rock and (nb.def_id == Defs.ROCK or nb.def_id == Defs.ORE_STEEL):
			mask |= d[1]
		elif is_wall and (nb.def_id == Defs.B_WALL_WOOD or nb.def_id == Defs.B_WALL_STONE or nb.def_id == Defs.B_DOOR or nb.def_id == Defs.B_DOOR_AUTO):
			mask |= d[1]
		elif is_fence and (nb.def_id == Defs.B_FENCE or nb.def_id == Defs.B_FENCE_GATE or nb.def_id == Defs.B_WALL_WOOD or nb.def_id == Defs.B_WALL_STONE):
			mask |= d[1]
		elif is_cable and PowerGrid.is_elec(nb):
			mask |= d[1]
	return mask

func _sync_tile(idx: int) -> void:
	var w := Game.world
	var v := w.xy(idx)
	seasonal_sprites.erase(idx)
	if tile_sprites.has(idx):
		for s in tile_sprites[idx]:
			s.queue_free()
		tile_sprites.erase(idx)
	if fires.has(idx):
		fires[idx].flame.queue_free()
		fires[idx].light.queue_free()
		fires.erase(idx)
	if vapors.has(idx):
		vapors[idx].queue_free()
		vapors.erase(idx)
	var sprites: Array = []
	var px := Vector2(v.x * Defs.TILE, v.y * Defs.TILE)
	var center := px + Vector2(8, 8)

	# Sol construit (vague 11) : sous les ombres, plantes et bâtiments
	var fl: int = w.floor_at(v)
	if fl >= 0:
		var fs := Sprite2D.new()
		fs.centered = false
		fs.texture = TexGen.floor_hd(fl, absi(idx * 2654435761) % 4)
		fs.scale = Vector2(TILE_F / 48.0, TILE_F / 48.0)
		fs.position = px
		fs.z_index = 1
		add_child(fs)
		sprites.append(fs)

	# Plante
	var p: Plant = w.plants.get(idx)
	if p != null:
		var kind: String = p.def().kind
		var s := Sprite2D.new()
		s.centered = false
		var hsh := absi(idx * 2654435761) % 1024
		var stage := 4
		var variant := 0
		if kind == "crop":
			stage = clampi(int(p.growth * 4.0), 0, 4)
		elif kind == "grass" or kind == "tree":
			variant = hsh % 5
		else:
			variant = hsh % 3
		s.texture = TexGen.plant(p.def_id, stage, variant, _plant_season)
		if p.def_id in FloraArtExt.DECIDUOUS:
			seasonal_sprites[idx] = [s, p.def_id, variant]
			_seasonal_kinds[p.def_id + "|" + str(variant)] = [p.def_id, variant]
		var tw: float = s.texture.get_width()
		var th: float = s.texture.get_height()
		var ox := float((hsh % 5) - 2) * 0.7
		var oy := float((int(float(hsh) / 5.0) % 3) - 1) * 0.7
		var tint := 0.93 + float(int(float(hsh) / 7.0) % 5) * 0.025
		s.modulate = Color(tint, tint, tint)
		s.flip_h = (hsh % 3) == 0
		if kind == "grass":
			var sc := 0.34
			s.scale = Vector2(sc, sc)
			s.position = center + Vector2(-tw * sc / 2.0 + ox, -th * sc + 11.0 + oy)
			s.modulate.a = 0.88
			s.z_index = 5
		elif kind == "tree" or kind == "bush":
			var grow_sc := 0.55 + 0.45 * p.growth
			var base_sc := 0.36 if kind == "tree" else 0.34
			var sc := base_sc * grow_sc
			# Ombre douce au sol
			var sh := Sprite2D.new()
			sh.centered = false
			sh.texture = TexGen.shadow()
			sh.modulate = Color(1, 1, 1, 0.75)
			var sh_w := (22.0 if kind == "tree" else 16.0) * grow_sc
			var sh_h := (11.0 if kind == "tree" else 8.5) * grow_sc
			sh.scale = Vector2(sh_w / 48.0, sh_h / 32.0)
			sh.position = center + Vector2(-sh_w * 0.44 + ox + 1.5, (4.5 if kind == "tree" else 3.0) + oy - sh_h * 0.45)
			sh.z_index = 4
			add_child(sh)
			sprites.append(sh)

			s.scale = Vector2(sc, sc)
			if kind == "tree":
				# Ancrage du tronc (y=78/88) au cœur de sa tuile pour une superposition juste
				s.position = center + Vector2(-tw * sc / 2.0 + ox, -78.0 * sc + 5.0 + oy)
				s.z_index = z_for_row(v.y, 15)
				s.material = tree_sway_mat
			else:
				s.position = center + Vector2(-tw * sc / 2.0 + ox, -th * sc + 13.0 + oy)
				s.z_index = z_for_row(v.y, 4)
		else:
			var sc := 0.33
			s.scale = Vector2(sc, sc)
			s.position = center + Vector2(-tw * sc / 2.0 + ox * 0.4, -th * sc + 13.0 + oy * 0.4)
			s.z_index = z_for_row(v.y, 3 if stage >= 2 else 1)
			if kind == "crop" and stage >= 2:
				s.material = tree_sway_mat
		add_child(s)
		sprites.append(s)

	# Bâtiment
	var b: Building = w.buildings.get(idx)
	if b != null:
		var s := Sprite2D.new()
		s.centered = false
		var mask := _wall_mask(w, v, b.def_id)
		var b_var := absi(idx * 2654435761) % 4
		s.texture = TexGen.building(b.def_id, b.blueprint, mask, b_var)
		s.scale = Vector2(TILE_F / 48.0, TILE_F / 48.0)
		s.position = px
		var blocks := bool(b.def().get("blocks", false))
		if b.def_id == Defs.B_BRIDGE:
			s.z_index = 1
		elif b.def_id == Defs.B_CABLE or b.def_id.begins_with("ied_"):
			s.z_index = 3
		elif b.def_id == Defs.B_SHELF:
			s.z_index = z_for_row(v.y, 4)
		elif blocks:
			s.z_index = z_for_row(v.y, 13)
			if not b.blueprint and b.def_id in [Defs.ROCK, Defs.ORE_STEEL, Defs.B_WALL_WOOD, Defs.B_WALL_STONE] and (mask & 4) == 0:
				var csh := Sprite2D.new()
				csh.centered = false
				csh.texture = TexGen.cliff_shadow()
				csh.scale = Vector2(TILE_F / 48.0, 0.34)
				csh.position = px + Vector2(0.0, TILE_F - 1.5)
				csh.z_index = 4
				add_child(csh)
				sprites.append(csh)
		else:
			s.z_index = z_for_row(v.y, 2)
		if b.def().get("door", false) and b.locked:
			s.modulate = Color(1.0, 0.72, 0.48)
		add_child(s)
		sprites.append(s)
		if not b.blueprint and b.def().get("fire", false):
			var flame := Sprite2D.new()
			flame.centered = false
			flame.scale = Vector2(14.0 / 36.0, 18.0 / 48.0)
			flame.position = px + Vector2(1.0, -9.0)
			flame.z_index = z_for_row(v.y, 4)
			flame.texture = TexGen.flame_frame(0)
			add_child(flame)
			var light := PointLight2D.new()
			light.position = center
			light.texture = TexGen.light_glow()
			light.color = Color(1.0, 0.76, 0.44)
			light.energy = 0.35
			light.scale = Vector2(3.8, 3.8)
			light.visible = _lights_on
			add_child(light)
			fires[idx] = {"flame": flame, "light": light, "pos": center}

	# Geyser de vapeur (vague 12) : panache animé au-dessus de la bouche
	if w.geyser_at(v):
		var vs := Sprite2D.new()
		vs.centered = false
		vs.texture = TexGen.vapor()
		vs.scale = Vector2(0.6, 0.6)
		vs.position = center + Vector2(-14.0, -26.0)
		vs.z_index = z_for_row(v.y, 14)
		vs.modulate = Color(1, 1, 1, 0.75)
		add_child(vs)
		sprites.append(vs)
		vapors[idx] = vs

	# Filon profond révélé (vague 12) : pastille du minerai sur la roche
	var dp: Dictionary = w.deep.get(idx, {})
	if not dp.is_empty() and dp.get("revealed", false):
		var ds := Sprite2D.new()
		ds.centered = false
		ds.texture = TexGen.item(dp.id)
		ds.scale = Vector2(10.0 / 44.0, 10.0 / 44.0)
		ds.position = px + Vector2(3.0, 3.0)
		ds.z_index = z_for_row(v.y, 14)
		add_child(ds)
		sprites.append(ds)

	# Incendie (pyromanie) : grande flamme + lumière
	if w.fires.has(idx):
		var flame := Sprite2D.new()
		flame.centered = false
		flame.scale = Vector2(20.0 / 36.0, 26.0 / 48.0)
		flame.position = px + Vector2(-2.0, -8.0)
		flame.z_index = z_for_row(v.y, 5)
		flame.texture = TexGen.flame_frame(0)
		add_child(flame)
		var light := PointLight2D.new()
		light.position = center
		light.texture = TexGen.light_glow()
		light.color = Color(1.0, 0.62, 0.36)
		light.energy = 0.45
		light.scale = Vector2(6.0, 6.0)
		light.visible = _lights_on
		add_child(light)
		fires[idx] = {"flame": flame, "light": light, "pos": center}

	# Objets au sol (2 piles max) ou sur étagère (3 piles max au-dessus de l'étagère)
	var stacks: Array = w.items.get(idx, [])
	var on_shelf := b != null and not b.blueprint and b.def_id == Defs.B_SHELF
	var max_shown := 3 if on_shelf else 2
	var shown := 0
	for st in stacks:
		if shown >= max_shown:
			break
		var s := Sprite2D.new()
		s.centered = false
		s.texture = TexGen.item(st.id, st.quality)
		if on_shelf:
			var sc := 10.0 / 44.0
			s.scale = Vector2(sc, sc)
			s.position = px + Vector2(1.0 + shown * 4.2, 2.5 + (shown % 2) * 3.5)
			s.z_index = z_for_row(v.y, 5)
		else:
			var ish := Sprite2D.new()
			ish.centered = false
			ish.texture = TexGen.shadow()
			ish.scale = Vector2(12.0 / 48.0, 6.0 / 32.0)
			ish.position = px + Vector2(2.0 + shown * 1.8, 10.5 + shown * 1.2)
			ish.modulate = Color(1, 1, 1, 0.55)
			ish.z_index = 4
			add_child(ish)
			sprites.append(ish)
			var sc := 13.0 / 44.0
			s.scale = Vector2(sc, sc)
			s.position = px + Vector2(1.5 + shown * 1.8, 1.5 + shown * 1.2)
			s.z_index = z_for_row(v.y, 1)
		if st.is_perishable() and st.rot < Defs.TICKS_PER_DAY:
			s.modulate = Color(0.75, 0.88, 0.58)
		if st.forbidden:
			s.modulate = Color(0.95, 0.45, 0.45)   # vague 15 : interdit
		add_child(s)
		sprites.append(s)
		shown += 1

	# Saleté (vague 11) : sur le sol, sous les objets
	var flt: Dictionary = w.filth.get(idx, {})
	if not flt.is_empty():
		var fs2 := Sprite2D.new()
		fs2.centered = false
		fs2.texture = TexGen.filth(flt.type, absi(idx * 40503) % 3)
		fs2.scale = Vector2(TILE_F / 48.0, TILE_F / 48.0)
		fs2.position = px
		fs2.z_index = 3
		add_child(fs2)
		sprites.append(fs2)

	if not sprites.is_empty():
		tile_sprites[idx] = sprites

# ------------------------------------------------------------- dessin des couches

func _draw_zones(c: Node2D) -> void:
	var w := Game.world
	for r: Rect2i in w.stock_zones:
		var rect := Rect2(r.position * Defs.TILE, r.size * Defs.TILE)
		if not _in_cull(0, rect):
			continue
		c.draw_rect(rect, Color(0.95, 0.70, 0.25, 0.13))
		c.draw_rect(rect, Color(1.0, 0.76, 0.32, 0.75), false, 1.2)
		_draw_corners(c, rect, Color(1.0, 0.88, 0.50, 0.95), 4.0)
	for z: Dictionary in w.grow_zones:
		var rect := Rect2(z.rect.position * Defs.TILE, z.rect.size * Defs.TILE)
		if not _in_cull(0, rect):
			continue
		c.draw_rect(rect, Color(0.28, 0.78, 0.34, 0.14))
		# Sillons subtils dans la zone de culture (seulement ceux de la zone dessinée)
		var x0: int = z.rect.position.x
		var x1: int = z.rect.position.x + z.rect.size.x
		var cz: Rect2 = _cull[0]
		if cz.size != Vector2.ZERO:
			x0 = maxi(x0, floori(cz.position.x / float(Defs.TILE)) - 1)
			x1 = mini(x1, ceili(cz.end.x / float(Defs.TILE)) + 1)
		for x in range(x0, x1):
			var px := x * Defs.TILE + 8.0
			c.draw_line(Vector2(px, rect.position.y + 2), Vector2(px, rect.end.y - 2),
					Color(0.22, 0.16, 0.10, 0.22), 2.0)
		c.draw_rect(rect, Color(0.40, 0.88, 0.45, 0.72), false, 1.2)
		_draw_corners(c, rect, Color(0.65, 0.98, 0.65, 0.95), 4.0)
	for r: Rect2i in w.pen_zones:
		var rect := Rect2(r.position * Defs.TILE, r.size * Defs.TILE)
		if not _in_cull(0, rect):
			continue
		c.draw_rect(rect, Color(0.75, 0.56, 0.28, 0.11))
		c.draw_rect(rect, Color(0.88, 0.68, 0.34, 0.72), false, 1.2)
		_draw_corners(c, rect, Color(0.95, 0.80, 0.46, 0.95), 4.0)
	# zones autorisées (restrictions) du colon sélectionné ou en cours d'édition
	var rpawn: Pawn = tool.get("pawn", null) if tool.get("kind", "") == "zone_restrict" else (
		Game.selected as Pawn if Game.selected is Pawn else null)
	if rpawn != null and not rpawn.allowed_zones.is_empty():
		for r: Rect2i in rpawn.allowed_zones:
			var rect := Rect2(r.position * Defs.TILE, r.size * Defs.TILE)
			if not _in_cull(0, rect):
				continue
			c.draw_rect(rect, Color(0.32, 0.78, 0.95, 0.10))
			c.draw_rect(rect, Color(0.42, 0.84, 1.0, 0.75), false, 1.2)
			_draw_corners(c, rect, Color(0.65, 0.92, 1.0, 0.95), 4.0)

func _draw_corners(c: Node2D, r: Rect2, col: Color, lng: float) -> void:
	var l := minf(lng, minf(r.size.x, r.size.y) * 0.4)
	c.draw_line(r.position, r.position + Vector2(l, 0), col, 1.6)
	c.draw_line(r.position, r.position + Vector2(0, l), col, 1.6)
	c.draw_line(Vector2(r.end.x, r.position.y), Vector2(r.end.x - l, r.position.y), col, 1.6)
	c.draw_line(Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + l), col, 1.6)
	c.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.position.x + l, r.end.y), col, 1.6)
	c.draw_line(Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.end.y - l), col, 1.6)
	c.draw_line(r.end, r.end - Vector2(l, 0), col, 1.6)
	c.draw_line(r.end, r.end - Vector2(0, l), col, 1.6)

func _draw_desig(c: Node2D) -> void:
	var w := Game.world
	for idx in w.designations.get("chop", {}):
		_draw_desig_badge(c, idx, "chop", Color(0.95, 0.78, 0.25))
	for idx in w.designations.get("harvest", {}):
		_draw_desig_badge(c, idx, "harvest", Color(0.45, 0.95, 0.52))
	for idx in w.designations.get("mine", {}):
		_draw_desig_badge(c, idx, "mine", Color(0.55, 0.78, 1.0))
	for idx in w.designations.get("deconstruct", {}):
		_draw_desig_badge(c, idx, "deconstruct", Color(1.0, 0.35, 0.32))
	for idx in w.designations.get("loot", {}):
		_draw_desig_badge(c, idx, "loot", Color(0.95, 0.82, 0.35))

func _draw_desig_badge(c: Node2D, idx: int, icon_name: String, col: Color) -> void:
	var w := Game.world
	var v := w.xy(idx)
	var center := Vector2(v.x * Defs.TILE + 8.0, v.y * Defs.TILE + 8.0)
	var cz: Rect2 = _cull[1]
	if cz.size != Vector2.ZERO and not cz.has_point(center):
		return
	# disque + anneau : quads texturés (draw_circle / draw_arc génèrent de gros polygones)
	c.draw_texture_rect(_disc_texture(), Rect2(center - Vector2(5.8, 5.8), Vector2(11.6, 11.6)), false,
			Color(0.08, 0.07, 0.06, 0.62))
	c.draw_texture_rect(_ring_texture(), Rect2(center - Vector2(6.3, 6.3), Vector2(12.6, 12.6)), false, col)
	var tex := TexGen.ui_icon(icon_name)
	c.draw_texture_rect(tex, Rect2(center - Vector2(4.5, 4.5), Vector2(9.0, 9.0)), false)

func _draw_items_overlay(c: Node2D) -> void:
	var w := Game.world
	# Barres de PV pour bâtiments endommagés / progression de chantier.
	# Les roches naturelles (des milliers) n'ont jamais de barre : on parcourt l'index
	# des bâtiments non naturels (peut contenir des entrées périmées : re-vérifiées).
	var cz: Rect2 = _cull[3]
	var culling := cz.size != Vector2.ZERO
	for idx: int in w.bcat("bench"):
		var vc := w.xy(idx)
		var px := Vector2(vc.x * Defs.TILE, vc.y * Defs.TILE)
		if culling and not cz.has_point(px):
			continue
		var b: Building = w.buildings.get(idx)
		if b == null or b.natural:
			continue
		if b.blueprint:
			var cost := b.cost_total()
			var delivered := 0
			for k in b.delivered:
				delivered += b.delivered[k]
			var work_tot := float(b.def().work)
			var frac := 0.5 * (float(delivered) / maxf(1.0, float(cost))) + 0.5 * (1.0 - b.work_left / maxf(1.0, work_tot))
			if frac > 0.02:
				c.draw_rect(Rect2(px + Vector2(2, 13), Vector2(12, 2)), Color(0.06, 0.09, 0.14, 0.8))
				c.draw_rect(Rect2(px + Vector2(2, 13), Vector2(12.0 * clampf(frac, 0.0, 1.0), 2)), Color(0.45, 0.82, 1.0))
		elif b.hp < b.def().hp:
			var frac := clampf(b.hp / float(b.def().hp), 0.0, 1.0)
			c.draw_rect(Rect2(px + Vector2(2, 13), Vector2(12, 2)), Color(0.08, 0.06, 0.05, 0.85))
			c.draw_rect(Rect2(px + Vector2(2, 13), Vector2(12.0 * frac, 2)), Color(0.88, 0.42, 0.26))

## Aperçu du réseau électrique (touche P) : tuiles élec teintées selon l'état
## de leur composante, bilan production/consommation/réserve au centroïde.
func _draw_power(c: Node2D) -> void:
	if Game.power == null:
		return
	var w := Game.world
	var centroids := {}   # composante -> [somme_x, somme_y, n]
	for idx in Game.power.node_comp:
		var cid: int = Game.power.node_comp[idx]
		var v := w.xy(idx)
		var s: Array = centroids.get(cid, [0.0, 0.0, 0])
		s[0] += v.x
		s[1] += v.y
		s[2] += 1
		centroids[cid] = s
		var on: bool = Game.power.powered.get(idx, false)
		var is_consumer: bool = w.buildings[idx].def().get("power", {}).has("consume")
		var col := Color(0.35, 0.9, 0.45, 0.22) if on else Color(0.95, 0.3, 0.25, 0.22)
		var px := Vector2(v.x * Defs.TILE, v.y * Defs.TILE)
		if w.buildings[idx].def_id == Defs.B_CABLE:
			col = Color(0.55, 0.75, 1.0, 0.30) if on else Color(0.95, 0.3, 0.25, 0.25)
			c.draw_rect(Rect2(px + Vector2(3, 3), Vector2(10, 10)), col)
		else:
			c.draw_rect(Rect2(px + Vector2(1, 1), Vector2(14, 14)), col)
			if is_consumer and not on:
				c.draw_rect(Rect2(px + Vector2(1, 1), Vector2(14, 14)),
					Color(0.95, 0.3, 0.25, 0.85), false, 1.4)
	# bilan par composante au centroïde
	var font := ThemeDB.fallback_font
	for cid in centroids:
		var s: Array = centroids[cid]
		var stats: Dictionary = Game.power.comps.get(cid, {})
		if stats.is_empty():
			continue
		var center := Vector2(s[0] / s[2] * Defs.TILE + 8.0, s[1] / s[2] * Defs.TILE + 8.0)
		var txt := "%d W / %d W · pile %d" % [roundi(stats.get("produce", 0.0)),
			roundi(stats.get("consume", 0.0)), roundi(stats.get("charge", 0.0))]
		if stats.get("_black", false):
			txt += " — PANNE"
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
		c.draw_rect(Rect2(center - Vector2(ts.x * 0.5 + 3, ts.y + 2), ts + Vector2(6, 3)),
			Color(0.05, 0.07, 0.09, 0.85))
		c.draw_string(font, center - Vector2(ts.x * 0.5, 0), txt,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.88, 0.6))

## Nuages de fumée (vague 13) : cercles concentriques translucides, pulsation lente.
func _draw_smoke(c: Node2D) -> void:
	if Game.smoke_zones.is_empty():
		return
	var t := Time.get_ticks_msec() * 0.004
	for z in Game.smoke_zones:
		var center := Vector2(int(z.cx) * Defs.TILE + 8.0, int(z.cy) * Defs.TILE + 8.0)
		var r := float(z.radius) * Defs.TILE
		var pulse := 0.88 + 0.12 * sin(t + float(z.cx) * 0.7)
		c.draw_circle(center, r * pulse, Color(0.72, 0.74, 0.76, 0.20))
		c.draw_circle(center, r * 0.7 * pulse, Color(0.80, 0.82, 0.84, 0.22))
		c.draw_circle(center, r * 0.4 * pulse, Color(0.88, 0.89, 0.91, 0.22))

## Garde les halos des lampes branchées en phase avec le réseau (vague 5).
func _sync_lamp_lights(darkness: float) -> void:
	var w := Game.world
	var want := {}
	for idx in w.bcat("elec"):   # index des bâtiments électriques (entrées périmées possibles)
		var b: Building = w.buildings.get(idx)
		if b != null and b.def_id == Defs.B_LAMP and not b.blueprint \
				and Game.power != null and Game.power.is_on(idx):
			want[idx] = true
	for idx in lamp_lights.keys():
		if not want.has(idx):
			lamp_lights[idx].queue_free()
			lamp_lights.erase(idx)
	for idx in want:
		if lamp_lights.has(idx):
			lamp_lights[idx].energy = 0.4 + darkness * 1.1
			continue
		var v := w.xy(idx)
		var light := PointLight2D.new()
		light.position = Vector2(v.x * Defs.TILE + 8.0, v.y * Defs.TILE + 8.0)
		light.texture = TexGen.light_glow()
		light.color = Color(1.0, 0.92, 0.68)
		light.energy = 0.4 + darkness * 1.1
		light.scale = Vector2(4.6, 4.6)
		light.visible = _lights_on
		add_child(light)
		lamp_lights[idx] = light

## Disque blanc lissé (32 px) teinté par couleur : une braise = un quad texturé,
## bien moins cher qu'un draw_circle (polygone de 64 segments).
func _ember_texture() -> Texture2D:
	return _disc_texture()

## Disque blanc lissé (rayon = demi-texture) pour braises et pastilles.
func _disc_texture() -> Texture2D:
	if _ember_tex == null:
		_ember_tex = _make_ring_tex(0.0)
	return _ember_tex

## Anneau lissé : épaisseur 1 px pour un rayon extérieur de 6.3 px (anneau de désignation).
func _ring_texture() -> Texture2D:
	if _ring_tex == null:
		_ring_tex = _make_ring_tex(5.3 / 6.3)
	return _ring_tex

func _make_ring_tex(inner_frac: float) -> Texture2D:
	var n := 64
	var im := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var ctr := Vector2(n * 0.5 - 0.5, n * 0.5 - 0.5)
	var ro := n * 0.5 - 0.5
	var ri := ro * inner_frac
	for y in n:
		for x in n:
			var dd := Vector2(x, y).distance_to(ctr)
			var a := clampf(ro - dd + 0.5, 0.0, 1.0)
			if inner_frac > 0.0:
				a = minf(a, clampf(dd - ri + 0.5, 0.0, 1.0))
			im.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(im)

func _draw_fx(c: Node2D) -> void:
	var tex := _ember_texture()
	var zone := _vis.grow(32.0)
	for i in _e_pos.size():
		var ep: Vector2 = _e_pos[i]
		if not zone.has_point(ep):
			continue
		var t: float = _e_age[i] / _e_life[i]
		var col := Color(1.0, 0.82 - t * 0.45, 0.25, (1.0 - t) * 0.85)
		var r: float = 1.1 * (1.0 - t * 0.5)
		c.draw_texture_rect(tex, Rect2(ep.x - r, ep.y - r, r * 2.0, r * 2.0), false, col)

func _draw_tool(c: Node2D) -> void:
	if tool.is_empty() or Game.world == null:
		return
	var mt := mouse_tile()
	if tool.has("def_id"):
		var valid := _tool_tile_valid(mt)
		var tex := TexGen.building(tool.def_id, true, _wall_mask(Game.world, mt, tool.def_id))
		var col := Color(1, 1, 1, 0.88) if valid else Color(1, 0.35, 0.35, 0.78)
		c.draw_texture_rect(tex, Rect2(mt * Defs.TILE, Vector2(Defs.TILE, Defs.TILE)), false, col)
	if drag_start != Vector2i(-1, -1):
		var p0 := Vector2i(mini(drag_start.x, mt.x), mini(drag_start.y, mt.y))
		var p1 := Vector2i(maxi(drag_start.x, mt.x), maxi(drag_start.y, mt.y))
		var rect := Rect2i(p0, p1 - p0 + Vector2i.ONE).intersection(
				Rect2i(0, 0, Game.world.w, Game.world.h))
		var r := Rect2(rect.position * Defs.TILE, rect.size * Defs.TILE)
		var col := Color(1.0, 0.88, 0.32, 0.22)
		var border := Color(1.0, 0.92, 0.5, 0.85)
		match tool.get("kind", ""):
			"zone_stock":
				col = Color(1.0, 0.72, 0.30, 0.22)
				border = Color(1.0, 0.8, 0.4, 0.9)
			"zone_grow":
				col = Color(0.38, 0.90, 0.42, 0.22)
				border = Color(0.55, 0.98, 0.55, 0.9)
			"zone_pen":
				col = Color(0.82, 0.62, 0.30, 0.22)
				border = Color(0.95, 0.76, 0.40, 0.9)
			"zone_restrict":
				col = Color(0.32, 0.78, 0.95, 0.22)
				border = Color(0.52, 0.88, 1.0, 0.9)
			"zone_erase":
				col = Color(1.0, 0.38, 0.30, 0.22)
				border = Color(1.0, 0.50, 0.42, 0.9)
			"cancel":
				col = Color(1.0, 0.32, 0.30, 0.22)
				border = Color(1.0, 0.45, 0.42, 0.9)
		c.draw_rect(r, col)
		c.draw_rect(r, border, false, 1.3)

func mouse_tile() -> Vector2i:
	return (get_global_mouse_position() / float(Defs.TILE)).floor()

func _tool_tile_valid(v: Vector2i) -> bool:
	var w := Game.world
	if not w.in_bounds(v) or v.x < 2 or v.y < 2 or v.x >= w.w - 2 or v.y >= w.h - 2:
		return false
	if w.building_at(v) != null:
		return false
	if w.t_at(v) == Defs.WATER and not (tool.has("def_id")
			and Defs.BUILDINGS[tool.def_id].get("bridge", false)):
		return false   # vague 12 : seul le pont se pose sur l'eau
	return true

## ---------------------------------------------------------------- couche vectorielle interne

class Overlay:
	extends Node2D
	var view: WorldView
	var mode := 0  # 0 = zones, 1 = désignations, 4 = réseau élec

	func _draw() -> void:
		if view == null or Game.world == null:
			return
		var t0 := Time.get_ticks_usec() if view.prof_enabled else 0
		match mode:
			0:
				view._draw_zones(self)
			1:
				view._draw_desig(self)
			2:
				view._draw_fx(self)
			3:
				view._draw_items_overlay(self)
			4:
				view._draw_power(self)
			5:
				view._draw_smoke(self)
			6:
				view._draw_tool(self)
		if view.prof_enabled:
			view._prof("draw_mode_%d" % mode, t0)

func _draw_screen_labels(c: Control) -> void:
	## Dessine prénoms des colons et quantités d'objets en pixels écran 1:1 (netteté parfaite à tout zoom).
	var w := Game.world
	var vp := c.get_viewport()
	if vp == null:
		return
	var xform := vp.get_canvas_transform()
	var cam := vp.get_camera_2d()
	var zoom_x := cam.zoom.x if cam != null else 1.0
	var vs := vp.get_visible_rect().size
	var cull := Rect2(-80, -50, vs.x + 160, vs.y + 100)
	var font := ThemeDB.fallback_font

	# Quantités des piles au sol (masquées si très dézoomé)
	if zoom_x >= 0.85:
		var item_fsize := clampi(roundi(10.0 + zoom_x * 0.7), 10, 13)
		# Liste (idx, total) en cache : reconstruite toutes les 5 ticks
		if absi(Game.tick - _stack_cache_tick) >= 5:
			_stack_cache_tick = Game.tick
			_stack_cache.clear()
			for idx in w.items:
				var total := 0
				for s in w.items[idx]:
					total += s.n
				if total > 1:
					_stack_cache.append([idx, total])
		for e: Array in _stack_cache:
			var vc2 := w.xy(e[0])
			var sp := xform * Vector2(vc2.x * Defs.TILE + 14.5, vc2.y * Defs.TILE + 15.0)
			if not cull.has_point(sp):
				continue
			var txt := str(e[1])
			var twk: int = int(e[1]) * 32 + item_fsize
			var tw: float = _tw_cache.get(twk, -1.0)
			if tw < 0.0:
				tw = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, item_fsize).x
				if _tw_cache.size() > 4096:
					_tw_cache.clear()
				_tw_cache[twk] = tw
			var pos := Vector2(roundf(sp.x - tw), roundf(sp.y))
			c.draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, item_fsize, 3, Color(0.03, 0.025, 0.02, 0.95))
			c.draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, item_fsize, Color(0.98, 0.95, 0.86))

	# Prénoms des colons
	var pawn_fsize := 12 if zoom_x >= 1.4 else 11
	for p: Pawn in Game.pawns:
		if p.dead:
			continue
		var sel: bool = Game.is_selected(p)
		if not Game.show_names and not sel:
			continue
		var sp := xform * (p.pos * Defs.TILE + Vector2(0.0, 5.0))
		if not cull.has_point(sp):
			continue
		var first := p.pname.split(" ")[0]
		var tw := font.get_string_size(first, HORIZONTAL_ALIGNMENT_LEFT, -1, pawn_fsize).x
		var pad_x := 6.0
		var pill_w := roundf(tw + pad_x * 2.0)
		var pill_h := float(pawn_fsize) + 5.0
		var rx := roundf(sp.x - pill_w * 0.5)
		var ry := roundf(sp.y)
		var pill := Rect2(rx, ry, pill_w, pill_h)
		c.draw_rect(pill, Color(0.06, 0.065, 0.08, 0.88 if sel else 0.72))
		c.draw_rect(pill, Color(0.95, 0.78, 0.30, 0.95) if sel else Color(0.36, 0.34, 0.30, 0.65), false, 1.0)
		c.draw_string(font, Vector2(rx + pad_x, ry + float(pawn_fsize) + 1.5), first,
				HORIZONTAL_ALIGNMENT_LEFT, -1, pawn_fsize,
				Color(1.0, 0.94, 0.68) if sel else Color(0.95, 0.93, 0.88))

	# Pillards en fuite
	for r: Raider in Game.raiders:
		if r.dead or not r.fleeing:
			continue
		var sp := xform * (r.pos * Defs.TILE + Vector2(0.0, 5.0))
		if not cull.has_point(sp):
			continue
		var pos := Vector2(roundf(sp.x - 12.0), roundf(sp.y + 11.0))
		c.draw_string_outline(font, pos, "Fuit", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0.05, 0.03, 0.02, 0.92))
		c.draw_string(font, pos, "Fuit", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.65, 0.42))

	# Animaux apprivoisés (nom) ou enragés
	for a: Animal in Game.animals:
		if a.dead:
			continue
		var sel_a: bool = Game.is_selected(a)
		if not a.manhunter and not (a.tamed and (sel_a or (Game.show_names and zoom_x >= 1.1))):
			continue
		var sp := xform * (a.pos * Defs.TILE + Vector2(0.0, 4.0))
		if not cull.has_point(sp):
			continue
		var lbl := "Enragé !" if a.manhunter else a.display_name()
		var tw := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		var lpos := Vector2(roundf(sp.x - tw * 0.5), roundf(sp.y + 8.0))
		var col := Color(1.0, 0.35, 0.30) if a.manhunter else Color(0.70, 0.86, 1.0)
		c.draw_string_outline(font, lpos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0.04, 0.03, 0.02, 0.92))
		c.draw_string(font, lpos, lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)

class LabelsOverlay:
	extends Control
	var view: WorldView

	func _draw() -> void:
		if view != null and Game.world != null:
			var t0 := Time.get_ticks_usec() if view.prof_enabled else 0
			view._draw_screen_labels(self)
			if view.prof_enabled:
				view._prof("labels", t0)

## ---------------------------------------------------------------- météo (vague 4)
## Particules pluie/neige, voiles de brouillard et teintes de température,
## dessinés en espace écran au-dessus du monde. Logique purement visuelle :
## la simulation vit dans WeatherSystem.

class WeatherFX:
	extends Control
	var drops := []      # pluie : {p: Vector2, v: Vector2}
	var flakes := []      # neige : {p: Vector2, v: Vector2, r: float, ph: float}
	var t := 0.0

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _weather() -> String:
		return Game.weather_sys.current if Game.weather_sys != null else "clear"

	func _process(delta: float) -> void:
		if Game.world == null:
			return
		t += delta
		var w := _weather()
		# neige ambiante : toundra en hiver, même sous un ciel dégagé
		var ambient_snow := Game.biome in [Defs.BIOME_TUNDRA, Defs.BIOME_BOREAL, Defs.BIOME_GLACIER] \
			and Game.season() == 3
		var want_rain := w == "rain" or w == "storm"
		var want_snow := w == "snow" or (ambient_snow and not want_rain)
		var vs := size
		# densité réglable (option weather_density : 0 aucune … 3 dense)
		var mult := GameOptions.weather_mult()
		var n_rain := int(130.0 * mult)
		var n_snow := int(170.0 * mult)
		if want_rain and n_rain > 0:
			if drops.size() > n_rain:
				drops.resize(n_rain)
			while drops.size() < n_rain:
				drops.append({"p": Vector2(randf() * vs.x, randf() * vs.y),
					"v": Vector2(-70.0, randf_range(620.0, 780.0))})
		elif not drops.is_empty():
			drops.resize(maxi(0, drops.size() - 4))
		if want_snow and n_snow > 0:
			if flakes.size() > n_snow:
				flakes.resize(n_snow)
			while flakes.size() < n_snow:
				flakes.append({"p": Vector2(randf() * vs.x, randf() * vs.y),
					"v": Vector2(0.0, randf_range(24.0, 60.0)),
					"r": randf_range(0.8, 2.0), "ph": randf() * TAU})
		elif not flakes.is_empty():
			flakes.resize(maxi(0, flakes.size() - 3))
		var speed: float = 1.0
		if Game.speed > 0:
			speed = float(Game.speed)
		var dt := delta * clampf(speed, 0.0, 6.0)
		for d in drops:
			d.p += d.v * dt
			if d.p.y > vs.y:
				d.p.y = -8.0
				d.p.x = randf() * (vs.x + 90.0)
		for f in flakes:
			f.ph += dt * 2.0
			f.p += Vector2(f.v.x + sin(f.ph) * 14.0, f.v.y) * dt
			if f.p.y > vs.y:
				f.p.y = -4.0
				f.p.x = randf() * vs.x
		queue_redraw()

	func _draw() -> void:
		if Game.world == null:
			return
		var w := _weather()
		var vs := size
		# éclair d'orage : flash blanc bref
		if w == "storm" and Game.weather_sys.lightning_flash >= 0 \
				and Game.tick - Game.weather_sys.lightning_flash < 36:
			var f := 1.0 - float(Game.tick - Game.weather_sys.lightning_flash) / 36.0
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.95, 0.95, 1.0, 0.30 * f * f))
		# pluie : traits obliques
		if not drops.is_empty():
			var rain_c := Color(0.62, 0.70, 0.82, 0.34)
			for d in drops:
				var l: Vector2 = d.v.normalized() * 13.0
				draw_line(d.p, d.p + l, rain_c, 1.1)
		# neige : points blancs dérivants
		if not flakes.is_empty():
			for f in flakes:
				draw_circle(f.p, f.r, Color(0.95, 0.97, 1.0, 0.72))
			# voile blanc au sol
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.88, 0.92, 0.98, 0.055))
		# brouillard : bandes horizontales opalescentes
		if w == "fog":
			for i in 5:
				var yy := fmod(t * 12.0 * (0.4 + 0.2 * i) + i * 190.0, vs.y + 160.0) - 80.0
				var h := 60.0 + 26.0 * sin(t * 0.6 + i)
				draw_rect(Rect2(0.0, yy, vs.x, h), Color(0.72, 0.74, 0.76, 0.052))
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.66, 0.69, 0.72, 0.10))
		# teintes de température extrême
		if w == "heat_wave":
			draw_rect(Rect2(Vector2.ZERO, vs), Color(1.0, 0.72, 0.36, 0.055))
		elif w == "cold_snap":
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.60, 0.76, 0.96, 0.075))
		elif w == "storm":
			draw_rect(Rect2(Vector2.ZERO, vs), Color(0.30, 0.33, 0.44, 0.10))
