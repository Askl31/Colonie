extends Node
## Autoload "Defs" — définitions statiques du jeu (terrains, objets, plantes, bâtiments, métiers...).

const TILE := 16
const MAP_W := 150
const MAP_H := 150
const TILES := MAP_W * MAP_H
const TICKS_PER_DAY := 60000
const TICKS_PER_HOUR := 2500
const DAYS_PER_SEASON := 15   # 4 saisons de 15 jours (année = 60 jours)

## Saisons (indice = quarter de l'année).
const SEASONS := ["Printemps", "Été", "Automne", "Hiver"]

# ---------------------------------------------------------------- biomes
## Biomes : temp = température moyenne par saison (°C) ; weather = poids de
## tirage des météos par saison ; gen = paramètres de génération de la carte
## (lake/marsh = seuils de bruit, sand = seuil de sable, tree = densité de la
## forêt, rock = seuil de montagne, rich = clairières fertiles, fauna = nombre
## d'animaux de départ ; marsh_band/gravel/grass_thr/grass_p = réglages facultatifs).
## shader = indice du biome dans le shader de terrain ; flora = flore propre au
## biome : trees = [[plante, poids]…] (arbres des forêts et du camp), bush =
## buisson des sous-bois, extras = décors ajoutés par une passe indépendante
## [[plante, densité, zone]] (zone : forest | open | any) ; fauna_mix = faune
## de départ (facultatif, sinon mix historique du biome).
const BIOME_TEMPERATE := "temperate"
const BIOME_DESERT := "desert"
const BIOME_ARID := "arid"
const BIOME_JUNGLE := "jungle"
const BIOME_TUNDRA := "tundra"
const BIOME_BOREAL := "boreal"
const BIOME_SWAMP := "swamp"
const BIOME_SAVANNA := "savanna"
const BIOME_GLACIER := "glacier"

const BIOMES := {
	BIOME_TEMPERATE: {"name": "Forêt tempérée", "desc": "Saisons marquées, forêts et lacs. Le climat y est clément.",
		"temp": [11.0, 23.0, 8.0, -6.0],
		"weather": [
			{"clear": 0.55, "rain": 0.30, "fog": 0.10, "storm": 0.05},
			{"clear": 0.50, "rain": 0.20, "storm": 0.12, "heat_wave": 0.12, "fog": 0.06},
			{"clear": 0.50, "rain": 0.28, "fog": 0.12, "storm": 0.05, "cold_snap": 0.05},
			{"clear": 0.35, "snow": 0.45, "fog": 0.08, "cold_snap": 0.12}],
		"gen": {"lake": -0.52, "marsh": -0.40, "sand": 0.42, "tree": 0.55,
			"rock": 0.38, "rich": 8, "fauna": 24},
			"shader": 0,
			"flora": {"trees": [["oak", 0.34], ["birch", 0.28], ["maple", 0.16], ["beech", 0.22]], "bush": "berry_bush",
				"extras": [["mushroom", 0.006, "forest"], ["fern", 0.004, "forest"], ["flower_shrub", 0.010, "any"], ["wildflowers", 0.030, "open"], ["wildflowers", 0.006, "forest"]]}},
	BIOME_DESERT: {"name": "Désert brûlant", "desc": "Sable à perte de vue, chaleur accablante, eau rare.",
		"temp": [22.0, 36.0, 18.0, 6.0],
		"weather": [
			{"clear": 0.78, "heat_wave": 0.14, "fog": 0.04, "rain": 0.04},
			{"clear": 0.55, "heat_wave": 0.35, "storm": 0.05, "rain": 0.05},
			{"clear": 0.75, "heat_wave": 0.12, "rain": 0.08, "fog": 0.05},
			{"clear": 0.72, "cold_snap": 0.16, "rain": 0.06, "fog": 0.06}],
		"gen": {"lake": -0.78, "marsh": -0.70, "sand": -0.02, "tree": 0.06,
			"rock": 0.32, "rich": 1, "fauna": 12},
			"shader": 1,
			"flora": {"trees": [["joshua", 0.30], ["dead_tree", 0.30], ["palm", 0.25], ["acacia", 0.15]], "bush": "dry_shrub",
				"extras": [["saguaro", 0.006, "any"], ["cactus", 0.010, "any"], ["dry_shrub", 0.012, "any"], ["wildflowers", 0.002, "any"]]}},
	BIOME_ARID: {"name": "Brousse aride", "desc": "Plaines sèches, maigres bosquets, étés rudes.",
		"temp": [18.0, 30.0, 12.0, 0.0],
		"weather": [
			{"clear": 0.70, "rain": 0.16, "fog": 0.06, "heat_wave": 0.08},
			{"clear": 0.55, "heat_wave": 0.25, "storm": 0.10, "rain": 0.10},
			{"clear": 0.65, "rain": 0.20, "fog": 0.08, "storm": 0.07},
			{"clear": 0.55, "cold_snap": 0.20, "snow": 0.12, "rain": 0.08, "fog": 0.05}],
		"gen": {"lake": -0.66, "marsh": -0.56, "sand": 0.25, "tree": 0.18,
			"rock": 0.34, "rich": 3, "fauna": 16},
			"shader": 2,
			"flora": {"trees": [["acacia", 0.30], ["joshua", 0.20], ["oak", 0.15], ["baobab", 0.10], ["dead_tree", 0.25]], "bush": "berry_bush",
				"extras": [["dry_shrub", 0.020, "open"], ["cactus", 0.004, "open"], ["saguaro", 0.003, "open"], ["tall_grass", 0.030, "open"], ["flower_shrub", 0.004, "any"]]}},
	BIOME_JUNGLE: {"name": "Jungle humide", "desc": "Végétation exubérante, pluies quasi quotidiennes.",
		"temp": [24.0, 27.0, 23.0, 20.0],
		"weather": [
			{"clear": 0.38, "rain": 0.40, "storm": 0.10, "fog": 0.12},
			{"clear": 0.34, "rain": 0.42, "storm": 0.16, "fog": 0.08},
			{"clear": 0.40, "rain": 0.38, "storm": 0.10, "fog": 0.12},
			{"clear": 0.44, "rain": 0.36, "storm": 0.08, "fog": 0.12}],
		"gen": {"lake": -0.42, "marsh": -0.30, "sand": 0.55, "tree": 0.85,
			"rock": 0.45, "rich": 12, "fauna": 30},
			"shader": 3,
			"flora": {"trees": [["kapok", 0.22], ["palm", 0.26], ["bamboo", 0.34], ["oak", 0.18]], "bush": "berry_bush",
				"extras": [["fern", 0.05, "forest"], ["mushroom", 0.012, "forest"], ["fern", 0.012, "open"], ["flower_shrub", 0.016, "any"], ["wildflowers", 0.020, "open"]]}},
	BIOME_TUNDRA: {"name": "Toundra gelée", "desc": "Permafrost, arbres rares, hivers polaires meurtriers.",
		"temp": [-2.0, 10.0, -8.0, -22.0],
		"weather": [
			{"clear": 0.48, "snow": 0.28, "fog": 0.14, "cold_snap": 0.10},
			{"clear": 0.60, "rain": 0.20, "fog": 0.14, "storm": 0.06},
			{"clear": 0.40, "snow": 0.34, "fog": 0.12, "cold_snap": 0.14},
			{"clear": 0.24, "snow": 0.50, "cold_snap": 0.20, "fog": 0.06}],
		"gen": {"lake": -0.60, "marsh": -0.50, "sand": 0.60, "tree": 0.07,
			"rock": 0.35, "rich": 2, "fauna": 10},
			"shader": 4,
			"flora": {"trees": [["pine", 0.30], ["larch", 0.22], ["spruce", 0.18], ["snow_fir", 0.08], ["dead_tree", 0.22]], "bush": "berry_bush",
				"extras": [["lichen", 0.040, "open"], ["dry_shrub", 0.010, "open"], ["mushroom", 0.004, "any"], ["wildflowers", 0.006, "open"]]}},
	BIOME_BOREAL: {"name": "Forêt boréale", "desc": "Taïga de sapins et de pins, hivers longs et neigeux, étés frais.",
		"temp": [3.0, 16.0, 1.0, -14.0],
		"weather": [
			{"clear": 0.46, "rain": 0.26, "fog": 0.16, "snow": 0.08, "cold_snap": 0.04},
			{"clear": 0.56, "rain": 0.24, "fog": 0.10, "storm": 0.06, "heat_wave": 0.04},
			{"clear": 0.42, "rain": 0.26, "fog": 0.16, "snow": 0.10, "cold_snap": 0.06},
			{"clear": 0.30, "snow": 0.50, "fog": 0.06, "cold_snap": 0.14}],
		"gen": {"lake": -0.50, "marsh": -0.38, "sand": 0.56, "tree": 0.62,
			"rock": 0.37, "rich": 4, "fauna": 18},
		"shader": 5,
		"flora": {"trees": [["spruce", 0.30], ["pine", 0.24], ["larch", 0.16], ["birch", 0.14], ["snow_fir", 0.16]], "bush": "berry_bush",
			"extras": [["fern", 0.03, "forest"], ["mushroom", 0.012, "forest"], ["dry_shrub", 0.004, "open"], ["lichen", 0.015, "forest"], ["wildflowers", 0.008, "open"]]},
		"fauna_mix": ["deer", "deer", "rabbit", "rabbit", "wolf", "fox", "boar", "muskox"]},
	BIOME_SWAMP: {"name": "Marécage", "desc": "Terres détrempées, saules et cyprès, brouillards et fièvres.",
		"temp": [14.0, 25.0, 12.0, 4.0],
		"weather": [
			{"clear": 0.32, "rain": 0.34, "fog": 0.26, "storm": 0.08},
			{"clear": 0.34, "rain": 0.32, "fog": 0.16, "storm": 0.10, "heat_wave": 0.08},
			{"clear": 0.30, "rain": 0.34, "fog": 0.28, "storm": 0.08},
			{"clear": 0.34, "rain": 0.24, "fog": 0.22, "snow": 0.12, "cold_snap": 0.08}],
		"gen": {"lake": -0.40, "marsh": -0.30, "sand": 0.70, "tree": 0.48,
			"rock": 0.44, "rich": 5, "fauna": 18, "marsh_band": 0.20, "gravel": 0.05},
		"shader": 6,
		"flora": {"trees": [["willow", 0.36], ["cypress", 0.30], ["mangrove", 0.34]], "bush": "berry_bush",
			"extras": [["mushroom", 0.018, "forest"], ["fern", 0.03, "forest"], ["fern", 0.01, "open"], ["reeds", 0.030, "any"], ["flower_shrub", 0.006, "any"]]},
		"fauna_mix": ["deer", "boar", "boar", "chicken", "rabbit", "fox"]},
	BIOME_SAVANNA: {"name": "Savane", "desc": "Hautes herbes dorées, acacias isolés, saison sèche écrasante.",
		"temp": [23.0, 31.0, 21.0, 15.0],
		"weather": [
			{"clear": 0.62, "rain": 0.24, "storm": 0.08, "fog": 0.06},
			{"clear": 0.56, "heat_wave": 0.22, "storm": 0.10, "rain": 0.12},
			{"clear": 0.70, "rain": 0.14, "heat_wave": 0.10, "fog": 0.06},
			{"clear": 0.78, "heat_wave": 0.10, "rain": 0.06, "fog": 0.06}],
		"gen": {"lake": -0.60, "marsh": -0.52, "sand": 0.60, "tree": 0.14,
			"rock": 0.40, "rich": 4, "fauna": 22, "marsh_band": 0.08, "grass_thr": -0.25, "grass_p": 0.78},
		"shader": 7,
		"flora": {"trees": [["acacia", 0.54], ["baobab", 0.12], ["palm", 0.07], ["dead_tree", 0.10], ["oak", 0.09], ["joshua", 0.08]], "bush": "berry_bush",
			"extras": [["tall_grass", 0.060, "open"], ["dry_shrub", 0.022, "open"], ["cactus", 0.002, "open"], ["wildflowers", 0.012, "open"], ["flower_shrub", 0.004, "any"]]},
		"fauna_mix": ["deer", "deer", "rabbit", "boar", "camel", "horse", "chicken"]},
	BIOME_GLACIER: {"name": "Glacier", "desc": "Étendue de glace et de neige, résineux rabougris, froid mortel.",
		"temp": [-10.0, 2.0, -15.0, -30.0],
		"weather": [
			{"clear": 0.40, "snow": 0.36, "fog": 0.10, "cold_snap": 0.14},
			{"clear": 0.54, "snow": 0.22, "fog": 0.14, "cold_snap": 0.10},
			{"clear": 0.34, "snow": 0.38, "fog": 0.10, "cold_snap": 0.18},
			{"clear": 0.20, "snow": 0.46, "cold_snap": 0.30, "fog": 0.04}],
		"gen": {"lake": -0.58, "marsh": -0.50, "sand": 0.80, "tree": 0.045,
			"rock": 0.33, "rich": 1, "fauna": 8, "marsh_band": 0.05},
		"shader": 8,
		"flora": {"trees": [["snow_fir", 0.32], ["spruce", 0.24], ["pine", 0.14], ["dead_tree", 0.18], ["larch", 0.12]], "bush": "dry_shrub",
			"extras": [["dry_shrub", 0.008, "open"], ["lichen", 0.030, "open"]]},
		"fauna_mix": ["rabbit", "rabbit", "muskox", "wolf", "bear"]},
}

# ---------------------------------------------------------------- conteurs & scénarios (vague 14)
## AI storytellers : orientent la pression des raids (courbe de points de
## menace) et la fréquence des événements. ramp = points gagnés par jour ;
## step = points gagnés par raid passé ; size_scale = multiplicateur de taille ;
## first/gap = premier raid et intervalle (jours) ; event_gap = intervalle des
## événements (jours).
const STORYTELLERS := {
	"equilibre": {"name": "Équilibré", "desc": "Une colonie éprouvée mais juste : raids réguliers, événements variés.",
		"threat_ramp": 1.0, "threat_step": 1.5, "size_scale": 1.0,
		"first": [6, 7], "gap": [3, 5], "event_gap": [2, 4], "event_mult": 1.0},
	"paisible": {"name": "Paisible", "desc": "Pour découvrir le jeu : raids rares et clairsemés.",
		"threat_ramp": 0.55, "threat_step": 0.8, "size_scale": 0.75,
		"first": [9, 12], "gap": [5, 8], "event_gap": [4, 7], "event_mult": 0.6},
	"aleatoire": {"name": "Aléatoire", "desc": "Imprévisible : la pression monte vite, les événements pleuvent.",
		"threat_ramp": 1.15, "threat_step": 2.2, "size_scale": 1.25,
		"first": [4, 8], "gap": [2, 6], "event_gap": [1, 5], "event_mult": 1.4},
}

## Scénarios de départ (vague 14) : nombre de colons, provisions (positions
## relatives au camp), argent et options. Le scénario « crashlanded » reproduit
## exactement la colonie de départ des vagues précédentes (mêmes tirages RNG).
const SCENARIOS := {
	"crashlanded": {"name": "Rescapés du crash", "desc": "Quatre survivants et des vivres pour tenir quelques jours.",
		"pawns": 4, "silver": 250, "naked": false,
		"provisions": [
			[Vector2i(2, 0), {"survival_meal": 12, "herbal_med": 5}],
			[Vector2i(3, 1), {"wood": 75, "steel": 40}],
			[Vector2i(2, 2), {"rice": 40}],
			[Vector2i(-3, 2), {"berries": 30}]]},
	"lost_tribe": {"name": "Tribu perdue", "desc": "Cinq membres d'une tribu isolée, riches en bois et en vivres.",
		"pawns": 5, "silver": 100, "naked": false,
		"provisions": [
			[Vector2i(2, 0), {"survival_meal": 8, "herbal_med": 3}],
			[Vector2i(3, 1), {"wood": 120, "stone": 60}],
			[Vector2i(2, 2), {"rice": 60}],
			[Vector2i(-3, 2), {"berries": 40}]]},
	"rich_explorer": {"name": "Explorateur fortuné", "desc": "Un solitaire bien équipé et richement approvisionné.",
		"pawns": 1, "silver": 1200, "naked": false,
		"provisions": [
			[Vector2i(2, 0), {"survival_meal": 20, "herbal_med": 10}],
			[Vector2i(3, 1), {"steel": 80, "wood": 40}],
			[Vector2i(2, 2), {"rice": 30}],
			[Vector2i(-3, 2), {"fine_meal": 6}]]},
	"naked_brutality": {"name": "Nudité brutale", "desc": "Un colon nu, sans vivres ni argent. Survivre est toute l'histoire.",
		"pawns": 1, "silver": 0, "naked": true, "provisions": []},
}

# ---------------------------------------------------------------- météo
## Météos : move = multiplicateur de vitesse de déplacement ; temp = écart de
## température (°C) ; vision = portée de vue max en tuiles (0 = illimitée) ;
## rain = éteint les incendies (par passe) ; strike = probabilité d'un départ
## de feu par passe météo (foudre d'orage, sécheresse).
const WEATHERS := {
	"clear": {"name": "Ciel dégagé", "move": 1.0, "temp": 0.0, "vision": 0, "rain": 0.0, "strike": 0.0, "c": Color(1.0, 1.0, 1.0)},
	"rain": {"name": "Pluie", "move": 0.9, "temp": -3.0, "vision": 0, "rain": 0.35, "strike": 0.0, "c": Color(0.55, 0.62, 0.75)},
	"snow": {"name": "Neige", "move": 0.75, "temp": -6.0, "vision": 0, "rain": 0.12, "strike": 0.0, "c": Color(0.82, 0.87, 0.95)},
	"fog": {"name": "Brouillard", "move": 0.95, "temp": -1.0, "vision": 12, "rain": 0.05, "strike": 0.0, "c": Color(0.72, 0.74, 0.76)},
	"storm": {"name": "Orage", "move": 0.85, "temp": -3.0, "vision": 18, "rain": 0.20, "strike": 0.05, "lightning": true, "c": Color(0.42, 0.45, 0.58)},
	"heat_wave": {"name": "Canicule", "move": 0.92, "temp": 14.0, "vision": 0, "rain": 0.0, "strike": 0.03, "c": Color(1.0, 0.82, 0.55)},
	"cold_snap": {"name": "Vague de froid", "move": 0.9, "temp": -16.0, "vision": 0, "rain": 0.0, "strike": 0.0, "c": Color(0.66, 0.80, 0.95)},
}

# ---------------------------------------------------------------- terrains
const SOIL := 0
const RICH := 1
const SAND := 2
const GRAVEL := 3
const MARSH := 4
const WATER := 5

const T := {
	SOIL: {"name": "Terre", "c": Color("#705a41"), "cost": 1.0, "fert": 1.0},
	RICH: {"name": "Terre riche", "c": Color("#5e4a32"), "cost": 1.0, "fert": 1.4},
	SAND: {"name": "Sable", "c": Color("#c8b788"), "cost": 1.1, "fert": 0.35},
	GRAVEL: {"name": "Gravier", "c": Color("#8d8577"), "cost": 1.0, "fert": 0.7},
	MARSH: {"name": "Marais", "c": Color("#55583c"), "cost": 2.2, "fert": 0.9},
	WATER: {"name": "Eau", "c": Color("#3b5a7a"), "cost": 0.0, "fert": 0.0},
}

# ---------------------------------------------------------------- armes à distance
## Armes : dmg = dégâts par tir, range = portée en tuiles, cd = ticks entre
## tirs, prec = précision de base (0..1), ammo = item de munitions ("" = aucune,
## arc/arbalette abstraits), tier = niveau pour l'équipement automatique,
## cost = matériaux de fabrication (vague 3), item = item d'inventaire associé.
const W_BOW := "bow"
const W_CROSSBOW := "crossbow"
const W_PISTOL := "pistol"
const W_RIFLE := "rifle"
const W_SNIPER := "sniper"
const W_GRENADE_LAUNCHER := "grenade_launcher"

const WEAPONS := {
	W_BOW: {"name": "Arc", "item": "weapon_bow", "dmg": 9.0, "range": 18.0, "cd": 55,
		"prec": 0.75, "ammo": "", "tier": 1, "cost": {WOOD: 30},
		"dmg_type": "sharp", "ap": 0.0},
	W_CROSSBOW: {"name": "Arbalète", "item": "weapon_crossbow", "dmg": 13.0, "range": 22.0,
		"cd": 75, "prec": 0.80, "ammo": "", "tier": 2, "cost": {WOOD: 45, STEEL: 5},
		"dmg_type": "sharp", "ap": 0.1},
	W_PISTOL: {"name": "Pistolet", "item": "weapon_pistol", "dmg": 11.0, "range": 16.0,
		"cd": 35, "prec": 0.72, "ammo": "ammo", "tier": 2, "cost": {STEEL: 30},
		"dmg_type": "sharp", "ap": 0.3},
	W_RIFLE: {"name": "Fusil", "item": "weapon_rifle", "dmg": 16.0, "range": 28.0,
		"cd": 65, "prec": 0.82, "ammo": "ammo", "tier": 3, "cost": {STEEL: 50, WOOD: 10},
		"dmg_type": "sharp", "ap": 0.35},
	W_SNIPER: {"name": "Fusil de précision", "item": "weapon_sniper", "dmg": 26.0,
		"range": 40.0, "cd": 110, "prec": 0.90, "ammo": "ammo", "tier": 4, "cost": {STEEL: 70},
		"dmg_type": "sharp", "ap": 0.45},
	W_GRENADE_LAUNCHER: {"name": "Lance-grenades", "item": "weapon_grenade_launcher",
		"dmg": 20.0, "range": 14.0, "cd": 120, "prec": 0.60, "ammo": "ammo", "tier": 3,
		"explode": true, "cost": {STEEL: 60}, "dmg_type": "blunt", "ap": 0.6},
}

# ---------------------------------------------------------------- types de dégâts (vague 15)
## Trois types canoniques : sharp (tranchant/perforant), blunt (contondant),
## heat (thermique). Les alias historiques (cut/bullet/bite → sharp,
## explosion → blunt) sont mappés à la volée (PawnHealth.apply_damage).
## ap = pénétration d'armure de l'arme (0..0.95) : réduit l'efficacité de
## l'armure de la partie touchée (les balles percent, les masses écrasent).
const DMG_SHARP := "sharp"
const DMG_BLUNT := "blunt"
const DMG_HEAT := "heat"
const DMG_CANON := {"cut": "sharp", "bullet": "sharp", "bite": "sharp", "explosion": "blunt"}

## Armes que les pillards peuvent laisser au sol (butin, pondérées).
const RAIDER_WEAPON_LOOT := [W_BOW, W_BOW, W_CROSSBOW, W_PISTOL, W_RIFLE]

# ---------------------------------------------------------------- objets
const WOOD := "wood"
const STONE := "stone"
const STEEL := "steel"
const RICE := "rice"
const POTATO := "potato"
const CORN := "corn"
const BERRIES := "berries"
const MEAT := "meat"
const MEAL := "meal"
const SURVIVAL := "survival_meal"
const FINE_MEAL := "fine_meal"
const LUXURY_MEAL := "luxury_meal"
const MED := "herbal_med"
const MED2 := "proper_med"
const BANDAGE := "bandage"
const ROTTEN := "rotten"    # nourriture avariée (issu de la péremption)
const SILVER := "silver"    # monnaie (utilisée par le commerce, vague 3)
const AMMO := "ammo"         # munitions des armes à feu
const MILK := "milk"         # vague 6 : production animale
const WOOL := "wool"
const EGG := "egg"
const LEATHER := "leather"
# --- vague 12 : minerais avancés, tissu de coton et carburant
const COMPONENT := "component"
const GOLD := "gold"
const JADE := "jade"
const PLASTEEL := "plasteel"
const URANIUM := "uranium"
const CHEMFUEL := "chemfuel"
const CLOTH := "cloth"
# --- vague 13 : obusiers du mortier joueur
const SHELL_HE := "shell_he"
const SHELL_INC := "shell_inc"
const SHELL_SMOKE := "shell_smoke"
# --- vague 14 : drogues (bière, herbe, psychotropes…)
const BEER := "beer"
const SMOKELEAF := "smokeleaf"
const GO_JUICE := "go_juice"
const WAKE_UP := "wake_up"
const FLAKE := "flake"
const AMBROSIA := "ambrosia"
const LUCIFERIUM := "luciferium"
const PSYCHITE_TEA := "psychite_tea"

## cat: ressource | food | meal | med | money. nutrition: remplissage de faim
## (0..1) si nourriture. rot_days: jours de fraîcheur avant pourrissement.
## qualifiable: la pile porte une qualité (armes/meubles des vagues suivantes).
## value: valeur commerciale en argent. heal: PV restaurés par un soin (méd.).
const ITEMS := {
	WOOD: {"name": "Bois", "c": Color("#a37b4a"), "stack": 75, "cat": "res", "value": 1.5},
	STONE: {"name": "Pierre", "c": Color("#9a9a92"), "stack": 75, "cat": "res", "value": 1.2},
	STEEL: {"name": "Acier", "c": Color("#aab4bd"), "stack": 75, "cat": "res", "value": 3.5},
	SILVER: {"name": "Argent", "c": Color("#c9cdd2"), "stack": 5000, "cat": "money", "value": 1.0},
	AMMO: {"name": "Munitions", "c": Color("#d8b45a"), "stack": 75, "cat": "res", "value": 2.2},
	MILK: {"name": "Lait", "c": Color("#f2f0e4"), "stack": 75, "cat": "food", "nut": 0.09, "raw": true, "rot_days": 8, "value": 2.4},
	WOOL: {"name": "Laine", "c": Color("#e8e4da"), "stack": 75, "cat": "res", "value": 3.0},
	EGG: {"name": "Œufs", "c": Color("#efe6c8"), "stack": 75, "cat": "food", "nut": 0.10, "raw": true, "rot_days": 12, "value": 2.8},
	LEATHER: {"name": "Cuir", "c": Color("#a8815a"), "stack": 75, "cat": "res", "value": 2.6},
	CLOTH: {"name": "Tissu de coton", "c": Color("#c8bea8"), "stack": 75, "cat": "res", "value": 3.0},
	# --- vague 12 : minerais avancés & carburant
	COMPONENT: {"name": "Composant", "c": Color("#c8a84e"), "stack": 75, "cat": "res", "value": 12.0},
	GOLD: {"name": "Or", "c": Color("#e8c84a"), "stack": 75, "cat": "res", "value": 8.0},
	JADE: {"name": "Jade", "c": Color("#4aa88a"), "stack": 75, "cat": "res", "value": 9.0},
	PLASTEEL: {"name": "Plasteel", "c": Color("#c8d8e8"), "stack": 75, "cat": "res", "value": 10.0},
	URANIUM: {"name": "Uranium", "c": Color("#7ac04a"), "stack": 75, "cat": "res", "value": 14.0},
	CHEMFUEL: {"name": "Carburant chimique", "c": Color("#c86a3a"), "stack": 75, "cat": "res", "value": 4.0},
	# --- vague 13 : munitions de mortier
	SHELL_HE: {"name": "Obus HE", "c": Color("#b8a26a"), "stack": 25, "cat": "res", "value": 18.0},
	SHELL_INC: {"name": "Obus incendiaire", "c": Color("#c86a3a"), "stack": 25, "cat": "res", "value": 20.0},
	SHELL_SMOKE: {"name": "Obus fumigène", "c": Color("#8a9aa8"), "stack": 25, "cat": "res", "value": 16.0},
	# --- vague 14 : drogues (cat « drug », champ drug = clé Defs.DRUGS)
	BEER: {"name": "Bière", "c": Color("#c98d3a"), "stack": 25, "cat": "drug", "value": 12.0, "drug": BEER},
	SMOKELEAF: {"name": "Herbe à fumer", "c": Color("#7aa84e"), "stack": 25, "cat": "drug", "value": 10.0, "drug": SMOKELEAF},
	GO_JUICE: {"name": "Go-juice", "c": Color("#a06ac8"), "stack": 10, "cat": "drug", "value": 55.0, "drug": GO_JUICE},
	WAKE_UP: {"name": "Wake-up", "c": Color("#d8c84a"), "stack": 10, "cat": "drug", "value": 40.0, "drug": WAKE_UP},
	FLAKE: {"name": "Flake", "c": Color("#e8e4dc"), "stack": 10, "cat": "drug", "value": 35.0, "drug": FLAKE},
	AMBROSIA: {"name": "Ambroisie", "c": Color("#f0c84a"), "stack": 10, "cat": "drug", "value": 80.0, "drug": AMBROSIA},
	LUCIFERIUM: {"name": "Luciferium", "c": Color("#c83a4a"), "stack": 5, "cat": "drug", "value": 200.0, "drug": LUCIFERIUM},
	PSYCHITE_TEA: {"name": "Thé de psychite", "c": Color("#5aa8a0"), "stack": 15, "cat": "drug", "value": 20.0, "drug": PSYCHITE_TEA},
	RICE: {"name": "Riz cru", "c": Color("#d8c27a"), "stack": 75, "cat": "food", "nut": 0.10, "raw": true, "rot_days": 30, "value": 1.8},
	POTATO: {"name": "Pomme de terre", "c": Color("#c9a874"), "stack": 75, "cat": "food", "nut": 0.11, "raw": true, "rot_days": 30, "value": 1.7},
	CORN: {"name": "Maïs", "c": Color("#e2c465"), "stack": 75, "cat": "food", "nut": 0.12, "raw": true, "rot_days": 45, "value": 1.6},
	MEAT: {"name": "Viande crue", "c": Color("#d97a6c"), "stack": 75, "cat": "food", "nut": 0.12, "raw": true, "rot_days": 6, "value": 2.2},
	BERRIES: {"name": "Baies", "c": Color("#b83a4a"), "stack": 75, "cat": "food", "nut": 0.12, "rot_days": 10, "value": 2.2},
	MEAL: {"name": "Repas simple", "c": Color("#e0cfa0"), "stack": 10, "cat": "meal", "nut": 0.85, "rot_days": 5, "value": 7.0},
	SURVIVAL: {"name": "Repas de survie", "c": Color("#dfe8ea"), "stack": 10, "cat": "meal", "nut": 0.90, "rot_days": 15, "value": 9.0},
	FINE_MEAL: {"name": "Repas fin", "c": Color("#f0dca8"), "stack": 10, "cat": "meal", "nut": 0.90, "rot_days": 5, "value": 15.0},
	LUXURY_MEAL: {"name": "Repas somptueux", "c": Color("#f6e3b0"), "stack": 10, "cat": "meal", "nut": 0.95, "rot_days": 4, "value": 30.0},
	MED: {"name": "Médecine herbale", "c": Color("#9fd3a8"), "stack": 25, "cat": "med", "rot_days": 60, "value": 9.0, "heal": 30.0},
	BANDAGE: {"name": "Bandage de fortune", "c": Color("#d8cbb0"), "stack": 25, "cat": "med", "rot_days": 90, "value": 18.0, "heal": 42.0},
	MED2: {"name": "Médecine propre", "c": Color("#e8f2ee"), "stack": 25, "cat": "med", "rot_days": 120, "value": 35.0, "heal": 55.0},
	ROTTEN: {"name": "Nourriture avariée", "c": Color("#6f7a3a"), "stack": 75, "cat": "food", "nut": 0.05, "value": 0.1},
	"bionic_part": {"name": "Prothèse bionique", "c": Color("#53a6ff"), "stack": 5, "cat": "med", "value": 140.0},
	"item_shirt_cloth": {"name": "Tunique (tissu)", "c": Color("#7a6a52"), "stack": 5, "cat": "apparel", "apparel": "shirt_cloth", "qualifiable": true, "value": 22.0},
	"item_pants_cloth": {"name": "Pantalon (tissu)", "c": Color("#5d5748"), "stack": 5, "cat": "apparel", "apparel": "pants_cloth", "qualifiable": true, "value": 20.0},
	"item_cap_leather": {"name": "Casquette (cuir)", "c": Color("#6d4a2a"), "stack": 5, "cat": "apparel", "apparel": "cap_leather", "qualifiable": true, "value": 28.0},
	"item_vest_leather": {"name": "Veste (cuir)", "c": Color("#5c3d22"), "stack": 5, "cat": "apparel", "apparel": "vest_leather", "qualifiable": true, "value": 48.0},
	"weapon_bow": {"name": "Arc", "c": Color("#8a6134"), "stack": 1, "cat": "weapon", "weapon": W_BOW, "qualifiable": true, "value": 120.0},
	"weapon_crossbow": {"name": "Arbalète", "c": Color("#6d5a2e"), "stack": 1, "cat": "weapon", "weapon": W_CROSSBOW, "qualifiable": true, "value": 220.0},
	"weapon_pistol": {"name": "Pistolet", "c": Color("#7a828e"), "stack": 1, "cat": "weapon", "weapon": W_PISTOL, "qualifiable": true, "value": 280.0},
	"weapon_rifle": {"name": "Fusil", "c": Color("#5d6672"), "stack": 1, "cat": "weapon", "weapon": W_RIFLE, "qualifiable": true, "value": 450.0},
	"weapon_sniper": {"name": "Fusil de précision", "c": Color("#4a5260"), "stack": 1, "cat": "weapon", "weapon": W_SNIPER, "qualifiable": true, "value": 700.0},
	"weapon_grenade_launcher": {"name": "Lance-grenades", "c": Color("#5a4a3a"), "stack": 1, "cat": "weapon", "weapon": W_GRENADE_LAUNCHER, "qualifiable": true, "value": 500.0},
	# --- vague 15 : armure fine & ceintures utilitaires (cat apparel, champ
	#     apparel = id Defs.APPAREL porté)
	"item_armor_plate": {"name": "Plastron d'acier", "c": Color("#8a95a2"), "stack": 3, "cat": "apparel", "apparel": "armor_plate", "qualifiable": true, "value": 180.0},
	"item_armor_helmet": {"name": "Casque d'acier", "c": Color("#7a8592"), "stack": 3, "cat": "apparel", "apparel": "armor_helmet", "qualifiable": true, "value": 120.0},
	"item_armor_legs_plate": {"name": "Grèves d'acier", "c": Color("#6a7582"), "stack": 3, "cat": "apparel", "apparel": "armor_legs_plate", "qualifiable": true, "value": 140.0},
	"item_shield_belt": {"name": "Ceinture bouclier", "c": Color("#5ac8c8"), "stack": 3, "cat": "apparel", "apparel": "shield_belt", "value": 240.0},
	"item_jump_pack": {"name": "Jump pack", "c": Color("#c88a5a"), "stack": 3, "cat": "apparel", "apparel": "jump_pack", "value": 280.0},
	"item_smokepop_belt": {"name": "Ceinture fumigène", "c": Color("#8a9aa8"), "stack": 3, "cat": "apparel", "apparel": "smokepop_belt", "value": 160.0},
	# --- vague 15 : meubles démontés (minifiables) — installs : id du bâtiment
	#     réinstallable tel quel (qualité conservée, pas de matériaux). Les ids
	#     sont des littéraux : les constantes B_* sont déclarées plus bas.
	"minified_bed": {"name": "Lit démonté", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "bed", "qualifiable": true, "value": 6.0},
	"minified_table": {"name": "Table démontée", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "table", "qualifiable": true, "value": 7.0},
	"minified_stool": {"name": "Tabouret démonté", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "stool", "qualifiable": true, "value": 2.0},
	"minified_pool": {"name": "Billard démonté", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "pool_table", "qualifiable": true, "value": 28.0},
	"minified_chess": {"name": "Échiquier démonté", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "chess_table", "qualifiable": true, "value": 16.0},
	"minified_tv": {"name": "Télévision démontée", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "tv", "qualifiable": true, "value": 26.0},
	"minified_lamp": {"name": "Lampe démontée", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "lamp", "qualifiable": true, "value": 6.0},
	"minified_sculpture": {"name": "Sculpture démontée", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "sculpture", "qualifiable": true, "value": 15.0},
	"minified_shelf": {"name": "Étagère démontée", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "shelf", "qualifiable": true, "value": 5.0},
	"minified_bed_medical": {"name": "Lit médical démonté", "c": Color("#b08060"), "stack": 1, "cat": "minified", "installs": "bed_medical", "qualifiable": true, "value": 30.0},
}

## Id de l'item minifié d'un bâtiment ("" si non minifiable).
static func minified_item_of(def_id: String) -> String:
	if not BUILDINGS.has(def_id) or not BUILDINGS[def_id].get("minifiable", false):
		return ""
	return "minified_" + def_id

# ---------------------------------------------------------------- drogues (vague 14)
## Chaque drogue : hediff temporaire appliqué, durée (jours), dépendance,
## tolérance gagnée par prise (pousse à l'overdose), chance d'overdose de base,
## gain de joie, politique d'usage automatique par défaut, hediff de sevrage.
const DRUGS := {
	BEER: {"name": "Bière", "hediff": "beer_high", "duration_days": 0.7, "addictive": false,
		"tolerance": 0.35, "overdose": 0.01, "joy": 18.0, "policy": true, "withdrawal": "withdrawal_beer"},
	SMOKELEAF: {"name": "Herbe à fumer", "hediff": "smokeleaf_high", "duration_days": 1.0, "addictive": false,
		"tolerance": 0.30, "overdose": 0.01, "joy": 22.0, "policy": true, "withdrawal": "withdrawal_smokeleaf"},
	GO_JUICE: {"name": "Go-juice", "hediff": "go_juice_high", "duration_days": 0.6, "addictive": true,
		"tolerance": 1.0, "overdose": 0.06, "joy": 5.0, "policy": false, "withdrawal": "withdrawal_go_juice"},
	WAKE_UP: {"name": "Wake-up", "hediff": "wake_up_high", "duration_days": 0.8, "addictive": true,
		"tolerance": 0.8, "overdose": 0.08, "joy": 4.0, "policy": false, "withdrawal": "withdrawal_wake_up"},
	FLAKE: {"name": "Flake", "hediff": "flake_high", "duration_days": 0.5, "addictive": true,
		"tolerance": 0.9, "overdose": 0.07, "joy": 8.0, "policy": false, "withdrawal": "withdrawal_flake"},
	AMBROSIA: {"name": "Ambroisie", "hediff": "ambrosia_high", "duration_days": 1.2, "addictive": false,
		"tolerance": 0.0, "overdose": 0.0, "joy": 30.0, "policy": true, "withdrawal": ""},
	LUCIFERIUM: {"name": "Luciferium", "hediff": "luciferium_high", "duration_days": 5.0, "addictive": true,
		"tolerance": 0.0, "overdose": 0.10, "joy": 6.0, "policy": false, "withdrawal": "withdrawal_luciferium",
		"deadly_withdrawal": true},
	PSYCHITE_TEA: {"name": "Thé de psychite", "hediff": "psychite_tea_high", "duration_days": 1.0, "addictive": true,
		"tolerance": 0.6, "overdose": 0.03, "joy": 10.0, "policy": false, "withdrawal": "withdrawal_psychite_tea"},
}

# ---------------------------------------------------------------- sols (vague 11)
## Sols construisibles, posés en plan puis bâtis (world.floor_plans) :
## move_mult multiplie le coût de déplacement du terrain, beauty compte dans la
## beauté de la salle, cleanliness est la propreté de base de la tuile (0..1),
## research gate l'entrée dans l'Architecte ("" = toujours disponible).
const FLOOR_NONE := -1
const FLOOR_WOOD := 0
const FLOOR_STONE := 1
const FLOOR_METAL := 2
const FLOOR_CARPET := 3

const FLOORS := {
	FLOOR_WOOD: {"name": "Plancher en bois", "cost": {WOOD: 4}, "move_mult": 0.85,
		"beauty": 2.0, "cleanliness": 0.9, "c": Color("#8a6134"), "research": ""},
	FLOOR_STONE: {"name": "Dalles de pierre", "cost": {STONE: 4}, "move_mult": 0.85,
		"beauty": 3.0, "cleanliness": 0.95, "c": Color("#8e8e86"), "research": ""},
	FLOOR_METAL: {"name": "Tôle métallique", "cost": {STEEL: 3}, "move_mult": 0.7,
		"beauty": 1.0, "cleanliness": 1.0, "c": Color("#aab4bd"), "research": "flooring"},
	FLOOR_CARPET: {"name": "Moquette", "cost": {WOOL: 3}, "move_mult": 0.9,
		"beauty": 6.0, "cleanliness": 1.1, "c": Color("#7a4a55"), "research": "flooring"},
}

## Types de saleté (vague 11) : posés sur une tuile, nettoyés par le métier
## Nettoyage. amt = « saleté » à retirer (work) ; cleanliness malus par tuile.
const FILTH_BLOOD := "blood"
const FILTH_VOMIT := "vomit"
const FILTH_DIRT := "dirt"
const FILTH_ASH := "ash"
const FILTH_DUNG := "dung"

const FILTH_TYPES := {
	FILTH_BLOOD: {"name": "Sang", "c": Color("#7a1414"), "amt": 20.0, "malus": 0.25},
	FILTH_VOMIT: {"name": "Vomi", "c": Color("#8a8a3a"), "amt": 25.0, "malus": 0.30},
	FILTH_DIRT: {"name": "Débris", "c": Color("#6b5a42"), "amt": 15.0, "malus": 0.15},
	FILTH_ASH: {"name": "Cendres", "c": Color("#4a4a48"), "amt": 15.0, "malus": 0.15},
	FILTH_DUNG: {"name": "Bouse", "c": Color("#5a4a2a"), "amt": 12.0, "malus": 0.20},
}

## Rôles de salle (vague 11) : assignés par le joueur depuis l'inspection de
## tuile. role_mood : bonus/malus d'humeur pour un colon qui dort/mange dans la salle.
const ROOM_ROLES := {
	"none": {"name": "Aucun rôle", "role_mood": 0.0},
	"bedroom": {"name": "Chambre", "role_mood": 3.0},
	"dorm": {"name": "Dortoir", "role_mood": -1.0},
	"dining": {"name": "Salle à manger", "role_mood": 3.0},
	"kitchen": {"name": "Cuisine", "role_mood": 0.0},
	"hospital": {"name": "Hôpital", "role_mood": 2.0},
	"lab": {"name": "Laboratoire", "role_mood": 0.0},
	"recroom": {"name": "Salle de détente", "role_mood": 2.0},
	"prison": {"name": "Prison", "role_mood": 0.0},
	"storage": {"name": "Stockage", "role_mood": -1.0},
}

# ---------------------------------------------------------------- qualité
## Helpers d'instance (et non static) : ce script est un autoload sans
## class_name, tous les appels passent par le singleton Defs — des fonctions
## static appelées via l'instance lèveraient STATIC_CALLED_ON_INSTANCE.
const QUALITY_NAMES := ["Médiocre", "Correct", "Bon", "Excellent", "Remarquable", "Légendaire"]
const QUALITY_COLORS := [Color("#9b9b9b"), Color("#c4c4c4"), Color("#7fd16e"),
	Color("#53a6ff"), Color("#c46bff"), Color("#ffd42a")]

func quality_name(q: int) -> String:
	return QUALITY_NAMES[clampi(q, 0, 5)] if q >= 0 else ""

func quality_color(q: int) -> Color:
	return QUALITY_COLORS[clampi(q, 0, 5)] if q >= 0 else Color.WHITE

# ---------------------------------------------------------------- santé : hediffs
## Modifications de santé par partie du corps. bleed: perte de PV/tick par
## point de sévérité. dps: dégâts par tick et par sévérité (maladies).
## pain: contribution à la douleur par sévérité. mood: pensée quand présent.
const HEDIFFS := {
	"wound": {"name": "Blessure", "c": Color("#c23b2e"), "bleed": 0.00003, "pain": 1.0},
	"infection": {"name": "Infection", "c": Color("#b7a24a"), "dps": 0.000012, "pain": 1.5,
		"grow": 0.00002, "mood": "sick"},
	"flu": {"name": "Grippe", "c": Color("#9db7c9"), "dps": 0.000008, "pain": 1.0,
		"grow": 0.00001, "mood": "sick"},
	"hypothermia": {"name": "Hypothermie", "c": Color("#7db4d9"), "dps": 0.00001, "pain": 0.8,
		"grow": 0.000008, "mood": "sick"},
	"heatstroke": {"name": "Coup de chaleur", "c": Color("#e08a30"), "dps": 0.00001, "pain": 0.8,
		"grow": 0.000008, "mood": "sick"},
	"food_poisoning": {"name": "Intoxication alimentaire", "c": Color("#8fae5a"), "dps": 0.000006,
		"pain": 1.2, "grow": 0.0, "mood": "sick"},
	"scar": {"name": "Cicatrice", "c": Color("#d9b9a2"), "pain": 0.3},
	"bionic": {"name": "Prothèse bionique", "c": Color("#53a6ff")},
	# --- vague 15 : brûlure (dégâts thermiques — feux, flammes)
	"burn": {"name": "Brûlure", "c": Color("#e07a3a"), "bleed": 0.000015, "pain": 1.5},
	# --- vague 14 : maladies contagieuses (duration/immunity en jours)
	"plague": {"name": "Peste", "c": Color("#8a6a3a"), "dps": 0.000014, "pain": 1.6,
		"grow": 0.000022, "mood": "sick", "duration_days": 3.0, "immunity_days": 15.0,
		"contagious": 0.35, "contagion_range": 3.5},
	"malaria": {"name": "Paludisme", "c": Color("#7a9a5a"), "dps": 0.000009, "pain": 1.2,
		"grow": 0.000012, "mood": "sick", "duration_days": 4.0, "immunity_days": 20.0},
	"sleeping_sickness": {"name": "Maladie du sommeil", "c": Color("#5a7a9a"), "dps": 0.000005,
		"pain": 0.8, "grow": 0.000008, "mood": "sick", "duration_days": 6.0, "immunity_days": 24.0,
		"work_mult": 0.7},
	"toxic_buildup": {"name": "Retombées toxiques", "c": Color("#9ab04a"), "dps": 0.00002,
		"pain": 1.0, "grow": 0.0, "mood": "sick", "duration_days": 1.0},
	# --- vague 14 : effets des drogues (move/work : multiplicateurs ;
	#     relief : douleur soulagée ; heal : PV rendus par tick)
	"beer_high": {"name": "Éméché", "c": Color("#d8a85a"), "mood": "beer_high",
		"move_mult": 0.95, "work_mult": 0.95, "relief": 0.3},
	"smokeleaf_high": {"name": "Détendu", "c": Color("#8ab86a"), "mood": "smokeleaf_high",
		"move_mult": 0.9, "work_mult": 0.88, "relief": 0.5},
	"go_juice_high": {"name": "Exalté", "c": Color("#b07ad8"), "mood": "go_juice_high",
		"move_mult": 1.35, "work_mult": 1.2, "relief": 1.0},
	"wake_up_high": {"name": "Stimulé", "c": Color("#e8d86a"), "mood": "wake_up_high",
		"work_mult": 1.25},
	"flake_high": {"name": "Planant", "c": Color("#e8e4dc"), "mood": "flake_high",
		"move_mult": 0.92, "work_mult": 0.9, "relief": 1.2},
	"ambrosia_high": {"name": "Extase", "c": Color("#f0c84a"), "mood": "ambrosia_high",
		"relief": 0.4},
	"luciferium_high": {"name": "Lucide", "c": Color("#d85a6a"), "mood": "luciferium_high",
		"heal": 0.00004},
	"psychite_tea_high": {"name": "Serein", "c": Color("#7ac8c0"), "mood": "psychite_tea_high",
		"relief": 0.6},
	# sevrages : douleur et mal-être tant que la dose manque
	"withdrawal_beer": {"name": "Manque de bière", "c": Color("#d8a85a"), "mood": "withdrawal_beer",
		"pain": 1.0, "work_mult": 0.9},
	"withdrawal_smokeleaf": {"name": "Manque d'herbe", "c": Color("#8ab86a"), "mood": "withdrawal_smokeleaf",
		"pain": 1.0, "work_mult": 0.9},
	"withdrawal_go_juice": {"name": "Manque de go-juice", "c": Color("#b07ad8"), "mood": "withdrawal_go_juice",
		"pain": 1.4, "work_mult": 0.8, "move_mult": 0.9},
	"withdrawal_wake_up": {"name": "Manque de wake-up", "c": Color("#e8d86a"), "mood": "withdrawal_wake_up",
		"pain": 1.0, "work_mult": 0.85},
	"withdrawal_flake": {"name": "Manque de flake", "c": Color("#e8e4dc"), "mood": "withdrawal_flake",
		"pain": 1.3, "work_mult": 0.85},
	"withdrawal_luciferium": {"name": "Manque de luciferium", "c": Color("#c83a4a"),
		"mood": "withdrawal_luciferium", "pain": 2.0, "work_mult": 0.6, "dps": 0.00002},
	"withdrawal_psychite_tea": {"name": "Manque de psychite", "c": Color("#7ac8c0"),
		"mood": "withdrawal_psychite_tea", "pain": 1.1, "work_mult": 0.9},
	"overdose": {"name": "Overdose", "c": Color("#e83a5a"), "dps": 0.00006, "pain": 3.0,
		"grow": 0.00001, "mood": "overdose", "duration_days": 1.0},
}

# ---------------------------------------------------------------- plantes
const P_GRASS := "grass"
const P_OAK := "oak"
const P_BIRCH := "birch"
const P_BERRY := "berry_bush"
const P_RICE := "rice"
const P_POTATO_PLANT := "potato_plant"
const P_CORN_PLANT := "corn_plant"
const P_HEAL := "healroot"
const P_COTTON := "cotton"   # vague 12 : culture de coton -> tissu
# flore des biomes
const P_PINE := "pine"
const P_SPRUCE := "spruce"
const P_PALM := "palm"
const P_ACACIA := "acacia"
const P_WILLOW := "willow"
const P_CYPRESS := "cypress"
const P_BAMBOO := "bamboo"
const P_DEAD_TREE := "dead_tree"
const P_CACTUS := "cactus"
const P_DRY_SHRUB := "dry_shrub"
const P_FERN := "fern"
const P_MUSHROOM := "mushroom"
# diversité de la flore (arbres à bois, buissons, décors herbacés)
const P_MAPLE := "maple"
const P_BEECH := "beech"
const P_LARCH := "larch"
const P_SNOW_FIR := "snow_fir"
const P_BAOBAB := "baobab"
const P_MANGROVE := "mangrove"
const P_KAPOK := "kapok"
const P_JOSHUA := "joshua"
const P_FLOWER_SHRUB := "flower_shrub"
const P_SAGUARO := "saguaro"
const P_WILDFLOWERS := "wildflowers"
const P_TALL_GRASS := "tall_grass"
const P_REEDS := "reeds"
const P_LICHEN := "lichen"

## kind: grass | tree | bush | crop | wild. days: jours pour croissance complète.
## yield: objets récoltés à maturité. blocks: bloque le passage.
## locked_node: recherche nécessaire pour semer (cultures de la vague 3).
const PLANTS := {
	P_GRASS: {"name": "Herbe", "kind": "grass", "days": 6.0, "yield": {}, "blocks": false},
	P_OAK: {"name": "Chêne", "kind": "tree", "days": 22.0, "yield": {WOOD: 32}, "blocks": false},
	P_BIRCH: {"name": "Bouleau", "kind": "tree", "days": 16.0, "yield": {WOOD: 22}, "blocks": false},
	P_BERRY: {"name": "Buisson à baies", "kind": "bush", "days": 8.0, "yield": {BERRIES: 9}, "blocks": false, "regrow": true},
	P_RICE: {"name": "Riz", "kind": "crop", "days": 4.5, "yield": {RICE: 8}, "blocks": false},
	P_POTATO_PLANT: {"name": "Pomme de terre", "kind": "crop", "days": 5.5, "yield": {POTATO: 9}, "blocks": false, "locked_node": "potato_cultivation"},
	P_CORN_PLANT: {"name": "Maïs", "kind": "crop", "days": 8.0, "yield": {CORN: 12}, "blocks": false, "locked_node": "corn_cultivation"},
	P_HEAL: {"name": "Guimauve", "kind": "wild", "days": 10.0, "yield": {MED: 2}, "blocks": false, "regrow": true},
	P_COTTON: {"name": "Coton", "kind": "crop", "days": 7.0, "yield": {CLOTH: 6}, "blocks": false, "locked_node": "cotton_cultivation"},
	# --- flore propre aux biomes (arbres : bois ; buissons/sauvages : récolte)
	P_PINE: {"name": "Pin", "kind": "tree", "days": 20.0, "yield": {WOOD: 26}, "blocks": false},
	P_SPRUCE: {"name": "Épicéa", "kind": "tree", "days": 19.0, "yield": {WOOD: 24}, "blocks": false},
	P_PALM: {"name": "Palmier", "kind": "tree", "days": 14.0, "yield": {WOOD: 18}, "blocks": false},
	P_ACACIA: {"name": "Acacia", "kind": "tree", "days": 17.0, "yield": {WOOD: 22}, "blocks": false},
	P_WILLOW: {"name": "Saule", "kind": "tree", "days": 15.0, "yield": {WOOD: 20}, "blocks": false},
	P_CYPRESS: {"name": "Cyprès chauve", "kind": "tree", "days": 21.0, "yield": {WOOD: 28}, "blocks": false},
	P_BAMBOO: {"name": "Bambou", "kind": "tree", "days": 7.0, "yield": {WOOD: 10}, "blocks": false},
	P_DEAD_TREE: {"name": "Arbre mort", "kind": "tree", "days": 10.0, "yield": {WOOD: 14}, "blocks": false},
	P_CACTUS: {"name": "Cactus", "kind": "bush", "days": 9.0, "yield": {BERRIES: 4}, "blocks": false, "regrow": true},
	P_DRY_SHRUB: {"name": "Arbuste sec", "kind": "bush", "days": 7.0, "yield": {WOOD: 3}, "blocks": false},
	P_FERN: {"name": "Fougère géante", "kind": "bush", "days": 8.0, "yield": {MED: 1}, "blocks": false, "regrow": true},
	P_MUSHROOM: {"name": "Champignons", "kind": "wild", "days": 6.0, "yield": {BERRIES: 3}, "blocks": false, "regrow": true},
	# --- diversité : arbres supplémentaires, buissons et décors (kind "grass" = herbe décorative)
	P_MAPLE: {"name": "Érable", "kind": "tree", "days": 20.0, "yield": {WOOD: 28}, "blocks": false},
	P_BEECH: {"name": "Hêtre", "kind": "tree", "days": 24.0, "yield": {WOOD: 34}, "blocks": false},
	P_LARCH: {"name": "Mélèze", "kind": "tree", "days": 19.0, "yield": {WOOD: 25}, "blocks": false},
	P_SNOW_FIR: {"name": "Sapin enneigé", "kind": "tree", "days": 21.0, "yield": {WOOD: 26}, "blocks": false},
	P_BAOBAB: {"name": "Baobab", "kind": "tree", "days": 30.0, "yield": {WOOD: 44}, "blocks": false},
	P_MANGROVE: {"name": "Palétuvier", "kind": "tree", "days": 16.0, "yield": {WOOD: 22}, "blocks": false},
	P_KAPOK: {"name": "Kapokier", "kind": "tree", "days": 26.0, "yield": {WOOD: 38}, "blocks": false},
	P_JOSHUA: {"name": "Arbre de Josué", "kind": "tree", "days": 13.0, "yield": {WOOD: 16}, "blocks": false},
	P_FLOWER_SHRUB: {"name": "Arbuste fleuri", "kind": "bush", "days": 8.0, "yield": {BERRIES: 5}, "blocks": false, "regrow": true},
	P_SAGUARO: {"name": "Saguaro", "kind": "bush", "days": 11.0, "yield": {BERRIES: 7}, "blocks": false, "regrow": true},
	P_WILDFLOWERS: {"name": "Fleurs sauvages", "kind": "grass", "days": 6.0, "yield": {}, "blocks": false},
	P_TALL_GRASS: {"name": "Hautes herbes", "kind": "grass", "days": 6.0, "yield": {}, "blocks": false},
	P_REEDS: {"name": "Roseaux", "kind": "grass", "days": 6.0, "yield": {}, "blocks": false},
	P_LICHEN: {"name": "Lichens", "kind": "grass", "days": 6.0, "yield": {}, "blocks": false},
}

# ---------------------------------------------------------------- bâtiments
const ROCK := "rock"
const ORE_STEEL := "ore_steel"
const B_WALL_WOOD := "wall_wood"
const B_WALL_STONE := "wall_stone"
const B_DOOR := "door"
const B_BED := "bed"
const B_BED_PRISON := "bed_prison"
const B_FIRE := "campfire"
const B_TABLE := "table"
const B_STOOL := "stool"
const B_POOL := "pool_table"
const B_CHESS := "chess_table"
const B_TV := "tv"
const B_RESEARCH := "research_bench"
const B_SARCOPHAGUS := "sarcophagus"   # ruine ancienne fouillable (vague 4)
const B_CABLE := "cable"               # vague 5 : électricité
const B_GENERATOR := "generator"
const B_WIND := "wind_turbine"
const B_BATTERY := "battery"
const B_LAMP := "lamp"
const B_DOOR_AUTO := "door_auto"
const B_HEATER := "heater"
const B_COOLER := "cooler"
const B_FRIDGE := "fridge"
const B_TURRET := "turret"
const B_HYDRO := "hydroponics_basin"
const B_FENCE := "fence"           # vague 6 : enclos
const B_FENCE_GATE := "fence_gate"
const B_HIVE := "hive"              # vague 7 : ruche d'insectes
const B_SCULPTURE := "sculpture"    # vague 9 : sculpture décorative (beauté)
# --- vague 12 : minage profond, géothermie et hydraulique
const B_GROUND_SCANNER := "ground_scanner"
const B_DEEP_DRILL := "deep_drill"
const B_LONG_SCANNER := "long_scanner"
const B_MOISTURE_PUMP := "moisture_pump"
const B_BRIDGE := "bridge"
const B_WATERMILL := "watermill"
const B_STEAM_TURBINE := "steam_turbine"
# --- vague 13 : défense active (pièges IED, mortier, éteigneur, console de comms)
const B_IED_INCENDIARY := "ied_incendiary"
const B_IED_EMP := "ied_emp"
const B_IED_FIREFOAM := "ied_firefoam"
const B_IED_ANTIGRAIN := "ied_antigrain"
const B_IED_SMOKE := "ied_smoke"
const B_MORTAR := "mortar"
const B_FIREFOAM_POPPER := "firefoam_popper"
const B_COMMS_CONSOLE := "comms_console"
# --- vague 15 : QoL (étagère, lit médical, moniteur, ventilation)
const B_SHELF := "shelf"
const B_BED_MEDICAL := "bed_medical"
const B_VITALS_MONITOR := "vitals_monitor"
const B_VENT := "vent"
const BIONIC_PART := "bionic_part"
const APPAREL_SHIRT := "item_shirt_cloth"
const APPAREL_PANTS := "item_pants_cloth"
const APPAREL_CAP := "item_cap_leather"
const APPAREL_VEST := "item_vest_leather"

## cat: structure | mobilier | naturel. work: ticks de base pour construire/miner.
## mine: se mine (naturel). yield: ce que le minage rapporte.
const BUILDINGS := {
	ROCK: {"name": "Roche", "cat": "naturel", "hp": 200, "blocks": true, "mine": true, "work": 500, "yield": {STONE: 45}, "c": Color("#6f6f68")},
	ORE_STEEL: {"name": "Acier compacté", "cat": "naturel", "hp": 200, "blocks": true, "mine": true, "work": 700, "yield": {STEEL: 38}, "c": Color("#8f9aa6")},
	B_WALL_WOOD: {"name": "Mur en bois", "cat": "structure", "hp": 150, "blocks": true, "work": 180, "cost": {WOOD: 5}, "c": Color("#8a6134")},
	B_WALL_STONE: {"name": "Mur de pierre", "cat": "structure", "hp": 320, "blocks": true, "work": 320, "cost": {STONE: 5}, "c": Color("#8e8e86")},
	B_DOOR: {"name": "Porte", "cat": "structure", "hp": 120, "blocks": false, "door": true, "work": 200, "cost": {WOOD: 4}, "c": Color("#7a5a30")},
	B_BED: {"name": "Lit", "cat": "mobilier", "hp": 90, "blocks": false, "bed": true, "qualifiable": true, "beauty": 5.0, "work": 260, "cost": {WOOD: 8}, "minifiable": true, "c": Color("#b03030")},
	B_BED_PRISON: {"name": "Lit de prison", "cat": "mobilier", "hp": 90, "blocks": false, "bed": true, "prison": true, "work": 300, "cost": {WOOD: 10, STONE: 4}, "c": Color("#c06a20")},
	B_FIRE: {"name": "Feu de camp", "cat": "mobilier", "hp": 80, "blocks": false, "fire": true, "cook": true, "work": 150, "cost": {WOOD: 2}, "c": Color("#e08a30")},
	B_TABLE: {"name": "Table", "cat": "mobilier", "hp": 100, "blocks": false, "qualifiable": true, "beauty": 4.0, "table": true, "work": 300, "cost": {WOOD: 8}, "minifiable": true, "c": Color("#9a713d")},
	B_STOOL: {"name": "Tabouret", "cat": "mobilier", "hp": 60, "blocks": false, "qualifiable": true, "beauty": 2.0, "work": 120, "cost": {WOOD: 2}, "minifiable": true, "c": Color("#8a6134")},
	B_POOL: {"name": "Table de billard", "cat": "mobilier", "hp": 90, "blocks": false, "joy": true, "joy_rate": 0.011, "thought": "played_pool", "qualifiable": true, "beauty": 10.0, "work": 420, "cost": {WOOD: 30}, "minifiable": true, "c": Color("#2e7d4f"), "locked_node": "recreation_room"},
	B_CHESS: {"name": "Échiquier", "cat": "mobilier", "hp": 70, "blocks": false, "joy": true, "joy_rate": 0.009, "thought": "played_chess", "qualifiable": true, "beauty": 7.0, "work": 300, "cost": {WOOD: 12, STONE: 4}, "minifiable": true, "c": Color("#c8c2b4")},
	B_TV: {"name": "Télévision", "cat": "mobilier", "hp": 60, "blocks": false, "joy": true, "joy_rate": 0.013, "thought": "watched_tv", "qualifiable": true, "beauty": 8.0, "work": 380, "cost": {STEEL: 25, WOOD: 6}, "minifiable": true, "c": Color("#4a4e55"), "locked_node": "basic_electronics"},
	B_RESEARCH: {"name": "Banc de recherche", "cat": "mobilier", "hp": 100, "blocks": false, "research": true, "work": 900, "cost": {WOOD: 30, STONE: 10}, "c": Color("#7a6a9a")},
	B_SARCOPHAGUS: {"name": "Sarcophage ancien", "cat": "mobilier", "hp": 100, "blocks": false,
		"loot": true, "ruin": true, "work": 420, "c": Color("#5a5348")},
	# --- vague 5 : électricité (power : {produce|consume|battery|cable},
	#     peut se combiner avec door/light/turret/hydro pour les comportements)
	B_CABLE: {"name": "Câble électrique", "cat": "structure", "hp": 60, "blocks": false,
		"work": 40, "cost": {STEEL: 1}, "power": {"cable": true}, "c": Color("#4c5668"),
		"locked_node": "basic_electricity"},
	B_GENERATOR: {"name": "Générateur à bois", "cat": "structure", "hp": 100, "blocks": true,
		"work": 800, "cost": {STEEL: 20}, "power": {"produce": 1000}, "fuel_max": 25.0,
		"fuel_item": WOOD, "c": Color("#a8845a"), "locked_node": "basic_electricity"},
	B_WIND: {"name": "Éolienne", "cat": "structure", "hp": 120, "blocks": true,
		"work": 1200, "cost": {STEEL: 40, WOOD: 15}, "power": {"produce": 400},
		"c": Color("#cdd8e2"), "locked_node": "basic_electricity"},
	B_BATTERY: {"name": "Accumulateur", "cat": "structure", "hp": 80, "blocks": true,
		"work": 500, "cost": {STEEL: 25}, "power": {"battery": 2000}, "c": Color("#3e4e56"),
		"locked_node": "batteries"},
	B_LAMP: {"name": "Lampe", "cat": "mobilier", "hp": 40, "blocks": false,
		"work": 150, "cost": {STEEL: 6}, "power": {"consume": 30, "light": true},
		"minifiable": true, "c": Color("#e8d890"), "locked_node": "basic_electricity"},
	B_DOOR_AUTO: {"name": "Porte automatique", "cat": "structure", "hp": 120, "blocks": false,
		"door": true, "work": 260, "cost": {WOOD: 4, STEEL: 2},
		"power": {"consume": 10}, "c": Color("#6a7a86"), "locked_node": "basic_electricity"},
	B_HEATER: {"name": "Chauffage", "cat": "structure", "hp": 70, "blocks": true,
		"work": 300, "cost": {STEEL: 12, WOOD: 8}, "power": {"consume": 80},
		"c": Color("#d07a4a"), "locked_node": "basic_electricity"},
	B_COOLER: {"name": "Climatiseur", "cat": "structure", "hp": 70, "blocks": true,
		"work": 300, "cost": {STEEL: 15}, "power": {"consume": 100},
		"c": Color("#6ab0c8"), "locked_node": "refrigeration"},
	B_FRIDGE: {"name": "Réfrigérateur", "cat": "structure", "hp": 90, "blocks": true,
		"work": 600, "cost": {STEEL: 30, WOOD: 10}, "power": {"consume": 120},
		"c": Color("#d8e2e8"), "locked_node": "refrigeration"},
	B_TURRET: {"name": "Tourelle automatique", "cat": "structure", "hp": 140, "blocks": true,
		"work": 700, "cost": {STEEL: 45}, "power": {"consume": 150, "turret": true},
		"range": 9.0, "dmg": 14.0, "cd": 80, "prec": 0.72, "ammo_max": 40, "ammo_item": AMMO,
		"c": Color("#7a8a96"), "locked_node": "powered_defense"},
	B_HYDRO: {"name": "Bassin hydroponique", "cat": "structure", "hp": 80, "blocks": true,
		"work": 400, "cost": {STEEL: 20, WOOD: 10}, "power": {"consume": 60},
		"hydro": true, "c": Color("#5aa89a"), "locked_node": "hydroponics"},
	# --- vague 6 : enclos à bétail (fence bloque tout sauf la porte ; les
	#     animaux apprivoisés restent dans les zones d'enclos par eux-mêmes)
	B_FENCE: {"name": "Clôture", "cat": "structure", "hp": 65, "blocks": true,
		"work": 60, "cost": {WOOD: 2}, "c": Color("#9a7a4e"), "fence": true},
	B_FENCE_GATE: {"name": "Porte de clôture", "cat": "structure", "hp": 60,
		"blocks": false, "door": true, "work": 90, "cost": {WOOD: 3},
		"c": Color("#8a6a40"), "fence": true},
	# --- vague 7 : ruche d'insectes (spawn par infestation, indestructible au
	#     minage — on la détruit au combat)
	B_HIVE: {"name": "Ruche d'insectes", "cat": "naturel", "hp": 180, "blocks": true,
		"work": 900, "hive": true, "c": Color("#c8b46a"), "insect": true},
	B_SCULPTURE: {"name": "Sculpture", "cat": "mobilier", "hp": 110, "blocks": false,
		"work": 550, "cost": {STONE: 12, WOOD: 8}, "qualifiable": true, "beauty": 18.0,
		"minifiable": true, "c": Color("#c8bea8")},
	# --- vague 15 : QoL — étagère, lit médical, moniteur de vitaux.
	#     shelf : 3 piles par tuile ; medical : salle hôpital (soins ×1.5) ;
	#     monitor : adjacent à un lit médical et alimenté → soins ×2.
	B_SHELF: {"name": "Étagère", "cat": "mobilier", "hp": 80, "blocks": false,
		"shelf": true, "qualifiable": true, "beauty": 3.0, "work": 220,
		"cost": {WOOD: 6}, "minifiable": true, "c": Color("#8a6134")},
	B_BED_MEDICAL: {"name": "Lit médical", "cat": "mobilier", "hp": 100, "blocks": false,
		"bed": true, "medical": true, "qualifiable": true, "beauty": 4.0,
		"work": 420, "cost": {WOOD: 12, STEEL: 6, COMPONENT: 1}, "minifiable": true,
		"c": Color("#d8e8e8"), "locked_node": "hospital"},
	B_VITALS_MONITOR: {"name": "Moniteur de vitaux", "cat": "mobilier", "hp": 70, "blocks": false,
		"medical": true, "work": 480, "cost": {STEEL: 20, COMPONENT: 3},
		"power": {"consume": 30, "monitor": true}, "c": Color("#7ac8c8"),
		"locked_node": "hospital"},
	B_VENT: {"name": "Ventilation", "cat": "structure", "hp": 50, "blocks": false,
		"vent": true, "work": 180, "cost": {STEEL: 8, COMPONENT: 1},
		"power": {"consume": 20}, "c": Color("#a8b0b8"), "locked_node": "basic_electricity"},
	# --- vague 12 : minage profond, géothermie et hydraulique.
	#     scan_ground/scan_long/drill/moisture/watermill/geothermal : marqueurs
	#     de comportement lus par Game._deep_tick et PowerGrid.
	B_GROUND_SCANNER: {"name": "Scanner géologique", "cat": "structure", "hp": 100, "blocks": true,
		"work": 700, "cost": {STEEL: 30, COMPONENT: 4}, "power": {"consume": 120, "scan_ground": true},
		"c": Color("#6a8aa8"), "locked_node": "deep_mining"},
	B_DEEP_DRILL: {"name": "Foreuse profonde", "cat": "structure", "hp": 140, "blocks": true,
		"work": 900, "cost": {STEEL: 50, COMPONENT: 6}, "power": {"consume": 200, "drill": true},
		"c": Color("#a8845a"), "locked_node": "deep_mining"},
	B_LONG_SCANNER: {"name": "Scanner longue portée", "cat": "structure", "hp": 100, "blocks": true,
		"work": 800, "cost": {STEEL: 40, COMPONENT: 6}, "power": {"consume": 150, "scan_long": true},
		"c": Color("#5a7ac8"), "locked_node": "advanced_minerals"},
	B_MOISTURE_PUMP: {"name": "Pompe à humidité", "cat": "structure", "hp": 90, "blocks": true,
		"work": 700, "cost": {STEEL: 30, COMPONENT: 3}, "power": {"consume": 100, "moisture": true},
		"c": Color("#5aa89a"), "locked_node": "hydraulics"},
	B_BRIDGE: {"name": "Pont", "cat": "structure", "hp": 100, "blocks": false,
		"bridge": true, "work": 240, "cost": {WOOD: 4}, "c": Color("#9a713d"),
		"locked_node": "hydraulics"},
	B_WATERMILL: {"name": "Moulin à eau", "cat": "structure", "hp": 120, "blocks": true,
		"work": 900, "cost": {STEEL: 35, WOOD: 20}, "power": {"produce": 600, "watermill": true},
		"c": Color("#8aa8c8"), "locked_node": "hydraulics"},
	B_STEAM_TURBINE: {"name": "Turbine géothermique", "cat": "structure", "hp": 160, "blocks": true,
		"work": 1000, "cost": {STEEL: 60, COMPONENT: 8}, "power": {"produce": 1200, "geothermal": true},
		"c": Color("#d8b06a"), "locked_node": "geothermal_energy"},
	# --- vague 13 : défense active. Les pièges (trap) sont posés au sol, armés à
	#     la construction, invisibles pour l'IA ennemie et à usage unique.
	B_IED_INCENDIARY: {"name": "Piège IED incendiaire", "cat": "structure", "hp": 40, "blocks": false,
		"work": 180, "cost": {COMPONENT: 1, STEEL: 4, CHEMFUEL: 2}, "trap": true, "trap_kind": "incendiary",
		"c": Color("#b04a2a"), "locked_node": "ied_traps"},
	B_IED_EMP: {"name": "Piège IED EMP", "cat": "structure", "hp": 40, "blocks": false,
		"work": 200, "cost": {COMPONENT: 2, STEEL: 4}, "trap": true, "trap_kind": "emp",
		"c": Color("#6a8ac8"), "locked_node": "ied_traps"},
	B_IED_FIREFOAM: {"name": "Piège IED à mousse", "cat": "structure", "hp": 40, "blocks": false,
		"work": 180, "cost": {COMPONENT: 1, STEEL: 3, CHEMFUEL: 2}, "trap": true, "trap_kind": "firefoam",
		"c": Color("#7ac0c8"), "locked_node": "ied_traps"},
	B_IED_ANTIGRAIN: {"name": "Piège IED antigrain", "cat": "structure", "hp": 50, "blocks": false,
		"work": 320, "cost": {COMPONENT: 3, URANIUM: 2, STEEL: 6}, "trap": true, "trap_kind": "antigrain",
		"c": Color("#c8c86a"), "locked_node": "ied_traps"},
	B_IED_SMOKE: {"name": "Piège IED fumigène", "cat": "structure", "hp": 40, "blocks": false,
		"work": 160, "cost": {COMPONENT: 1, STEEL: 2, CHEMFUEL: 1}, "trap": true, "trap_kind": "smoke",
		"c": Color("#8a9aa8"), "locked_node": "ied_traps"},
	B_MORTAR: {"name": "Mortier", "cat": "structure", "hp": 140, "blocks": true,
		"work": 900, "cost": {STEEL: 50, COMPONENT: 5}, "mortar": true, "range_min": 15.0,
		"range_max": 80.0, "shell_item": SHELL_HE, "shell_max": 15,
		"c": Color("#6a7264"), "locked_node": "mortars"},
	B_FIREFOAM_POPPER: {"name": "Éteigneur à mousse", "cat": "structure", "hp": 90, "blocks": true,
		"work": 500, "cost": {STEEL: 25, COMPONENT: 3}, "power": {"consume": 20, "popper": true},
		"foam_max": 3, "foam_item": COMPONENT, "c": Color("#7ac0c8"), "locked_node": "firefoam"},
	B_COMMS_CONSOLE: {"name": "Console de comms", "cat": "structure", "hp": 100, "blocks": true,
		"work": 700, "cost": {STEEL: 35, COMPONENT: 6}, "power": {"consume": 40, "comms": true},
		"c": Color("#8a9ac8"), "locked_node": "comms_console"},
}

## Butin possible d'un sarcophage fouillé (chance indépendante par entrée).
const RUIN_LOOT := [
	{SILVER: [30, 80], "chance": 1.0},
	{STEEL: [15, 40], "chance": 0.6},
	{MED: [2, 6], "chance": 0.5},
	{AMMO: [15, 35], "chance": 0.4},
	{MED2: [1, 3], "chance": 0.18},
]
const RUIN_TRAP_CHANCE := 0.18   # piège ancien : explosion à la fouille

## Bâtiments proposés dans le menu Architecte, par catégorie.
## (hud filtre par recherche : locked_node non débloqué → grisé/absent.)
const BUILD_MENU := [
	{"label": "Structure", "items": [B_WALL_WOOD, B_WALL_STONE, B_DOOR, B_DOOR_AUTO, B_FENCE, B_FENCE_GATE]},
	{"label": "Sols", "items": [], "floors": [FLOOR_WOOD, FLOOR_STONE, FLOOR_METAL, FLOOR_CARPET]},
	{"label": "Mobilier", "items": [B_BED, B_BED_PRISON, B_TABLE, B_STOOL, B_FIRE, B_POOL, B_CHESS, B_TV, B_LAMP, B_SCULPTURE,
		B_SHELF, B_BED_MEDICAL, B_VITALS_MONITOR]},
	{"label": "Production", "items": [B_RESEARCH]},
	{"label": "Électricité", "items": [B_CABLE, B_GENERATOR, B_WIND, B_BATTERY, B_HEATER,
		B_COOLER, B_FRIDGE, B_TURRET, B_HYDRO, B_VENT]},
	{"label": "Minage & Énergie", "items": [B_GROUND_SCANNER, B_DEEP_DRILL, B_LONG_SCANNER,
		B_STEAM_TURBINE, B_WATERMILL, B_MOISTURE_PUMP, B_BRIDGE]},
	{"label": "Défense", "items": [B_IED_INCENDIARY, B_IED_EMP, B_IED_FIREFOAM, B_IED_ANTIGRAIN,
		B_IED_SMOKE, B_MORTAR, B_FIREFOAM_POPPER, B_COMMS_CONSOLE]},
]

# ---------------------------------------------------------------- compétences & métiers
const SK_BUILD := "construction"
const SK_MINE := "mining"
const SK_PLANT := "plants"
const SK_COOK := "cooking"
const SK_MELEE := "melee"
const SK_SHOOT := "shooting"
const SK_MED := "medicine"
const SK_INTELLECT := "intellectual"
const SK_ANIMALS := "animals"

const SKILLS := {
	SK_BUILD: "Construction",
	SK_MINE: "Minage",
	SK_PLANT: "Plantes",
	SK_COOK: "Cuisine",
	SK_MELEE: "Mêlée",
	SK_SHOOT: "Tir",
	SK_MED: "Médecine",
	SK_INTELLECT: "Intellect",
	SK_ANIMALS: "Animaux",
}

## Métiers (onglet Travail). skill: compétence utilisée (null = aucune).
const WORK_HAUL := "hauling"
const WORK_BUILD := "construction"
const WORK_GROW := "growing"
const WORK_CUT := "cutting"
const WORK_MINE := "mining"
const WORK_COOK := "cooking"
const WORK_HUNT := "hunting"
const WORK_DOCTOR := "doctoring"
const WORK_DEFENSE := "defense"
const WORK_CRAFT := "crafting"
const WORK_RESEARCH := "researching"
const WORK_FIREFIGHT := "firefighting"
const WORK_ANIMALS := "handling"
const WORK_CLEAN := "cleaning"   # vague 11 : nettoyage des saletés
const WORK_DRILL := "deep_drilling"   # vague 12 : forage à la foreuse profonde

const WORKS := {
	WORK_DEFENSE: {"name": "Défense", "skill": SK_MELEE},
	WORK_DOCTOR: {"name": "Médecine", "skill": SK_MED},
	WORK_FIREFIGHT: {"name": "Lutte anti-incendie", "skill": null},
	WORK_HAUL: {"name": "Manutention", "skill": null},
	WORK_CLEAN: {"name": "Nettoyage", "skill": null},
	WORK_BUILD: {"name": "Construction", "skill": SK_BUILD},
	WORK_GROW: {"name": "Agriculture", "skill": SK_PLANT},
	WORK_CUT: {"name": "Coupe", "skill": SK_PLANT},
	WORK_MINE: {"name": "Minage", "skill": SK_MINE},
	WORK_DRILL: {"name": "Forage profond", "skill": SK_MINE},
	WORK_COOK: {"name": "Cuisine", "skill": SK_COOK},
	WORK_RESEARCH: {"name": "Recherche", "skill": SK_INTELLECT},
	WORK_CRAFT: {"name": "Fabrication", "skill": SK_BUILD},
	WORK_HUNT: {"name": "Chasse", "skill": SK_SHOOT},
	WORK_ANIMALS: {"name": "Animaux", "skill": SK_ANIMALS},
}

## Ordre de vérification : la défense passe en premier à priorité égale, et
## la lutte anti-incendie avant tout le reste (comme RimWorld).
const WORK_ORDER := [WORK_DEFENSE, WORK_DOCTOR, WORK_FIREFIGHT, WORK_HAUL, WORK_CLEAN,
	WORK_BUILD, WORK_GROW, WORK_CUT, WORK_MINE, WORK_DRILL, WORK_COOK, WORK_RESEARCH, WORK_CRAFT,
	WORK_HUNT, WORK_ANIMALS]

# ---------------------------------------------------------------- recettes (bills)
## Fabrication aux postes de travail (bills). bench: bâtiment requis,
## skill: compétence progressée, work: ticks de base, in/out: ingrédients et
## produits, requires: nœud de recherche, qualifiable: la sortie porte une
## qualité (f(compétence + inspiration)).
const RECIPES := {
	"meal": {"name": "Repas simple (riz)", "bench": B_FIRE, "skill": SK_COOK,
		"work": 650.0, "in": {RICE: 3}, "out": {MEAL: 1}},
	"meal_meat": {"name": "Repas simple (viande)", "bench": B_FIRE, "skill": SK_COOK,
		"work": 650.0, "in": {MEAT: 3}, "out": {MEAL: 1}},
	"survival_meal": {"name": "Repas de survie", "bench": B_FIRE, "skill": SK_COOK,
		"work": 800.0, "in": {RICE: 5}, "out": {SURVIVAL: 1}, "requires": "packaged_meals"},
	"fine_meal": {"name": "Repas fin", "bench": B_FIRE, "skill": SK_COOK,
		"work": 900.0, "in": {MEAL: 1, BERRIES: 2}, "out": {FINE_MEAL: 1}, "requires": "fine_cooking"},
	"luxury_meal": {"name": "Repas somptueux", "bench": B_FIRE, "skill": SK_COOK,
		"work": 1400.0, "in": {FINE_MEAL: 1, BERRIES: 3}, "out": {LUXURY_MEAL: 1}, "requires": "lavish_cooking"},
	"bandage": {"name": "Bandage de fortune", "bench": B_TABLE, "skill": SK_MED,
		"work": 700.0, "in": {MED: 1, BERRIES: 2}, "out": {BANDAGE: 1}, "requires": "bandage_making"},
	"proper_medicine": {"name": "Médecine propre", "bench": B_TABLE, "skill": SK_MED,
		"work": 1200.0, "in": {MED: 2, BERRIES: 3}, "out": {MED2: 1}, "requires": "industrial_medicine"},
	"ammo": {"name": "Munitions (×10)", "bench": B_TABLE, "skill": SK_BUILD,
		"work": 450.0, "in": {STEEL: 2}, "out": {AMMO: 10}, "requires": "gunsmithing"},
	"bow": {"name": "Arc", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 900.0, "in": {WOOD: 30}, "out": {"weapon_bow": 1}, "requires": "bowmaking"},
	"crossbow": {"name": "Arbalète", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 1200.0, "in": {WOOD: 45, STEEL: 5}, "out": {"weapon_crossbow": 1}, "requires": "crossbow_making"},
	"pistol": {"name": "Pistolet", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 1400.0, "in": {STEEL: 30}, "out": {"weapon_pistol": 1}, "requires": "gunsmithing"},
	"rifle": {"name": "Fusil", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 1800.0, "in": {STEEL: 50, WOOD: 10}, "out": {"weapon_rifle": 1}, "requires": "advanced_gunsmithing"},
	"sniper": {"name": "Fusil de précision", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 2200.0, "in": {STEEL: 70}, "out": {"weapon_sniper": 1}, "requires": "sniper_optics"},
	"grenade_launcher": {"name": "Lance-grenades", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 2000.0, "in": {STEEL: 60}, "out": {"weapon_grenade_launcher": 1}, "requires": "advanced_gunsmithing"},
	# couture & prothèses (vague 9)
	"tailor_shirt": {"name": "Tunique en laine", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 600.0, "in": {WOOL: 6}, "out": {APPAREL_SHIRT: 1}},
	"tailor_pants": {"name": "Pantalon en laine", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 550.0, "in": {WOOL: 5}, "out": {APPAREL_PANTS: 1}},
	"tailor_cap": {"name": "Casquette en cuir", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 500.0, "in": {LEATHER: 5}, "out": {APPAREL_CAP: 1}},
	"tailor_vest": {"name": "Veste en cuir", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 900.0, "in": {LEATHER: 10}, "out": {APPAREL_VEST: 1}},
	"tailor_shirt_cloth": {"name": "Tunique en coton", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 600.0, "in": {CLOTH: 6}, "out": {APPAREL_SHIRT: 1}, "requires": "cotton_cultivation"},
	"tailor_pants_cloth": {"name": "Pantalon en coton", "bench": B_TABLE, "skill": SK_BUILD, "qualifiable": true,
		"work": 550.0, "in": {CLOTH: 5}, "out": {APPAREL_PANTS: 1}, "requires": "cotton_cultivation"},
	"craft_bionic": {"name": "Prothèse bionique", "bench": B_TABLE, "skill": SK_INTELLECT,
		"work": 1600.0, "in": {STEEL: 25, MED2: 1}, "out": {BIONIC_PART: 1}, "requires": "industrial_medicine"},
	# --- vague 13 : obusiers de mortier (tir indirect)
	"shell_he": {"name": "Obus HE", "bench": B_TABLE, "skill": SK_BUILD,
		"work": 500.0, "in": {STEEL: 3, CHEMFUEL: 1}, "out": {SHELL_HE: 1}, "requires": "mortars"},
	"shell_inc": {"name": "Obus incendiaire", "bench": B_TABLE, "skill": SK_BUILD,
		"work": 550.0, "in": {STEEL: 3, CHEMFUEL: 2}, "out": {SHELL_INC: 1}, "requires": "mortars"},
	"shell_smoke": {"name": "Obus fumigène", "bench": B_TABLE, "skill": SK_BUILD,
		"work": 450.0, "in": {STEEL: 3, CHEMFUEL: 1}, "out": {SHELL_SMOKE: 1}, "requires": "mortars"},
	# --- vague 14 : drogues (laboratoire de fortune : table + herbes/carburant)
	"brew_beer": {"name": "Bière de baies", "bench": B_TABLE, "skill": SK_COOK,
		"work": 700.0, "in": {BERRIES: 4}, "out": {BEER: 2}, "requires": "drug_production"},
	"smokeleaf_joint": {"name": "Herbe à fumer", "bench": B_TABLE, "skill": SK_PLANT,
		"work": 600.0, "in": {MED: 1, BERRIES: 1}, "out": {SMOKELEAF: 2}, "requires": "drug_production"},
	"go_juice": {"name": "Go-juice", "bench": B_TABLE, "skill": SK_MED,
		"work": 900.0, "in": {CHEMFUEL: 2, MED: 1}, "out": {GO_JUICE: 1}, "requires": "drug_production"},
	"wake_up": {"name": "Wake-up", "bench": B_TABLE, "skill": SK_MED,
		"work": 800.0, "in": {CHEMFUEL: 1, MED: 1}, "out": {WAKE_UP: 1}, "requires": "drug_production"},
	"flake": {"name": "Flake", "bench": B_TABLE, "skill": SK_MED,
		"work": 750.0, "in": {CHEMFUEL: 2, MED: 1}, "out": {FLAKE: 1}, "requires": "drug_production"},
	"psychite_tea": {"name": "Thé de psychite", "bench": B_TABLE, "skill": SK_PLANT,
		"work": 700.0, "in": {BERRIES: 2, MED: 1}, "out": {PSYCHITE_TEA: 1}, "requires": "drug_production"},
	"craft_luciferium": {"name": "Luciferium", "bench": B_TABLE, "skill": SK_MED,
		"work": 2000.0, "in": {COMPONENT: 2, PLASTEEL: 1, MED2: 1}, "out": {LUCIFERIUM: 1},
		"requires": "advanced_drugs"},
	# --- vague 15 : armure fine & ceintures utilitaires
	"craft_armor_plate": {"name": "Plastron d'acier", "bench": B_TABLE, "skill": SK_BUILD,
		"qualifiable": true, "work": 1400.0, "in": {STEEL: 40, COMPONENT: 2},
		"out": {"item_armor_plate": 1}, "requires": "plate_armor"},
	"craft_armor_helmet": {"name": "Casque d'acier", "bench": B_TABLE, "skill": SK_BUILD,
		"qualifiable": true, "work": 1000.0, "in": {STEEL: 25},
		"out": {"item_armor_helmet": 1}, "requires": "plate_armor"},
	"craft_armor_legs": {"name": "Grèves d'acier", "bench": B_TABLE, "skill": SK_BUILD,
		"qualifiable": true, "work": 1100.0, "in": {STEEL: 30},
		"out": {"item_armor_legs_plate": 1}, "requires": "plate_armor"},
	"craft_shield_belt": {"name": "Ceinture bouclier", "bench": B_TABLE, "skill": SK_BUILD,
		"work": 1300.0, "in": {STEEL: 15, COMPONENT: 3},
		"out": {"item_shield_belt": 1}, "requires": "utility_belts"},
	"craft_jump_pack": {"name": "Jump pack", "bench": B_TABLE, "skill": SK_BUILD,
		"work": 1500.0, "in": {STEEL: 20, COMPONENT: 4, CHEMFUEL: 2},
		"out": {"item_jump_pack": 1}, "requires": "utility_belts"},
	"craft_smokepop_belt": {"name": "Ceinture fumigène", "bench": B_TABLE, "skill": SK_BUILD,
		"work": 900.0, "in": {STEEL: 10, COMPONENT: 2, CHEMFUEL: 4},
		"out": {"item_smokepop_belt": 1}, "requires": "utility_belts"},
}

# ---------------------------------------------------------------- recherche
## Arbre condensé (~22 nœuds en 7 branches) : coût en points de travail
## Intellect. requires: prérequis ; la branche Électricité gate les
## bâtiments de la vague 5 (déverrouillage automatique à leur arrivée).
const RESEARCH_TREE := {
	# Cuisine
	"fine_cooking": {"name": "Cuisine raffinée", "branch": "Cuisine", "cost": 900,
		"desc": "Repas fins qui remontent le moral (+12)."},
	"lavish_cooking": {"name": "Gastronomie", "branch": "Cuisine", "cost": 2200,
		"requires": ["fine_cooking"], "desc": "Repas somptueux (+20 d'humeur)."},
	"packaged_meals": {"name": "Conservation", "branch": "Cuisine", "cost": 1500,
		"desc": "Repas de survie à longue conservation (15 j)."},
	# Agriculture
	"potato_cultivation": {"name": "Pomme de terre", "branch": "Agriculture", "cost": 800,
		"desc": "Nouvelle culture robuste."},
	"corn_cultivation": {"name": "Maïs", "branch": "Agriculture", "cost": 1400,
		"requires": ["potato_cultivation"], "desc": "Culture lente mais généreuse."},
	"fertilization": {"name": "Fertilisation", "branch": "Agriculture", "cost": 2400,
		"requires": ["corn_cultivation"], "desc": "Les cultures poussent 15 % plus vite."},
	"cotton_cultivation": {"name": "Coton", "branch": "Agriculture", "cost": 1000,
		"requires": ["potato_cultivation"], "desc": "Coton : tissu pour la couture."},
	# Médecine
	"bandage_making": {"name": "Pansements", "branch": "Médecine", "cost": 1000,
		"desc": "Bandages de fortune : soins à 42 PV."},
	"industrial_medicine": {"name": "Médecine industrielle", "branch": "Médecine", "cost": 2400,
		"requires": ["bandage_making"], "desc": "Médecine propre : soins à 55 PV."},
	# Hôpital (vague 15)
	"hospital": {"name": "Salle d'hôpital", "branch": "Médecine", "cost": 2800,
		"requires": ["industrial_medicine"], "desc": "Lit médical et moniteur de vitaux : soins jusqu'à ×2 en salle d'hôpital propre."},
	# Drogues (vague 14)
	"drug_production": {"name": "Pharmacologie", "branch": "Médecine", "cost": 1800,
		"requires": ["bandage_making"], "desc": "Bière, herbe, go-juice, wake-up, flake et thé de psychite."},
	"advanced_drugs": {"name": "Chimie avancée", "branch": "Médecine", "cost": 3200,
		"requires": ["drug_production"], "desc": "Luciferium : régénération permanente, dépendance mortelle."},
	# Armes
	"bowmaking": {"name": "Arcourerie", "branch": "Armes", "cost": 600,
		"desc": "Fabriquer des arcs (30 bois)."},
	"crossbow_making": {"name": "Arbalètes", "branch": "Armes", "cost": 1300,
		"requires": ["bowmaking"], "desc": "Fabriquer des arbalètes."},
	"gunsmithing": {"name": "Armurerie", "branch": "Armes", "cost": 2600,
		"requires": ["crossbow_making"], "desc": "Pistolets et munitions."},
	"advanced_gunsmithing": {"name": "Armurerie avancée", "branch": "Armes", "cost": 3800,
		"requires": ["gunsmithing"], "desc": "Fusils et lance-grenades."},
	"sniper_optics": {"name": "Optique de précision", "branch": "Armes", "cost": 4600,
		"requires": ["advanced_gunsmithing"], "desc": "Fusils de précision."},
	# Défense active (vague 13)
	"ied_traps": {"name": "Pièges IED", "branch": "Armes", "cost": 1800,
		"requires": ["gunsmithing"], "desc": "Pièges IED : incendiaire, EMP, mousse, antigrain, fumigène."},
	"mortars": {"name": "Mortiers", "branch": "Armes", "cost": 3000,
		"requires": ["ied_traps"], "desc": "Mortier et obusiers HE / incendiaires / fumigènes (tir indirect)."},
	# Armure fine (vague 15)
	"plate_armor": {"name": "Armure en plaques", "branch": "Armes", "cost": 3200,
		"requires": ["advanced_gunsmithing"], "desc": "Armure d'acier : tranchant, contondant, thermique."},
	"utility_belts": {"name": "Ceintures utilitaires", "branch": "Armes", "cost": 2800,
		"requires": ["plate_armor"], "desc": "Ceintures bouclier, jump pack et fumigène (usage automatique)."},
	# Loisir
	"recreation_room": {"name": "Salle de détente", "branch": "Loisir", "cost": 1100,
		"desc": "Table de billard (loisir amélioré)."},
	"basic_electronics": {"name": "Électronique de base", "branch": "Loisir", "cost": 2600,
		"requires": ["recreation_room"], "desc": "Télévision (loisir ++)."},
	# Construction (vague 11)
	"flooring": {"name": "Revêtements de sol", "branch": "Construction", "cost": 400,
		"desc": "Tôle métallique et moquette."},
	"hydraulics": {"name": "Hydraulique", "branch": "Construction", "cost": 1600,
		"requires": ["flooring"], "desc": "Ponts, moulin à eau et pompe à humidité."},
	"firefoam": {"name": "Mousse anti-incendie", "branch": "Construction", "cost": 1500,
		"requires": ["basic_electricity"], "desc": "Éteigneur à mousse automatique pour les salles."},
	# Minage profond (vague 12)
	"deep_mining": {"name": "Minage profond", "branch": "Minage", "cost": 2000,
		"requires": ["basic_electricity"], "desc": "Scanner géologique et foreuse profonde."},
	"advanced_minerals": {"name": "Minerais avancés", "branch": "Minage", "cost": 3200,
		"requires": ["deep_mining"], "desc": "Scanner longue portée : or, jade, plasteel, uranium."},
	# Commerce
	"trade_negotiation": {"name": "Négociation", "branch": "Commerce", "cost": 1200,
		"desc": "Meilleurs prix avec les caravanes (±10 %)."},
	"orbital_beacon": {"name": "Balise orbitale", "branch": "Commerce", "cost": 2400,
		"requires": ["trade_negotiation"], "desc": "Appeler un marchand orbital (100 argent)."},
	"comms_console": {"name": "Console de comms", "branch": "Commerce", "cost": 2200,
		"requires": ["trade_negotiation"], "desc": "Appels de renforts, marchand et quêtes avec délai de réponse."},
	# Électricité (gate de la vague 5 : déverrouillage automatique des bâtiments)
	"basic_electricity": {"name": "Électricité de base", "branch": "Électricité", "cost": 1800,
		"requires": ["basic_electronics"], "desc": "Générateurs et câbles (vague 5)."},
	"batteries": {"name": "Accumulateurs", "branch": "Électricité", "cost": 2800,
		"requires": ["basic_electricity"], "desc": "Batteries (vague 5)."},
	"refrigeration": {"name": "Réfrigération", "branch": "Électricité", "cost": 3600,
		"requires": ["batteries"], "desc": "Frigo : péremption ralentie ×10 (vague 5)."},
	"powered_defense": {"name": "Défense motorisée", "branch": "Électricité", "cost": 4400,
		"requires": ["batteries"], "desc": "Tourelles automatiques (vague 5)."},
	"hydroponics": {"name": "Hydroponie", "branch": "Électricité", "cost": 5200,
		"requires": ["refrigeration"], "desc": "Cultures hors-sol (vague 5)."},
	"geothermal_energy": {"name": "Géothermie", "branch": "Électricité", "cost": 3000,
		"requires": ["basic_electricity"], "desc": "Turbine sur geyser : électricité sans carburant."},
}

## Minerais des filons profonds (vague 12) et leur poids de tirage à la
## génération (acier plus fréquent, uranium plus rare).
const DEEP_ORES := [
	{"id": STEEL, "weight": 40},
	{"id": COMPONENT, "weight": 20},
	{"id": GOLD, "weight": 12},
	{"id": JADE, "weight": 10},
	{"id": PLASTEEL, "weight": 10},
	{"id": URANIUM, "weight": 8},
]

# ---------------------------------------------------------------- factions
## goodwill : -100 (guerre) à +100 (alliée). Les raids viennent des factions
## hostiles ; les caravanes des factions neutres/amies.
const FACTIONS := {
	"pirates": {"name": "Pirates des Terres Rouges", "hostile": true,
		"start_goodwill": -60.0, "c": Color(0.55, 0.18, 0.14)},
	"tribe": {"name": "Tribu de la Rivière", "hostile": false,
		"start_goodwill": 20.0, "c": Color(0.42, 0.55, 0.32)},
	"merchants": {"name": "Ligue des Colporteurs", "hostile": false,
		"start_goodwill": 40.0, "c": Color(0.75, 0.62, 0.30)},
	"empire": {"name": "Ancien Empire", "hostile": false,
		"start_goodwill": 0.0, "c": Color(0.48, 0.36, 0.60)},
}

# ---------------------------------------------------------------- traits de personnalité
## Effets : mood_offset = humeur permanente ; work_mult / move_mult = vitesse de
## travail / déplacement ; break_shift = seuil de crise mentale décalé (négatif =
## plus résistant) ; hunger_mult = faim plus rapide ; social_bonus / social_malus
## = poids des interactions positives/négatives ; conflicts = traits incompatibles.
const TRAITS := {
	"sanguine": {"name": "Sanguin", "desc": "Voit toujours le bon côté des choses.", "mood_offset": 12.0},
	"optimist": {"name": "Optimiste", "desc": "Aborde la vie avec le sourire.", "mood_offset": 8.0},
	"pessimist": {"name": "Pessimiste", "desc": "S'attend toujours au pire.", "mood_offset": -8.0},
	"depressive": {"name": "Dépressif", "desc": "Vit sous une chape de plomb.", "mood_offset": -12.0,
		"conflicts": ["sanguine", "optimist"]},
	"hardworker": {"name": "Travailleur acharné", "desc": "En fait toujours davantage.", "work_mult": 1.15,
		"conflicts": ["lazy"]},
	"lazy": {"name": "Paresseux", "desc": "Évite l'effort autant que possible.", "work_mult": 0.85},
	"jogger": {"name": "Coureur", "desc": "Se déplace plus vite que les autres.", "move_mult": 1.18},
	"brave": {"name": "Brave", "desc": "Tiendra bon face au danger.", "break_shift": -10.0,
		"conflicts": ["coward"]},
	"coward": {"name": "Lâche", "desc": "Fuit dès que les choses tournent mal.", "break_shift": 10.0},
	"kind": {"name": "Bienveillant", "desc": "Complimente volontiers ses compagnons.", "social_bonus": 2.0,
		"social_malus": 0.3, "conflicts": ["abrasive"]},
	"abrasive": {"name": "Rude", "desc": "Ses remarques piquent plus qu'elles ne flattent.", "social_bonus": 0.3,
		"social_malus": 2.2},
	"gourmand": {"name": "Gourmand", "desc": "Aime manger… souvent.", "hunger_mult": 1.25, "mood_offset": 2.0},
	"pyromaniac": {"name": "Pyromane", "desc": "Aime regarder les flammes. Un peu trop.",
		"mood_offset": 2.0, "fire_break": true},
	"night_owl": {"name": "Oiseau de nuit", "desc": "Plein d'énergie une la nuit tombée.", "night_owl": true},
	"iron_will": {"name": "Volonté de fer", "desc": "Ne cède que très rarement à la panique.",
		"break_shift": -12.0, "conflicts": ["nervous"]},
	"nervous": {"name": "Nerveux", "desc": "Cède vite à la panique.", "break_shift": 12.0},
}

# ---------------------------------------------------------------- histoires (backstories)
## skills : bonus de départ ; passion : compétence aimée (chance de passion
## majeure) ; traits_forced : traits possédus ; work_ban : métier jamais priorisé.
const BACKSTORIES := {
	"orphan": {"name": "Enfant des rues", "desc": "A grandi seul, à fouiller et survivre.",
		"skills": {SK_PLANT: 2, SK_MELEE: 1}, "passion": SK_PLANT},
	"soldier": {"name": "Ancien soldat", "desc": "A servi dans une milice perdue depuis longtemps.",
		"skills": {SK_SHOOT: 3, SK_MELEE: 2}, "passion": SK_SHOOT, "traits_forced": ["brave"]},
	"farmer": {"name": "Fermier itinérant", "desc": "A labouré des terres sur trois continents.",
		"skills": {SK_PLANT: 3, SK_COOK: 1}, "passion": SK_PLANT},
	"healer": {"name": "Guérisseuse de village", "desc": "Soignait avec des herbes et des prières.",
		"skills": {SK_MED: 4}, "passion": SK_MED, "traits_forced": ["kind"]},
	"hunter": {"name": "Traqueur des bois", "desc": "Vivait des forêts et de leur gibier.",
		"skills": {SK_SHOOT: 2, SK_PLANT: 2}, "passion": SK_SHOOT},
	"miner": {"name": "Mineur de fond", "desc": "A passé dix ans sous la terre.",
		"skills": {SK_MINE: 4}, "passion": SK_MINE},
	"smith": {"name": "Apprenti forgeron", "desc": "Sait faire tenir un mur debout.",
		"skills": {SK_BUILD: 3, SK_MINE: 1}, "passion": SK_BUILD},
	"chef": {"name": "Cuisinier de garnison", "desc": "Nourrissait cinquante bouches par jour.",
		"skills": {SK_COOK: 4}, "passion": SK_COOK},
	"merchant": {"name": "Colporteur", "desc": "A vendu de tout, un peu partout.",
		"skills": {SK_COOK: 1, SK_BUILD: 1}, "passion": SK_COOK},
	"brawler": {"name": "Bagarreur de taverne", "desc": "Encaisse mieux qu'il ne réfléchit.",
		"skills": {SK_MELEE: 3}, "passion": SK_MELEE, "traits_forced": ["abrasive"]},
}

# ---------------------------------------------------------------- crises mentales
## severity : minor (humeur < seuil) ou major (humeur < seuil - 10).
## duration : durée en ticks. can : condition supplémentaire (pyromanie).
const MENTAL_BREAKS := {
	"wander_sad": {"name": "Errance triste", "severity": "minor", "duration": 15000,
		"desc": "Erre sans but, l'esprit vide."},
	"hide": {"name": "Repli", "severity": "minor", "duration": 12000,
		"desc": "Se réfugie et refuse de bouger."},
	"binge": {"name": "Beuverie", "severity": "minor", "duration": 18000,
		"desc": "Boit tout ce qu'il trouve pour oublier."},
	"berserk": {"name": "Furie meurtrière", "severity": "major", "duration": 12000,
		"desc": "Attaque tout le monde autour de lui !"},
	"pyromania": {"name": "Pyromanie", "severity": "major", "duration": 9000,
		"desc": "Met le feu à ce qui l'entoure !", "can": "pyromaniac"},
	"sadistic": {"name": "Rage sadique", "severity": "major", "duration": 11000,
		"desc": "S'en prend au colon le plus affaibli."},
}

# ---------------------------------------------------------------- vêtements (apparel)
## Slots : head / torso / legs. armor = part des dégâts absorbée. hp = usure.
## insulate = isolation thermique (°C) contre le froid (vague 4).
const APPAREL := {
	"shirt_cloth": {"name": "Tunique de toile", "slot": "torso", "armor": 0.06, "hp": 60.0, "insulate": 1.5, "c": Color("#7a6a52")},
	"pants_cloth": {"name": "Pantalon de toile", "slot": "legs", "armor": 0.05, "hp": 60.0, "insulate": 1.5, "c": Color("#5d5748")},
	"cap_leather": {"name": "Casquette de cuir", "slot": "head", "armor": 0.10, "hp": 45.0, "insulate": 2.0, "c": Color("#6d4a2a")},
	"vest_leather": {"name": "Veste de cuir", "slot": "torso", "armor": 0.16, "hp": 80.0, "insulate": 3.5, "c": Color("#5c3d22")},
	# --- vague 15 : armure fine — protections par type de dégât (sharp/blunt/
	#     heat ; fallback "armor" pour toutes les pièces ci-dessus)
	"armor_plate": {"name": "Plastron d'acier", "slot": "torso", "armor_sharp": 0.35,
		"armor_blunt": 0.45, "armor_heat": 0.10, "hp": 120.0, "insulate": 1.0,
		"c": Color("#8a95a2")},
	"armor_helmet": {"name": "Casque d'acier", "slot": "head", "armor_sharp": 0.30,
		"armor_blunt": 0.40, "hp": 90.0, "insulate": 1.0, "c": Color("#7a8592")},
	"armor_legs_plate": {"name": "Grèves d'acier", "slot": "legs", "armor_sharp": 0.25,
		"armor_blunt": 0.35, "hp": 100.0, "insulate": 1.0, "c": Color("#6a7582")},
	# ceintures utilitaires (slot belt, effets automatiques en combat) :
	# shield_belt amortit un coup (shield) puis recharge (shield_cd) ;
	# jump_pack bondit à l'opposé de l'agresseur sous 35 % de vie ;
	# smokepop_belt déploie un nuage de fumée (cf vague 13) sous 40 % de vie.
	"shield_belt": {"name": "Ceinture bouclier", "slot": "belt", "hp": 100.0,
		"shield": 0.8, "shield_cd": 1200, "c": Color("#5ac8c8")},
	"jump_pack": {"name": "Jump pack", "slot": "belt", "hp": 100.0,
		"jump_dist": 8.0, "jump_cd": 3600, "c": Color("#c88a5a")},
	"smokepop_belt": {"name": "Ceinture fumigène", "slot": "belt", "hp": 60.0,
		"smoke_cd": 6000, "c": Color("#8a9aa8")},
}

## Mapping inverse apparel -> item d'inventaire (dépose au sol, équipement
## automatique depuis le stock, revente aux caravanes).
const APPAREL_ITEMS := {
	"shirt_cloth": APPAREL_SHIRT,
	"pants_cloth": APPAREL_PANTS,
	"cap_leather": APPAREL_CAP,
	"vest_leather": APPAREL_VEST,
	"armor_plate": "item_armor_plate",
	"armor_helmet": "item_armor_helmet",
	"armor_legs_plate": "item_armor_legs_plate",
	"shield_belt": "item_shield_belt",
	"jump_pack": "item_jump_pack",
	"smokepop_belt": "item_smokepop_belt",
}

## Partie du corps -> slot de vêtement qui la protège.
const PART_TO_SLOT := {
	"head": "head", "torso": "torso", "arm_l": "torso", "arm_r": "torso",
	"leg_l": "legs", "leg_r": "legs", "eye_l": "head", "eye_r": "head",
}

## Tenues configurables (vague 8 — onglet Assign / Tenues).
## req : pièces requises dans Pawn.apparel ; gate_work : métier bloqué si tenue incomplète.
const OUTFITS := {
	"anything": {"name": "Libre", "desc": "Aucune contrainte vestimentaire.", "req": [], "gate_work": ""},
	"worker": {"name": "Ouvrier", "desc": "Tunique et pantalon de toile.", "req": ["shirt_cloth", "pants_cloth"], "gate_work": ""},
	"soldier": {"name": "Combattant", "desc": "Veste et casquette de cuir (requises pour le combat).", "req": ["vest_leather", "cap_leather"], "gate_work": WORK_DEFENSE},
	"medic": {"name": "Secouriste", "desc": "Tunique de toile (requise pour soigner).", "req": ["shirt_cloth"], "gate_work": WORK_DOCTOR},
}

# ---------------------------------------------------------------- pensées (humeur)
const THOUGHTS := {
	"ate_meal": {"name": "A mangé un bon repas", "mood": 6},
	"ate_survival": {"name": "A mangé un repas de survie", "mood": 3},
	"ate_raw": {"name": "A mangé de la nourriture crue", "mood": -6},
	"ate_berries": {"name": "A mangé des baies", "mood": -2},
	"slept_bed": {"name": "A dormi dans un lit", "mood": 5},
	"slept_ground": {"name": "A dormi à même le sol", "mood": -6},
	"built_something": {"name": "Fierté de bâtisseur", "mood": 2},
	"harvested": {"name": "Satisfait d'une bonne récolte", "mood": 2},
	"hunted": {"name": "A abattu du gibier", "mood": 2},
	"cooked": {"name": "A préparé de bons repas", "mood": 2},
	"mined": {"name": "Travail de mine accompli", "mood": 1},
	"chopped": {"name": "Bois abattu", "mood": 1},
	"hungry": {"name": "Affamé", "mood": -12},
	"tired": {"name": "Épuisé", "mood": -8},
	"no_food": {"name": "Aucune nourriture disponible", "mood": -15},
	"wounded": {"name": "Blessé au combat", "mood": -8},
	"tended": {"name": "A été soigné", "mood": 6},
	"won_fight": {"name": "A vaincu un pillard", "mood": 5},
	"raid_fear": {"name": "Un raid a eu lieu", "mood": -5},
	"ate_rotten": {"name": "A mangé de la nourriture avariée", "mood": -9},
	"ate_fine_meal": {"name": "A savouré un repas fin", "mood": 12},
	"ate_luxury": {"name": "A festoyé d'un repas somptueux", "mood": 20},
	"crafted": {"name": "Fierté d'artisan", "mood": 3},
	"traded": {"name": "A conclu une bonne affaire", "mood": 4},
	"in_pain": {"name": "Souffre le martyre", "mood": -7},
	"sick": {"name": "Se sent malade", "mood": -8},
	"recruited": {"name": "A rejoint la colonie", "mood": 8},
	# --- vague 2 : profondeur sociale, loisir, crises
	"bored": {"name": "Rongé par l'ennui", "mood": -8},
	"entertained": {"name": "Bien diverti", "mood": 5},
	"played_pool": {"name": "A joué au billard", "mood": 8},
	"played_chess": {"name": "A disputé une partie d'échecs", "mood": 7},
	"watched_tv": {"name": "A regardé la télévision", "mood": 6},
	"hangover": {"name": "Gueule de bois", "mood": -6},
	"chatted": {"name": "A discuté avec un compagnon", "mood": 2},
	"complimented": {"name": "A reçu un compliment", "mood": 4},
	"insulted": {"name": "S'est fait insulter", "mood": -5},
	"flirted": {"name": "A flirté", "mood": 4},
	"friendship": {"name": "S'est fait un ami proche", "mood": 6},
	"rivalry": {"name": "Déteste un compagnon", "mood": -6},
	"love": {"name": "Est amoureux", "mood": 9},
	"married": {"name": "S'est marié !", "mood": 12},
	"broke_up": {"name": "A rompu", "mood": -9},
	"grieved": {"name": "Pleure un ami disparu", "mood": -10},
	"grieved_spouse": {"name": "A perdu son âme sœur", "mood": -16},
	"on_fire_mood": {"name": "A admiré les flammes", "mood": 5},
	# --- vague 4 : environnement (climat)
	"too_cold": {"name": "Caille ici…", "mood": -8},
	"too_hot": {"name": "Une chaleur écrasante", "mood": -6},
	"drenched": {"name": "Trempé jusqu'aux os", "mood": -4},
	"storm_fear": {"name": "Le tonnerre gronde", "mood": -3},
	"looted_treasure": {"name": "A mis au jour un trésor ancien", "mood": 6},
	# --- vague 6 : animaux
	"nuzzled": {"name": "Un animal est venu le câliner", "mood": 4},
	"bonded": {"name": "A un compagnon à quatre pattes", "mood": 5},
	"butchered_friend": {"name": "A perdu un compagnon abattu", "mood": -6},
	"tamed_animal": {"name": "Fierté de dresseur", "mood": 4},
	"manhunter_fear": {"name": "Des bêtes enragées rôdent", "mood": -6},
	"newborn_animal": {"name": "Une naissance à l'enclos !", "mood": 5},
	# --- vague 7 : menaces avancées
	"executed_prisoner": {"name": "A exécuté un prisonnier", "mood": -5},
	"sold_prisoner": {"name": "A vendu un prisonnier", "mood": -4},
	"infestation_fear": {"name": "Des insectes grouillent sous terre", "mood": -6},
	"siege_fear": {"name": "Sous le feu d'un siège", "mood": -5},
	# --- vague 9 : beauté, médecine avancée
	"beautiful_room": {"name": "Cadre intérieur remarquable", "mood": 4},
	"installed_bionic": {"name": "Corps augmenté par une prothèse", "mood": 5},
	# --- vague 11 : sols, salles, propreté, besoins d'environnement
	"ate_without_table": {"name": "A mangé sans table", "mood": -3},
	"comfortable_bed": {"name": "A dormi dans un bon lit", "mood": 4},
	"uncomfortable_bed": {"name": "Lit inconfortable", "mood": -3},
	"slept_in_dorm": {"name": "A dormi dans un dortoir", "mood": -2},
	"slept_in_bedroom": {"name": "A dormi dans sa chambre", "mood": 3},
	"dirty_surroundings": {"name": "Vit dans la crasse", "mood": -4},
	"cramped_space": {"name": "Se sent à l'étroit", "mood": -3},
	"spacious_room": {"name": "Vaste intérieur", "mood": 4},
	"cabin_fever": {"name": "Besoin de prendre l'air", "mood": -4},
	"beautiful_outdoors": {"name": "Paysage splendide", "mood": 3},
	"ugly_outdoors": {"name": "Paysage désolé", "mood": -3},
	"kitchen_in_bedroom": {"name": "Cuisine dans la chambre", "mood": -4},
	# --- vague 14 : drogues, maladies, événements
	"beer_high": {"name": "Éméché par la bière", "mood": 8},
	"smokeleaf_high": {"name": "Détendu par l'herbe", "mood": 10},
	"go_juice_high": {"name": "Exalté par le go-juice", "mood": 12},
	"wake_up_high": {"name": "Stimulé par le wake-up", "mood": 6},
	"flake_high": {"name": "Planant (flake)", "mood": 9},
	"ambrosia_high": {"name": "Extase d'ambroisie", "mood": 14},
	"luciferium_high": {"name": "Esprit lucide (luciferium)", "mood": 6},
	"psychite_tea_high": {"name": "Sérénité du thé de psychite", "mood": 7},
	"withdrawal_beer": {"name": "Manque de bière", "mood": -6},
	"withdrawal_smokeleaf": {"name": "Manque d'herbe", "mood": -7},
	"withdrawal_go_juice": {"name": "Manque de go-juice", "mood": -10},
	"withdrawal_wake_up": {"name": "Manque de wake-up", "mood": -7},
	"withdrawal_flake": {"name": "Manque de flake", "mood": -9},
	"withdrawal_luciferium": {"name": "Le luciferium me ronge", "mood": -14},
	"withdrawal_psychite_tea": {"name": "Manque de psychite", "mood": -7},
	"overdose": {"name": "Overdose", "mood": -15},
	"aurora": {"name": "Aurores boréales", "mood": 6},
	"eclipse": {"name": "Éclipse inquiétante", "mood": -3},
	"toxic_fallout": {"name": "Retombées toxiques", "mood": -8},
	"volcanic_winter": {"name": "Hiver volcanique", "mood": -6},
	"psychic_drone": {"name": "Bourdonnement psychique", "mood": -10},
	"psychic_soothe": {"name": "Apaisement psychique", "mood": 10},
}

# ---------------------------------------------------------------- pillards (raids)
## Types de raids (vague 7).
const RAID_TYPES := {
	"melee": {"name": "Assaut", "desc": "Pillards au corps à corps."},
	"snipers": {"name": "Tireurs d'élite", "desc": "Équipés d'arcs et de fusils à longue portée."},
	"sappers": {"name": "Sapeurs", "desc": "Équipés d'explosifs pour éventrer les murs."},
	"siege": {"name": "Siège au mortier", "desc": "Bombardent la base à distance avant l'assaut."},
	"drop_pods": {"name": "Pods de largage", "desc": "Atterrissent directement près de la colonie !"},
}

## Mécanoïdes (vague 7) : automates de combat blindés, sans peur ni reddition.
const MECHANOIDS := {
	"scyther": {"name": "Faucheur mécanoïde", "hp": 115.0, "speed": 0.082,
		"dmg": 14.0, "cd": 38, "weapon": "", "steel": 24},
	"lancer": {"name": "Lancier mécanoïde", "hp": 85.0, "speed": 0.068,
		"dmg": 18.0, "cd": 75, "weapon": W_RIFLE, "steel": 20},
}
## Pillards (raids) — pv/dmg calibrés pour que le premier raid soit
## dangereux mais survivable sans pertes.
const RAIDER := {
	"name": "Pillard",
	"hp": 50.0,
	"speed": 0.066,
	"dmg": 5.5,
	"cd": 50,
	"loot_steel": [2, 6],
	"surrender_hp": 0.22,       # sous 22 % de PV : peut se rendre
	"surrender_chance": 0.5,    # probabilité de reddition au lieu de fuir
	"surrender_flee_ticks": 45000,  # non capturé après ~18 h : il reprend ses jambes
	"weapon_loot_chance": 0.35, # laisse parfois son arme au sol
	"c": Color(0.45, 0.16, 0.12),
}

# ---------------------------------------------------------------- animaux
## Vague 6 : faune complète. hp/speed/meat : combat et butin ; hide : cuir.
## diet : herb (pâture l'herbe) / carn (chasse viande) / omni. predator :
## chasse pour se nourrir (loups/ours/renards). products : production périodique
## (lait/laine/œufs) collectée par le métier Animaux. breed : gestation et
## portée quand deux adultes apprivoisés cohabitent. tameable/tame_diff :
## apprivoisable au nourrissage (points de progrès par tentative). trainable :
## dressages possibles — "obey" (errance restreinte, suit son maître) et
## "guard" (attaque les hostiles près de la colonie). pet : câlin occasionnel
## (+humeur). biomes : où l'espèce apparaît dans la faune sauvage.
const ANIMALS := {
	"deer": {"name": "Cerf", "hp": 70, "speed": 0.062, "meat": 24, "hide": 8,
		"diet": "herb", "tameable": true, "tame_diff": 11.0, "trainable": [],
		"breed": {"gestation": 22, "litter": 1}, "adult_days": 12,
		"biomes": ["temperate", "jungle", "boreal", "swamp", "savanna"], "c": Color("#8f6440")},
	"rabbit": {"name": "Lapin", "hp": 20, "speed": 0.075, "meat": 8, "hide": 3,
		"diet": "herb", "tameable": true, "tame_diff": 13.0, "trainable": [],
		"pet": true, "breed": {"gestation": 8, "litter": 3}, "adult_days": 5,
		"biomes": ["temperate", "arid", "desert", "tundra", "boreal", "swamp", "savanna", "glacier"], "c": Color("#a8a29a")},
	"fox": {"name": "Renard", "hp": 32, "speed": 0.070, "meat": 10, "hide": 6, "dmg": 4.0,
		"diet": "carn", "predator": true, "prey_max": 40, "tameable": true,
		"tame_diff": 8.0, "trainable": [], "pet": true,
		"breed": {"gestation": 14, "litter": 2}, "adult_days": 8,
		"biomes": ["temperate", "tundra", "arid", "boreal", "swamp"], "c": Color("#c8763a")},
	"boar": {"name": "Sanglier", "hp": 55, "speed": 0.058, "meat": 20, "hide": 8, "dmg": 7.0,
		"diet": "omni", "predator": true, "prey_max": 30, "tameable": true,
		"tame_diff": 9.0, "trainable": [], "breed": {"gestation": 16, "litter": 3},
		"adult_days": 10, "biomes": ["temperate", "jungle", "arid", "boreal", "swamp", "savanna"], "c": Color("#6d5748")},
	"chicken": {"name": "Poule", "hp": 14, "speed": 0.045, "meat": 5, "hide": 1,
		"diet": "herb", "tameable": true, "tame_diff": 16.0, "trainable": [],
		"pet": true, "products": {EGG: {"n": 1, "every_days": 2.0}},
		"breed": {"gestation": 6, "litter": 2}, "adult_days": 4,
		"biomes": ["jungle", "swamp", "savanna"], "c": Color("#e8d8b0")},
	"cow": {"name": "Vache", "hp": 100, "speed": 0.042, "meat": 40, "hide": 14,
		"diet": "herb", "tameable": true, "tame_diff": 9.0, "trainable": [],
		"products": {MILK: {"n": 12, "every_days": 5.0}},
		"breed": {"gestation": 24, "litter": 1}, "adult_days": 14,
		"biomes": [], "c": Color("#7a6a58")},
	"sheep": {"name": "Mouton", "hp": 60, "speed": 0.050, "meat": 22, "hide": 10,
		"diet": "herb", "tameable": true, "tame_diff": 10.0, "trainable": [],
		"products": {WOOL: {"n": 14, "every_days": 10.0}},
		"breed": {"gestation": 18, "litter": 1}, "adult_days": 10,
		"biomes": [], "c": Color("#d8d2c4")},
	"pig": {"name": "Cochon", "hp": 65, "speed": 0.048, "meat": 30, "hide": 8,
		"diet": "omni", "tameable": true, "tame_diff": 12.0, "trainable": [],
		"breed": {"gestation": 14, "litter": 4}, "adult_days": 9,
		"biomes": [], "c": Color("#d8a8a0")},
	"horse": {"name": "Cheval", "hp": 90, "speed": 0.088, "meat": 30, "hide": 10,
		"diet": "herb", "tameable": true, "tame_diff": 8.0, "trainable": ["obey"],
		"breed": {"gestation": 26, "litter": 1}, "adult_days": 15,
		"biomes": ["arid", "savanna"], "carry": 40, "c": Color("#8a5c34")},
	"dog": {"name": "Labrador", "hp": 45, "speed": 0.078, "meat": 12, "hide": 4, "dmg": 6.0,
		"diet": "omni", "tameable": true, "tame_diff": 15.0,
		"trainable": ["guard", "obey"], "pet": true,
		"breed": {"gestation": 12, "litter": 3}, "adult_days": 8,
		"biomes": [], "c": Color("#c8a25c")},
	"cat": {"name": "Chat", "hp": 22, "speed": 0.066, "meat": 4, "hide": 2, "dmg": 2.0,
		"diet": "carn", "predator": true, "prey_max": 15, "tameable": true,
		"tame_diff": 13.0, "trainable": ["obey"], "pet": true,
		"breed": {"gestation": 10, "litter": 3}, "adult_days": 6,
		"biomes": [], "c": Color("#9a8a78")},
	"wolf": {"name": "Loup", "hp": 55, "speed": 0.082, "meat": 14, "hide": 6, "dmg": 8.0,
		"diet": "carn", "predator": true, "prey_max": 0, "tameable": true,
		"tame_diff": 6.0, "trainable": ["guard"],
		"breed": {"gestation": 16, "litter": 3}, "adult_days": 10,
		"biomes": ["tundra", "boreal", "glacier"], "c": Color("#8a8a92")},
	"bear": {"name": "Ours brun", "hp": 160, "speed": 0.060, "meat": 45, "hide": 18, "dmg": 14.0,
		"diet": "omni", "predator": true, "prey_max": 0, "tameable": true,
		"tame_diff": 4.0, "trainable": ["guard"],
		"breed": {"gestation": 30, "litter": 1}, "adult_days": 18,
		"biomes": ["tundra", "boreal", "glacier"], "c": Color("#6d4a2e")},
	"muskox": {"name": "Bœuf musqué", "hp": 95, "speed": 0.046, "meat": 34, "hide": 14,
		"diet": "herb", "tameable": true, "tame_diff": 9.0, "trainable": [],
		"products": {WOOL: {"n": 10, "every_days": 14.0}},
		"breed": {"gestation": 26, "litter": 1}, "adult_days": 14,
		"biomes": ["tundra", "boreal", "glacier"], "carry": 50, "c": Color("#5d4a3e")},
	"camel": {"name": "Dromadaire", "hp": 110, "speed": 0.062, "meat": 32, "hide": 12,
		"diet": "herb", "tameable": true, "tame_diff": 8.0, "trainable": ["obey"],
		"breed": {"gestation": 28, "litter": 1}, "adult_days": 15,
		"biomes": ["desert", "arid", "savanna"], "carry": 60, "c": Color("#c8a062")},
	# --- vague 7 : insectes d'infestation (hostiles, non apprivoisables)
	"megabeetle": {"name": "Mégascarabée", "hp": 36, "speed": 0.064, "meat": 10, "hide": 0, "dmg": 6.0,
		"diet": "carn", "predator": true, "insect": true, "tameable": false, "trainable": [],
		"biomes": [], "c": Color("#706438")},
	"spelopede": {"name": "Spélopède", "hp": 52, "speed": 0.072, "meat": 14, "hide": 0, "dmg": 8.0,
		"diet": "carn", "predator": true, "insect": true, "tameable": false, "trainable": [],
		"biomes": [], "c": Color("#8a7e4a")},
	"megaspider": {"name": "Mégaraignée", "hp": 105, "speed": 0.068, "meat": 24, "hide": 0, "dmg": 13.0,
		"diet": "carn", "predator": true, "insect": true, "tameable": false, "trainable": [],
		"biomes": [], "c": Color("#9a8854")},
}

## Dressages (champ trainable des espèces).
const TRAINABLE := {
	"obey": {"name": "Obéissance", "desc": "L'animal reste près de son maître et respecte les enclos."},
	"guard": {"name": "Garde", "desc": "Attaque les pillards et prédateurs qui approchent la colonie."},
}

## Races achetables auprès des caravanes (bétail de départ du joueur).
const PURCHASABLE_ANIMALS := ["chicken", "cow", "sheep", "pig", "horse", "dog", "cat"]

## Animaux de bât (vague 15) : capacité de portage (poids de butin) par
## espèce (champ carry de ANIMALS). Seuls les apprivoisés adultes embarquent.
const PACK_ANIMALS := ["horse", "camel", "muskox"]

## Noms donnés aux animaux apprivoisés.
const ANIMAL_NAMES := ["Belle", "Rusty", "Pompon", "Câlin", "Nuage", "Réglisse",
	"Cacahuète", "Biscotte", "Frisson", "Troquet", "Mirabelle", "Choupix",
	"Velours", "Praline", "Bouboule", "Sarriette"]

## Faim des animaux apprivoisés : repas consommé (nut × 100). Les herbivores
## pâturent l'herbe ; les carnivores chassent ou réclament de la viande.
const ANIMAL_FOOD_HERB := [RICE, POTATO, CORN, BERRIES, MEAL]
const ANIMAL_FOOD_CARN := [MEAT, MEAL, SURVIVAL]

# ---------------------------------------------------------------- événements aléatoires (vague 14)
## Événements tirés par le conteur (EventSystem, toutes les ~10 min de jeu) :
## weight = poids du tirage ; min_day = jour minimal ; biomes = restriction
## facultative ; duration_days = durée de l'effet persistant.
const EVENTS := {
	"aurora": {"name": "Aurores boréales", "weight": 10, "min_day": 2, "duration_days": 1.0,
		"desc": "Le ciel s'embrase : toute la colonie est de bonne humeur."},
	"eclipse": {"name": "Éclipse", "weight": 7, "min_day": 3, "duration_days": 0.6,
		"desc": "Le soleil disparaît un moment ; l'obscurité inquiète les colons."},
	"solar_flare": {"name": "Éruption solaire", "weight": 7, "min_day": 6, "duration_days": 0.8,
		"desc": "Les appareils électriques sont coupés jusqu'à la fin de l'éruption."},
	"toxic_fallout": {"name": "Retombées toxiques", "weight": 4, "min_day": 12, "duration_days": 2.0,
		"desc": "Une pluie toxique s'abat : restez à l'abri !"},
	"volcanic_winter": {"name": "Hiver volcanique", "weight": 4, "min_day": 15, "duration_days": 6.0,
		"desc": "Les cendres voilent le soleil : froid et croissance ralentie."},
	"mech_cluster": {"name": "Grappe mécanoïde", "weight": 6, "min_day": 14,
		"desc": "Un vaisseau mécanoïde s'écrase et déverse ses automates."},
	"psychic_drone": {"name": "Bourdonnement psychique", "weight": 6, "min_day": 8, "duration_days": 1.0,
		"desc": "Un bourdonnement insoutenable pèse sur les esprits."},
	"psychic_soothe": {"name": "Apaisement psychique", "weight": 5, "min_day": 4, "duration_days": 1.0,
		"desc": "Une vague de calme psychique détend tout le monde."},
	"wanderer_joins": {"name": "Vagabond accueilli", "weight": 8, "min_day": 3,
		"desc": "Un errant demande à rejoindre la colonie."},
	"transport_pod_crash": {"name": "Pod de transport écrasé", "weight": 6, "min_day": 5,
		"desc": "Un pod éventré laisse des marchandises près du camp."},
	"ship_chunk": {"name": "Débris de vaisseau", "weight": 6, "min_day": 5,
		"desc": "Un morceau de coque tombe du ciel, riche en acier."},
	"herd_migration": {"name": "Migration de troupeau", "weight": 8, "min_day": 4,
		"desc": "Un troupeau traverse la région."},
	"animal_self_tamed": {"name": "Animal apprivoisé", "weight": 6, "min_day": 3,
		"desc": "Une bête sauvage s'attache d'elle-même à la colonie."},
	"farm_animals_join": {"name": "Bétail égaré", "weight": 6, "min_day": 6,
		"desc": "Des animaux de ferme égarés rejoignent l'enclos."},
	"disease_outbreak": {"name": "Épidémie", "weight": 5, "min_day": 10,
		"desc": "Une maladie contagieuse frappe un colon."},
}

# ---------------------------------------------------------------- leçons (learning helper, vague 14)
## Leçons contextuelles affichées en haut-droite la première fois qu'un
## événement survient. on : type d'événement journalisé (Game.log_event) ou tag.
const LESSONS := [
	{"id": "start", "on": "start", "title": "Bienvenue, gouverneur",
		"text": "Vos colons ont besoin de nourriture, d'un lit et d'un feu. Utilisez l'Architecte pour bâtir, l'onglet Zones pour le stock, et l'onglet Travail pour régler les priorités."},
	{"id": "raid", "on": "raid", "title": "Un raid approche !",
		"text": "Sélectionnez un colon et pressez R pour le mobiliser (draft). Un colon mobilisé attend vos ordres : clic droit sur la carte pour bouger, sur un ennemi pour attaquer, sur un blessé pour soigner."},
	{"id": "prisoner", "on": "prisoner", "title": "Un prisonnier capturé",
		"text": "Installez un lit de prison, nourrissez-le, puis tentez de le recruter depuis son panneau d'inspection. Un prisonnier affamé s'évade ou meurt."},
	{"id": "disease", "on": "disease", "title": "La maladie rôde",
		"text": "Un colon est malade. Un médecin (onglet Travail) le soignera : la médecine herbale double l'efficacité. La peste est contagieuse — isolez les malades !"},
	{"id": "drugs", "on": "drug", "title": "Consommation de drogues",
		"text": "Les drogues soulagent ou stimulent, mais attention : certaines créent une dépendance et un sevrage douloureux. Réglez qui a droit à quoi dans l'onglet Tenues (politique de drogues)."},
	{"id": "trade", "on": "trade", "title": "Le commerce ouvre ses portes",
		"text": "Sélectionnez une caravane pour commercer. Vendez vos surplus et achetez ce qui manque : médecine, armes, animaux. La recherche « Négociation » améliore les prix."},
	{"id": "research", "on": "research", "title": "La recherche avance",
		"text": "Un projet de recherche est terminé : il débloque bâtiments, cultures et recettes. Choisissez le prochain dans l'onglet Rech. et affectez-y un colon intellectuel."},
	{"id": "event", "on": "event", "title": "Le monde bouge",
		"text": "Un événement extérieur vient de frapper la colonie. Consultez le journal (onglet Hist. ou H) pour le détail."},
]

# ---------------------------------------------------------------- tutoriel guidé (vague 16)
## Étapes du tutoriel de démarrage (vague 16). kind : "info" (validée par le
## bouton Suivant) ou "do" (le joueur exécute l'action `action`, détectée par
## TutorialSystem). target_ui : contrôle encadré par le panneau (résolu par
## HUD.tutorial_target). target_world : "cam_start" = anneau pulsant au point
## de départ. allow_keys : touches monde autorisées pendant l'étape (les
## clics souris passent toujours). allow_camera : déplacer/zoomer la caméra
## (défaut : vrai pour les étapes "do"). block : entrées monde verrouillées
## (défaut : vrai) — le tutoriel garde le jeu en pause de bout en bout.
const TUTORIAL_STEPS := [
	{"id": "welcome", "kind": "info", "action": "", "title": "Bienvenue, gouverneur",
		"text": "Quatre colons viennent de s'écraser sur cette planète sauvage. Ils auront faim, froid et bientôt des visiteurs armés : votre rôle est de les garder en vie. La barre en haut-gauche suit leur humeur et leur santé ; en haut-droite, vos ressources et les alertes de la colonie. Le jeu est en pause : il reprendra quand vous aurez appris l'essentiel.",
		"target_ui": "colonist_bar", "target_world": "cam_start"},
	{"id": "camera", "kind": "do", "action": "camera", "title": "Explorez les alentours",
		"text": "Déplacez la caméra avec ZQSD (ou WASD), les flèches ou le clic milieu, et zoomez à la molette. Repérez la forêt, l'eau et les ruines autour du point de départ — vous en aurez besoin.",
		"target_ui": "", "target_world": "", "allow_camera": true},
	{"id": "select", "kind": "do", "action": "select_pawn", "title": "Choisissez un colon",
		"text": "Cliquez sur l'un de vos colons sur la carte. L'inspecteur en bas-gauche révèle alors ses besoins (faim, sommeil, joie), ses compétences avec barres d'expérience et ses pensées — tout ce qui guide son comportement.",
		"target_ui": "colonist_bar", "target_world": "cam_start"},
	{"id": "time", "kind": "do", "action": "speed_key", "title": "Le temps est à vous",
		"text": "Espace met en pause, les touches 1, 2 et 3 accélèrent le temps (boutons en bas-droite). Pressez 1 ou 2 pour voir vos colons s'activer, puis Espace pour souffler. Le tutoriel reste en pause entre chaque consigne.",
		"target_ui": "time_panel", "target_world": "", "allow_keys": ["SPACE", "1", "2", "3"]},
	{"id": "stock", "kind": "do", "action": "stock_zone", "title": "Rangez vos provisions",
		"text": "Vos caisses de départ traînent au sol. Ouvrez l'onglet Zones (bas de l'écran), choisissez « Zone de stock » et tracez un rectangle près de vos colons : les manœuvres y rangeront bois, vivres et médecine.",
		"target_ui": "tab:zones", "target_world": "cam_start"},
	{"id": "chop", "kind": "do", "action": "designate_chop", "title": "Coupez du bois",
		"text": "Il faut du matériau. Ouvrez l'onglet Ordres, prenez « Abattre » et cliquez sur au moins trois arbres : vos bûcherons les couperont et porteront le bois jusqu'à la zone de stock.",
		"target_ui": "tab:orders", "target_world": "cam_start"},
	{"id": "grow", "kind": "do", "action": "grow_zone", "title": "Semez votre première culture",
		"text": "La nourriture ne tombe pas du ciel. Onglet Zones → « Zone de culture » : tracez un rectangle sur la terre riche (brun foncé, fertilité 140 %). Vos agriculteurs y sèmeront du riz et le récolteront à maturité.",
		"target_ui": "tab:zones", "target_world": "cam_start"},
	{"id": "bed", "kind": "do", "action": "blueprint:bed", "title": "Un lit pour chaque colon",
		"text": "Personne ne dort bien par terre. Ouvrez l'Architecte (bas-gauche) → Mobilier → Lit, puis cliquez sur la carte pour poser un plan : un colon livrera le bois, un autre bâtira. Posez-en un par colon.",
		"target_ui": "architect_button", "target_world": "cam_start"},
	{"id": "fire", "kind": "do", "action": "blueprint:campfire", "title": "Le feu de camp",
		"text": "Toujours dans l'Architecte, posez un feu de camp près des lits : il éclaire et réchauffe la nuit — et surtout, il permet de cuisiner (3 riz → 1 repas, bien meilleur pour l'humeur).",
		"target_ui": "architect_button", "target_world": "cam_start"},
	{"id": "work", "kind": "do", "action": "work_priority", "title": "Qui fait quoi ?",
		"text": "Chaque colon choisit ses tâches dans l'onglet Travail : 1 = priorité maximale, 4 = jamais. Repérez votre meilleur cuisinier (flammes de passion) et passez-le en priorité 1 ou 2 sur Cuisine.",
		"target_ui": "tab:work", "target_world": ""},
	{"id": "food", "kind": "info", "action": "", "title": "Nourrir la colonie",
		"text": "Les aliments crus nourrissent mal (−6 d'humeur) ; un repas cuit au feu de camp apporte +6. Cliquez sur le feu pour ajouter une commande de repas. Mais tout périme : le riz en 30 jours, un repas en 5 — quand un aliment verdit, cuisinez-le ou mangez-le vite, la nourriture avariée rend malade.",
		"target_ui": "", "target_world": ""},
	{"id": "health", "kind": "info", "action": "", "title": "Soigner vos colons",
		"text": "La santé se gère par partie du corps : des jambes blessées ralentissent, des bras gênent le travail, les plaies saignent et s'infectent si personne ne les traite. Affectez un colon au métier Médecine (onglet Travail) ; la médecine herbale (guimauve) double l'efficacité des soins, et un lit en salle d'hôpital encore plus.",
		"target_ui": "colonist_bar", "target_world": ""},
	{"id": "research", "kind": "info", "action": "", "title": "La recherche",
		"text": "Pour aller plus loin : affectez un colon au métier Recherche, ouvrez l'onglet Rech. et choisissez un projet. Chaque technologie débloque bâtiments, cultures et recettes — « Cuisine raffinée » ou « Électricité » sont d'excellents premiers pas.",
		"target_ui": "tab:research", "target_world": ""},
	{"id": "defense", "kind": "do", "action": "draft", "title": "Se défendre (et sauvegarder)",
		"text": "Dernière leçon, la plus vitale : des raiders attaqueront vers le 6ᵉ jour. Sélectionnez un colon et pressez R pour le mobiliser : il attend vos ordres — clic droit pour le déplacer, attaquer un ennemi ou soigner un allié. Pressez R à nouveau pour lui rendre son initiative. Et prenez l'habitude de sauvegarder : F5 (charger : F9). Bonne chance, gouverneur !",
		"target_ui": "draft_bar", "target_world": "cam_start", "allow_keys": ["R", "F5"]},
]

# ---------------------------------------------------------------- noms
const FIRST_NAMES_M := ["Basile", "Dorian", "Fabrice", "Gaspard", "Isidore", "Karim", "Marceau",
	"Octave", "Quentin", "Sylvain", "Ulysse", "Armand", "Baptiste", "Clément", "Damien",
	"Émile", "Florian", "Gabriel", "Hugo", "Jules", "Léon", "Maxime", "Nolan", "Olivier",
	"Pascal", "Raphaël", "Simon", "Théo", "Valentin", "Yann"]
const FIRST_NAMES_F := ["Amandine", "Céleste", "Élodie", "Hortense", "Juliette", "Lucie", "Nadège",
	"Perrine", "Rosalie", "Thaïs", "Viviane", "Agathe", "Blanche", "Camille", "Delphine",
	"Éloïse", "Faustine", "Gwenaëlle", "Inès", "Joséphine", "Louise", "Manon", "Noémie",
	"Océane", "Pauline", "Romane", "Solène", "Typhaine", "Violette", "Yvonne"]
const FIRST_NAMES := FIRST_NAMES_M + FIRST_NAMES_F
const LAST_NAMES := ["Aubert", "Berthier", "Chastain", "Delaunay", "Escande", "Fourrier",
	"Guibert", "Hervieu", "Imbert", "Joubert", "Kervadec", "Lefort", "Marchand",
	"Nadaud", "Ollivier", "Perrin", "Quintal", "Roussel", "Sauvage", "Tissier"]

## Prénom + nom tirés au hasard. `taken` : prénoms interdits (colons déjà présents) ;
## `soft` : prénoms à éviter si possible (visiteurs). Toujours exactement 2 tirages de rng
## (les parties sans collision restent identiques) ; en cas de collision on avance
## déterministiquement vers le prénom libre suivant. Liste épuisée : doublon accepté,
## mais avec un nom de famille différent de celui du colon homonyme (`taken` : prénom -> nom).
func rand_name(rng: RandomNumberGenerator, taken := {}, soft := {}, gender := "") -> String:
	var pool: Array = first_names_for(gender)
	var fi: int = rng.randi() % pool.size()
	var li: int = rng.randi() % LAST_NAMES.size()
	if taken.is_empty() and soft.is_empty():
		return "%s %s" % [pool[fi], LAST_NAMES[li]]
	var n := pool.size()
	for pass_soft in [true, false]:
		for k in n:
			var f: String = pool[(fi + k) % n]
			if taken.has(f) or (pass_soft and soft.has(f)):
				continue
			return "%s %s" % [f, LAST_NAMES[li]]
	# épuisé : doublon de prénom, nom de famille différent de celui(ceux) déjà pris
	var f2: String = pool[fi]
	var used_last = taken.get(f2, "")
	for k in LAST_NAMES.size():
		var l: String = LAST_NAMES[(li + k) % LAST_NAMES.size()]
		if l != used_last:
			return "%s %s" % [f2, l]
	return "%s %s" % [f2, LAST_NAMES[li]]

## Prénoms du genre "male" / "female" ; "" : tous.
func first_names_for(gender: String) -> Array:
	if gender == "male":
		return FIRST_NAMES_M
	if gender == "female":
		return FIRST_NAMES_F
	return FIRST_NAMES

## Genre déduit d'un prénom connu (« Élodie Aubert » -> "female") ; "" si inconnu.
func gender_of_name(full_name: String) -> String:
	var first := full_name.get_slice(" ", 0)
	if FIRST_NAMES_F.has(first):
		return "female"
	if FIRST_NAMES_M.has(first):
		return "male"
	return ""

func item_def(id: String) -> Dictionary:
	return ITEMS[id]

func is_food(id: String) -> bool:
	return ITEMS.has(id) and ITEMS[id].has("nut")

func food_quality(id: String) -> int:
	## Pour choisir quoi manger en priorité : 5 somptueux, 4 fin, 3 repas,
	## 2 baies, 1 cru, 0 avarié.
	if id == LUXURY_MEAL:
		return 5
	if id == FINE_MEAL:
		return 4
	if id == MEAL or id == SURVIVAL:
		return 3
	if id == BERRIES:
		return 2
	if id == ROTTEN:
		return 0
	return 1
