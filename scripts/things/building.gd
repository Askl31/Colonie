class_name Building
extends RefCounted

var id := 0
var _def_cache: Dictionary = {}
var def_id := "":
	set(v):
		def_id = v
		_def_cache = {}   # définitions figées dans Defs : résolution une fois
var hp := 100
var blueprint := false
var natural := false        # roche / minerai naturel
var delivered := {}   # matériaux déjà livrés au plan {item_id: count} — assigné en bloc (plans de sol, chargement), non typable
var work_left := 0.0
var bills: Array[Dictionary] = []   # commandes de fabrication (vague 3) :
                                    # {recipe, mode ("forever"/"until"), target_n, done_n, paused}
var fuel := 0.0            # vague 5 : bois chargé dans un générateur
var ammo := 0              # vague 5 : munitions chargées dans une tourelle
static var lock_epoch := 0    # incrémenté dès qu'une serrure change (invalide la connectivité)
var quality := -1          # vague 9 : qualité de fabrication du meuble (0..5)
var locked := false:       # vague 9 : serrure sur les portes
	set(v):
		if locked != v:
			locked = v
			lock_epoch += 1
var forbidden := false:    # vague 15 : passage interdit aux colons (portes)
	set(v):
		if forbidden != v:
			forbidden = v
			lock_epoch += 1
# --- vague 15 : réinstallation d'un meuble démonté (minifiable). Le plan
# consomme l'item minified_<def_id> au lieu des matériaux (work ÷ 4).
var minified := false
var minified_quality := -1   # qualité de l'item démonté (conservée)
# --- vague 13 : défense active
var armed := true          # piège IED : armé (usage unique)
var shells: Dictionary = {}   # mortier : obusiers stockés {shell_id: count}
var foam_charges := 0      # éteigneur à mousse : charges restantes
var foam_max := 0          # capacité en charges (copiée depuis la définition)

func def() -> Dictionary:
	## Cache de la définition (le lookup brut par StringName est appelé des
	## milliers de fois par scan de bâtiments, chaque jour de sim).
	if _def_cache.is_empty():
		_def_cache = Defs.BUILDINGS[def_id]
	return _def_cache

func beauty_score() -> float:
	var base: float = float(def().get("beauty", 0.0))
	if base <= 0.0:
		return 0.0
	if quality >= 0:
		return base * (0.75 + 0.15 * quality)
	return base

func recipes() -> Array:
	## Recettes réalisables à ce poste de travail (par type de bâtiment).
	var out: Array = []
	for rid in Defs.RECIPES:
		if Defs.RECIPES[rid].bench == def_id:
			out.append(rid)
	return out

func active_bill() -> String:
	## Le premier bill actif : non en pause, quotas non atteints, recette
	## débloquée (recherche) et ingrédients disponibles à la production.
	for b in bills:
		if b.get("paused", false):
			continue
		if b.mode == "until" and b.get("done_n", 0) >= b.target_n:
			continue
		if not Game.research.recipe_unlocked(b.recipe):
			continue
		return b.recipe
	return ""

func cost_missing() -> Dictionary:
	## Matériaux encore à livrer pour ce plan.
	## Vague 15 : plan d'installation d'un meuble démonté — l'item minifié
	## (minified_<def_id>) remplace les matériaux.
	var out := {}
	if not blueprint:
		return out
	if minified:
		var mid := "minified_" + def_id
		var need_m := 1 - int(delivered.get(mid, 0))
		if need_m > 0:
			out[mid] = need_m
		return out
	for item_id in def().get("cost", {}):
		var need: int = def()["cost"][item_id]
		var have: int = delivered.get(item_id, 0)
		if have < need:
			out[item_id] = need - have
	return out

func cost_total() -> int:
	var total := 0
	for item_id in def().get("cost", {}):
		total += def()["cost"][item_id]
	return total
