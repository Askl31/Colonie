# PLAN.md — Feuille de route d'implémentation par vagues (destinée à un agent IA)

> Basé sur [SUIVI.md](SUIVI.md) (inventaire ✅/🟡/🔴). Chaque vague ci-dessous est
> autonome : elle se termine par des tests au vert et une mise à jour de SUIVI.md.
> Ne **jamais** commencer la vague N+1 avant que la vague N soit terminée et validée.
> Périmètre : tout ce qui est 🔴/🟡 dans SUIVI.md. Les DLC (🚫) sont exclus.

## État d'avancement (nov. 2026)

| Vague | Contenu | Statut | Session |
|---|---|---|---|
| 0 | Fondations transversales (ItemStack qualité/péremption, santé par membre, RNG par domaine, save v3) | ✅ **Terminée** | 4 |
| 1 | Combat tactique (armes à distance, draft, prisonniers base) | ✅ **Terminée** | 7 |
| 2 | Profondeur sociale (traits, relations, passions, schedule) | ✅ **Terminée** | 8 |
| 3 | Économie & progression (argent, commerce, recherche, bills, factions, quêtes) | ✅ **Terminée** | 9 |
| 4 | Environnement (saisons, météo, température, biomes, ruines, carte du monde) | ✅ **Terminée** | 10 |
| 5 | Électricité & bâtiments avancés | ✅ **Terminée** | 11 |
| 6 | Animaux avancés | ✅ **Terminée** | 12 |
| 7 | Menaces avancées (raids variés, sièges, infestations, mécanoïdes) | ✅ **Terminée** | 13 |
| 8 | Interface avancée & polish | ✅ **Terminée** | 14 |
| 9 | Médecine avancée (grippe, prothèses bioniques), Artisanat & Beauté (sculpture, couture, qualité meubles), Serrures & Serres | ✅ **Terminée** | 15 |
| 10 | Structures complexes multi-tuiles & Draft multiple d'escouade | ✅ **Terminée** | 15 |
| 11 | Sols construisibles, salles (rôles & stats), propreté (filth) + métier Nettoyage, besoins Confort/Beauté/Extérieur/Espace | ✅ **Terminée** | 17 |
| 12 | Minage profond (foreuse + scanners), minerais avancés (composant/or/plasteel/uranium/chemfuel), géothermie, moisture pump, ponts & moulin, coton | ✅ **Terminée** | 18 |
| 13 | Défense active : pièges IED, mortier joueur, firefoam popper, console de comms | ✅ **Terminée** | 19 |
| 14 | Drogues & addiction, peste/malaria/sleeping sickness + immunité, AI storytellers, scénarios de départ, événements aléatoires, learning helper | ✅ **Terminée** | 20 |
| 15 | Caravane avancée (provisions, embuscades, animaux de bât), armure fine (tranchant/contondant/AP, ceintures), allow/forbid, minifiables, étagères, hôpital & ventilation, routes du monde | ✅ **Terminée** | 21 |
| 16 | Écran de démarrage (Continuer/Charger/Tutoriel/Partie libre/Options/Quitter), tutoriel guidé 14 étapes bloquantes (pause, verrouillage, détection de gestes), options globales `user://options.cfg` | ✅ **Terminée** | 22 |

Sessions **hors plan d'origine** (ne comptent pas dans les vagues) : 5 — refonte
graphique & HUD HD, 6 — menu système & polish HUD. Détails dans [SUIVI.md](SUIVI.md).

État de référence : 46 tests automatisés au vert (`smoke` + 45 `tests/test_*.tscn`, dont `test_audit_fixes`, `test_save_roundtrip`, `test_minor_ai`, `test_minor_systems`) + bancs `bench_sim` / `bench_big` + `analyze` / `analyze_hud` / `analyze_v16`, save **v19**.
Global SUIVI = **100 %** des vagues 0–16 (hors DLC).

Sessions **de maintenance** après la vague 16 : 23 — audit complet et
correctifs (IA, combat, sauvegarde, interface) ; 24 — sauvegarde sûre
(écriture atomique, chargement transactionnel) et tests de non-régression ;
25 — bugs de jeu mineurs, index des bâtiments par catégorie, rendu à la
demande, découpage de `hud.gd` (modules `scripts/ui/hud/`) et de `game.gd`
(sous-systèmes `GameSystem`) ; 26 — simulation et rendu ~2× plus rapides,
découpage de `pawn.gd` et `job_board.gd`, `GameSystem.tick` branché. Les points restants sont listés dans la dette
technique de [SUIVI.md](SUIVI.md).

> **Vague 15 ✅ terminée** : armure fine, allow/forbid, QoL bâtiments et
> caravane avancée sont livrés en save v18 avec leurs trois tests dédiés
> (`test_armor`, `test_qol`, `test_caravan2`) et la migration v17→v18. Détail
> de la session 21 dans SUIVI.md.

---

## 0. Conventions générales — à lire avant toute vague

### 0.1 Environnement

- Projet **Godot 4.7.2**, GDScript, racine du projet = dossier de ce fichier.
- Autoloads (voir `project.godot`) : `Defs` (`scripts/autoload/defs.gd`) et
  `Game` (`scripts/autoload/game.gd`). Tout système global avec état vit sur `Game`.
- **Aucun asset externe** : toutes les textures passent par
  `TexGen` (`scripts/render/texture_gen.gd`, fonctions statiques).
- Le dossier n'est **pas** un dépôt git : pas de commit, travailler directement
  et tenir `SUIVI.md` à jour en fin de vague (voir §0.5).

### 0.2 Commandes de test (à lancer depuis la racine du projet)

```bash
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/smoke.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_gameplay.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_raid.tscn
# captures d'écran (UI) :
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/analyze.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/analyze_hud.tscn
# nouveau test de la vague N :
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_<nom>.tscn
```

Un test réussi imprime `---- SUCCÈS ----` et quitte avec le code **0**.
Vérifier le code de sortie (`echo %ERRORLEVEL%` sous Windows) en plus de la sortie texte.

### 0.3 Pattern obligatoire pour tout nouveau test

- `tests/test_<nom>.gd` : `extends Node`, `var failures := 0`, fonction
  `check(cond, msg)` qui imprime `OK   `/`FAIL `, scénario dans `_ready()`,
  puis `get_tree().quit(1 if failures > 0 else 0)`. Log optionnel dans
  `user://<nom>.log` via `FileAccess` (voir `tests/test_raid.gd`).
- `tests/test_<nom>.tscn` minimal, sur le modèle de `tests/test_raid.tscn` :

```ini
[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://tests/test_<nom>.gd" id="1"]

[node name="Test<Nom>" type="Node"]
script = ExtResource("1")
```

- Pour simuler du temps : `Game.new_game(<seed fixe>)` puis `Game.sim_tick_for(n)`
  (ne PAS passer par `_process`, appeler directement la boucle de sim).

### 0.4 Points d'extension de l'architecture (où brancher chaque système)

| Besoin | Où intervenir |
|---|---|
| Boucle de simulation (60 ticks/s) | `Game.sim_tick()` dans `scripts/autoload/game.gd` (y brancher `_plants_tick`-like pour les nouveaux systèmes) |
| Reset d'une nouvelle partie | `Game.new_game()` — y réinitialiser **toutes** les nouvelles variables globales |
| Cerveau du colon (choix de tâche) | `Pawn._think()` → `Game.jobs.find_job_for(pawn, work)` (`scripts/jobs/job_board.gd`) |
| Nouveaux types de jobs | `JobBoard.find_job_for` (match) + `Pawn._arrive()` / `_work_step()` / `finish_job()` / `_skill_for()` |
| États du colon | constantes `ST_*` + `Pawn.tick()` (match state) dans `scripts/entities/pawn.gd` |
| Sélection joueur | `Game.select()` + `main.gd _select_at()` + `hud.gd _inspect_pawn/_inspect_tile` |
| Outils joueur (clic/drag) | `hud.gd _set_tool/apply_tool_click/apply_tool_rect` + `main.gd _unhandled_input` |
| Rendu d'une tuile modifiée | poser `world.dirty[idx] = true` → `world_view.gd _sync_tile()` redessine |
| Nouvelles textures | `TexGen.<nom>()` statique, cache interne par clé |
| Sauvegarde | `SaveLoad.save_game/load_game` (`scripts/util/save_load.gd`), bump `VERSION`, migration obligatoire de la version précédente |
| Panneaux UI | `hud.gd` : `_build_*_panel`, `_rebuild_panels`, `_toggle_menu`, onglets du bas dans `_build_bottom_tabs` |
| Définitions statiques | `Defs` (`scripts/autoload/defs.gd`) : `ITEMS`, `PLANTS`, `BUILDINGS`, `WORKS`, `SKILLS`, `THOUGHTS`, `ANIMALS`, `RAIDER`… |

### 0.5 Règles absolues

1. **Tests verts avant et après** chaque vague : `smoke`, `test_gameplay`,
   `test_raid` + les nouveaux tests de la vague. Si un changement de signature
   casse un test existant, migrer le test dans la même vague et le dire dans SUIVI.md.
2. **Rétrocompatibilité des sauvegardes** : `SaveLoad.VERSION` bumpé à chaque
   vague qui change l'état sérialisé ; `load_game()` doit accepter la version
   précédente (valeurs par défaut via `.get(...)`).
3. **Performance** : le smoke exige qu'un jour in-game se simule en < 20 s
   (`sim_ms < 20000`). Ne pas dépasser (pas de O(n²) sur 150×150 par tick).
   *Note mesure* : le seuil vise une machine de dev dédiée et au repos ; en
   environnement partagé (CPU bridé, charge hôte), le même code peut dépasser
   20 s — comparer alors au commit précédent (A/B, la sim étant déterministe
   à seed fixe) plutôt qu'au seuil absolu. Cf. session 19 (vague 13) : A/B
   ORIG médiane 28,0 s vs NEW 20,6 s sur 6 runs, états de sim identiques.
4. **Style** : GDScript 4.7, `class_name` sur toute nouvelle classe globale,
   commentaires en français, pas d'assets externes, pas de `print` de debug
   oublié en dehors des tests.
5. **Fin de vague** : mettre à jour `SUIVI.md` (légende de la section, % de la
   vue d'ensemble, nouvelle ligne dans « Historique des sessions ») et
   `README.md` si la fonctionnalité est visible par le joueur (commandes,
   systèmes de jeu).
6. Ordre des priorités du cerveau : `Defs.WORK_ORDER` ; toute nouvelle entrée
   de `Defs.WORKS` doit y être ajoutée.

---

## Vague 0 — Fondations transversales (enablers) — ✅ TERMINÉE (session 4)

**Objectif** : poser les structures de données qui servent à toutes les vagues :
piles d'objets avec qualité et péremption, santé modulaire par membre, RNG
déterministes par domaine, sauvegarde v3.
**Couvre dans SUIVI.md** : §4 « Qualité des objets » (fondation), §5 « Péremption »
(fondation), §2 « Corps détaillé par membre ».

### Étapes

1. **Créer `scripts/things/item_stack.gd`** — `class_name ItemStack extends RefCounted` :
   - champs : `var id := ""`, `var n := 0`, `var quality := -1` (−1 = non qualifiable, sinon 0..5 : Poor→Legendary), `var rot := -1` (ticks restants si périssable, −1 sinon).
   - `func def() -> Dictionary: return Defs.ITEMS[id]`
   - `func is_perishable() -> bool: return def().get("rot_days", 0) > 0 and rot >= 0`
   - `func tick_rot() -> bool`: décrémente `rot`, renvoie `true` si l'objet devient pourri (à convertir en item `rotten`).
   - `func serialize() -> Array: return [id, n, quality, rot]` et `static func deserialize(a: Array) -> ItemStack`.
2. **`scripts/autoload/defs.gd`** :
   - `ITEMS` : ajouter `"rot_days"` sur les aliments (ex. RICE 30, MEAT 6, BERRIES 10, MEAL 5, SURVIVAL 15, MED 60) et `"qualifiable": true` là où pertinent (armes/muebles des vagues suivantes), `"stack"` inchangé.
   - Ajouter `const ROTTEN := "rotten"` + entrée ITEMS (cat "food", nut 0.05, pensée négative).
   - Ajouter `const SILVER := "silver"` + entrée (cat "money", stack 5000) — utilisé vague 3.
   - Ajouter `static func quality_name(q: int) -> String` et `static func quality_color(q: int) -> Color`.
3. **`scripts/world/world.gd`** — migrer `items` en `Dictionary idx -> Array[ItemStack]` :
   - `add_item(v, item_id, count, quality := -1)` : fusionne les piles de même `id` **et même `quality`** ; `rot` initial = `rot_days * TICKS_PER_DAY` si périssable.
   - `take_items`, `total_item`, `find_item_stacks` : mêmes signatures, itèrent des `ItemStack` (`.id`, `.n`, `.quality`).
   - `items_at(v)` renvoie `Array[ItemStack]` — les itérateurs existants (`job_board.gd`, `pawn.gd`) utilisent `s.id`/`s.n`, donc compatibles sans changement.
   - Ajouter `func tick_items() -> void` : pour chaque pile périssable, `tick_rot()` ; si pourri → remplacer par `ItemStack` ROTTEN (même quantité), `dirty`.
4. **Appeler `world.tick_items()`** dans `Game.sim_tick()` (tous les 60 ticks, à côté de `_plants_tick()`).
5. **Appelants à ajuster** : `game.gd _scatter`, `pawn.gd drop_carrying/_pickup_items/_eat_step` (pensée `ate_rotten` si ROTTEN), `raider.gd die`, `animal.gd die`, `hud.gd` infobulles (afficher qualité + jours de péremption restants), `texture_gen.gd item()` (teinte bordure selon `quality_color` — surcharger `item(item_id, quality := -1)`).
6. **Créer `scripts/entities/health.gd`** — `class_name PawnHealth extends RefCounted` :
   - `var parts := {"head": {hp_max, hp}, "torso": …, "arm_l": …, "arm_r": …, "leg_l": …, "leg_r": …, "eye_l": …, "eye_r": …}` (hp_max ~ 30 tête/torse, 20 membres, 10 yeux).
   - `var hediffs: Array[Hediff]` ; créer `class_name Hediff extends RefCounted` (dans `scripts/entities/hediff.gd`) : `id`, `part`, `severity`, `ticks_left` (−1 = permanent), `def()` depuis `Defs.HEDIFFS`.
   - `Defs.HEDIFFS` : `wound` (saignement si severity > seuil), `infection`, `flu`, `hypothermia`, `heatstroke`, `scar`, `bionic`… chaque entrée : nom, icône/couleur, effets (dps, douleur → pensée, mobilité).
   - `PawnHealth.total_hp()` = somme pondérée des parties (poids torse ×2) ramenée à 0..100.
   - `PawnHealth.apply_damage(dmg, part, dmg_type)` : crée/agggrave un hediff `wound` sur la partie ; `PawnHealth.tick()` : progression des maladies (infection depuis wound non soignée), saignement (dps), guérison lente des scars.
7. **`scripts/entities/pawn.gd`** — intégrer la santé :
   - Remplacer `var hp := 100.0` par une propriété à getter/setter déléguant à `health.total_hp()` (garde **toute** la compatibilité : tests, HUD, raider lisent `p.hp`).
   - `take_damage(dmg, by, part := "", dmg_type := "cut")` : part aléatoire pondérée si vide ; applique via `health.apply_damage` ; garder la logique riposte/fuite existante.
   - `Pawn.tick()` appelle `health.tick()` ; la mort (`hp <= 0`) et la pensée `wounded` restent gérées au niveau Pawn.
   - Soins (`_tend_work_tick`) : soigner le hediff le plus grave du patient (au lieu de `hp +=`), efficacité selon médicament.
8. **RNG par domaine** dans `game.gd` : `var rng_world`, `var rng_event` (en plus de `rng`) ; `new_game()` les réinitialise depuis le seed.
9. **`scripts/util/save_load.gd`** : `VERSION := 3` ; sérialiser les items en `[idx, [ItemStack.serialize()…]]`, les pawns avec `health` (parts + hediffs sérialisés), `traits`/`schedule` (vague 2, via `.get` par défaut) ; `load_game()` migre v2 → v3 (items en dicts → ItemStack avec quality/rot −1).
10. **Tests à créer** :
	- `tests/test_items.gd` : add/take/merge de piles avec qualités distinctes, péremption (poser du MEAT, simuler `rot_days`, vérifier conversion ROTTEN), sérialisation.
	- `tests/test_health.gd` : dégâts localisés créent un hediff sur la bonne partie, saignement fait des dégâts dans le temps, soin guérrit le hediff, `p.hp` reste cohérent (0..100).
	- `tests/test_save_migration.gd` : fabriquer une save v2 à la main (ou charger l'ancien format), `load_game()` → v3 OK, monde cohérent.
	- Commandes : `… res://tests/test_items.tscn` etc.
11. **Validation** : `smoke`, `test_gameplay`, `test_raid` + les 3 nouveaux → tous `SUCCÈS` (exit 0).
12. **SUIVI.md** : §2 « Corps détaillé » 🔴→✅ ; §4 « Qualité » 🔴→🟡 (fondation posée, fabricación vague 3) ; §5 « Péremption » 🔴→✅ ; global ~55 % → ~62 % ; historique « Session 4 — Fondations transversales ».

### Pièges
- `world.items` est itéré dans `job_board.gd` (`for s in world.items[idx]`, `s.id`, `s.n`) : garder ces noms de champs sur `ItemStack`.
- `Pawn.hp` est assigné (`p.hp = minf(100, …)`) dans le soin/dodo : le setter doit répercuter sur `health` (répartir la valeur sur les parties au prorata).
- Ne pas oublier `world.dirty[idx] = true` après toute mutation d'items.

---

## Vague 1 — Combat tactique (armes à distance, draft, prisonniers base) — ✅ TERMINÉE (session 7)

**Implémentée tel que spécifié ci-dessous**, avec les adaptations suivantes
(choix de conception, documentés dans SUIVI.md) :
- touche de mobilisation : `R` (comme RimWorld) au lieu de `D` — `D` est déjà
  utilisé par le pan caméra ZQSD/WASD ;
- pas de sélection multiple : la mobilisation et les ordres s'appliquent au
  colon sélectionné (sélection multiple → vague 8) ;
- menu contextuel remplacé par des actions directes au clic droit (déplacer /
  attaquer / soigner) avec ligne d'ordre visuelle ;
- capture/nourrissage automatiques via la Manutention (pas de désignation
  manuelle) ; les prisonniers restent basiques (🟡 dans SUIVI — la négociation,
  la vente et les cellules zonées arrivent vague 7) ;
- équipement automatique des meilleures armes au sol (comme les colons
  RimWorld avec « equip best ») + dépôt manuel depuis l'inspection.
**Fix bonus** : interruption vitale ne casse plus un job `eat` en cours (le
colon affamé gélait sur place en re-décidant chaque tick).

**Recommandé n°1 dans SUIVI.md.** Couvre §7 « Armes à distance », « Mobilisation
manuelle (draft) », « Prisonniers » (base).
**Prérequis** : vague 0 (ItemStack qualité, dégâts localisés).

### Étapes

1. **`defs.gd`** : ajouter `SK_SHOOT := "shooting"` + `SKILLS` (« Tir ») ;
   `const WEAPONS := {"bow": {dmg 9, range 18, cd 55, ammo null, prec 0.75, skill SK_SHOOT, cost {WOOD: 30}}, "crossbow": …, "pistol": …, "rifle": …, "sniper": …, "grenade_launcher": …}` chaque entrée : `dmg`, `range` (tuiles), `cd` (ticks), `ammo` (item id ou null), `prec` (0..1), `two_hand`.
   - Item `AMMO := "ammo"` (cat "res").
2. **`scripts/systems/combat.gd`** — `class_name Combat extends RefCounted` (méthodes statiques) :
   - `static func has_los(world: GWorld, a: Vector2i, b: Vector2i) -> bool` : Bresenham sur les tuiles ; bloquant si bâtiment `blocks` non-door ou terrain `cost <= 0`.
   - `static func cover_at(world: GWorld, t: Vector2i) -> float` : 0.3 si mur/rock adjacent, 0 sinon.
   - `static func shoot(shooter: Pawn, target, weapon_id: String) -> bool` : hit_chance = `prec` × f(distance vs range, compétence Tir, couverture, mouvement cible) ; si touché → `target.take_damage(dmg × qualité arme, shooter, part aléatoire pondérée, "bullet")` ; tracer visuel (ligne flash + `FloatText`) ; consomme 1 munition si `ammo`.
   - `static func explode(world: GWorld, center: Vector2i, radius: float, dmg: float)` : dégâts AoE sur pawns/raiders/bâtiments (`world.damage_building`), feu.
3. **`pawn.gd`** :
   - `var weapon := ""` (id WEAPONS, vide = mêlée), `var ammo_pouch := 0` ; inventaire d'armes = piles d'items spéciaux : représenter une arme comme un `ItemStack` d'un item par arme (ex. `item "weapon_bow"`, cat "weapon", `weapon` → id WEAPONS, qualifiable). `Pawn.equip(weapon_item_stack)` / `unequip()`.
   - `_fight_step()` : si arme à distance équipée et `dist > 1.5` et LOS et cooldown écoulé → `Combat.shoot(...)` ; sinon mêlée (existant). La compétence de combat = `SK_SHOOT` si arme équipée, `SK_MELEE` sinon (`_skill_for("fight")`).
   - Butin : `raider.gd die()` a une chance de dropper une arme (ItemStack weapon, qualité aléatoire).
4. **Draft** :
   - `Game.drafted: Array[Pawn]`, `Pawn.drafted := false` ; `Game.toggle_draft(pawn)`.
   - `Pawn._think()` : si `drafted`, ne rien faire (attend ordres) sauf besoins vitaux (faim < 12, sommeil < 6 → se soustraire du draft).
   - Sélection multiple : `main.gd` clic + `Shift` ajoute à la sélection/draft ; touche `D` = draft du sélectionné.
   - Ordres manuels (clic droit quand drafté) : `hud.gd` menu contextuel → `{"kind": "draft_move", "target": tile}`, `"draft_attack", foe`, `"draft_tend", patient}` ; gérés dans `Pawn._arrive/_work_step` comme des jobs normaux mais non annulables par le cerveau.
   - HUD : barre de draft (portraits + icône épée) en haut, sous la barre des colons.
5. **Prisonniers (base)** :
   - `Raider.surrender_chance` : dans `take_damage`, si `hp < 22 %` → chance de `surrendered = true` (s'arrête, mains sur la tête).
   - Job `capture` (WORK_DEFENSE ou WORK_HAUL) : immobiliser (entraves) puis porter jusqu'à une cellule. Bâtiment `B_BED_PRISON := "bed_prison"` (lit prison) + zone prison (`world.prison_zones` comme `stock_zones`).
   - `Prisoner` : flag sur Raider (`var prisoner := false`) + position cellule ; besoins : nourri (sinon évasion ou mort) ; interaction (clic sur prisonnier) : **Recruter** (devient Pawn, chance selon opinion/humeur) ou **Libérer**.
6. **UI** : onglet « Inventaire » dans `hud._inspect_pawn` (armes possédées, équiper/déséquiper, munitions) ; panneau prisonnier (boutons Recruter/Libérer/Nourrir auto).
7. **Tests** : `tests/test_ranged.gd` (placer 2 pawns, LOS clair vs mur, vérifier hit/miss et dégâts localisés ; couverture réduit la précision), `tests/test_draft.gd` (draft 2 colons, ordre move, vérifier exécution ; cerveau auto suspendu), `tests/test_prisoner.gd` (raider forcé low HP → surrender → capture → recruter → `Game.pawns.size()` augmente).
8. **Validation** : 3 tests existants + 3 nouveaux au vert.
9. **SUIVI.md** : §7 « Armes à distance » 🔴→✅, « draft » 🔴→✅, « Prisonniers » 🔴→🟡 (base) ; §9 barre draft ; global ~62 % → ~70 % ; historique « Session 5 — Combat tactique ».

### Pièges
- La compétence « Tir » doit apparaître dans l'onglet Travail : `Defs.WORKS[WORK_DEFENSE].skill` devient dynamique → gérer dans `hud._rebuild_work_panel` (afficher « Défense (Tir/Mêlée) »).
- `Combat.shoot` ne doit pas être bloquant dans la sim : pas d'allocation lourde par tick.
- Le draft ne doit pas empêcher les soins d'urgence : garder l'interruption faim/sommeil dans `Pawn.tick()`.

---

## Vague 2 — Profondeur sociale (traits, relations, passions, schedule, humeur avancée) — ✅ TERMINÉE (session 8)

**Implémentée tel que spécifié ci-dessous**, avec les adaptations et ajouts
suivants (choix de conception, documentés dans SUIVI.md) :
- joie : besoin `joy` avec pensées `bored`/`entertained` et loisir de secours
  sous 20 % même sans planning ; bâtiments **billard, échiquier, télévision**
  (textures procédurales dédiées, `joy_rate`, pensées propres) ;
- vêtements : représentés par un dictionnaire `apparel` (slots tête/torse/
  jambes, armure + usure, destruction) plutôt que par des items empilables
  (l'artisanat de vêtements arrive avec la vague 3) ;
- pyromanie : mini-couche incendies sur `world` (`fires` : consommation des
  plantes/bâtiments, propagation limitée, extinction, rendu flamme + lumière) —
  la vague 4 (météo/orage) branchera la foudre et l'extinction par pluie
  dessus ;
- crise : l'ancien `daze_until` est remplacé par l'état `ST_BREAK` +
  `break_id`/`break_until` (6 variantes) ; les besoins vitaux interrompent
  une crise (le colon affamé sort de sa beuverie pour manger) ;
- interactions sociales throttlées (tous les 250 ticks, paires à ≤ 8 tuiles,
  hors draft/sommeil/crise), 4 types pondérés par les traits (bienveillant/
  rude) ; transitions amitié/rivalité/amour/mariage/rupture + deuil à la mort ;
- save **v5** : personnalité (traits, backstory, âge, planning, vêtements,
  passions dans `skills`), relations, incendies ; migrations v2/v3/v4
  (personnalité régénérée pour les vieilles saves, planning « tout travail »,
  joie à 75 %) ;
- 4 nouveaux tests : `test_social`, `test_traits`, `test_schedule`, `test_ui`
  (panneaux) ; `test_save_migration` étendu (v5 + v4) ; `test_gameplay` migré
  (`daze_until` → `break_id`) ; fix d'un crash HUD (`_refresh_colonist_bar`
  référençait l'ancien champ).

**Recommandé n°2 dans SUIVI.md.** Couvre §2 : traits/backstories, passions,
relations, joie, schedule, âge, vêtements/armure (base), crise mentale 🟡→✅.

### Étapes

1. **`defs.gd`** :
   - `TRAITS := {"pyromaniac": {name, desc, effects…}, "gourmand": …, "hardworker": …, "coward": …, "brave": …, "sanguine": …, "night_owl": …, "optimist": …, "pessimist": …, "greedy": …}` (~15 traits) : effets = modifs de vitesse de travail, seuils de crise, poids d'événements sociaux.
   - `BACKSTORIES := {"orphan": {skills_bonus…}, "soldier": …, "farmer": …, "scholar": …, "merchant": …}` : compétences de départ + traits possibles.
   - `MENTAL_BREAKS := {"berserk": …, "binge_drinking": …, "wander": …(existant), "hide": …, "pyromania": …, "sadistic": …}` avec `can(pawn)` et comportement.
   - Nouvelles pensées dans `THOUGHTS` : `rivalry`, `friendship`, `love`, `broke_up`, `insulted`, `flirted`, `ate_fine_meal`…, `played_billiards`…
   - Bâtiments loisir : `B_POOL := "pool_table"`, `B_CHESS`, `B_TV` (cat mobilier, `joy: true`, `joy_rate`).
2. **`scripts/systems/social.gd`** — `class_name SocialSystem extends RefCounted`, instancié sur `Game.social` :
   - `var relations := {}` : clé `"%d_%d" % [idA, idB]` → `{opinion: float, tags: {friend, lover, rival, ex…}}`.
   - `tick()` (appelé depuis `Game.sim_tick` tous les ~250 ticks) : pour chaque paire de colons proches, chance d'interaction (compliment/insulte/flirt/dispute) pondérée par traits ; met à jour opinion + pensée des deux côtés ; mariages : si opinion > 80 et même case « lover » → pensée `married` (bonus mood).
   - `func opinion(a: Pawn, b: Pawn) -> float`.
3. **`pawn.gd`** :
   - `var traits: Array[String]`, `var backstory := ""`, `var age := 0.0` (années, +1 tous les 60 jours), `var schedule := []` (24 ints : 0 libre, 1 travail, 2 sommeil, 3 loisir), `var outfit := ""` (prêt-à-porter), `var apparel := {}` (vêtements/armure équipés : slots torso/legs/head).
   - `randomize_look(rng)` → appeler `randomize_personality(rng)` : backstory + 1–3 traits compatibles ; `skills[sk].passion` (0/1/2) ; `gain_xp` applique ×1.5/×2.25 si passion.
   - `_think()` : consulter `schedule[int(Game.hour())]` avant de prendre un job (2 = dormir même si pas fatigué, 3 = loisir → job `recreation` près d'un bâtiment joy).
   - Crise mentale : remplacer la logique `daze_until` unique par `start_mental_break()` qui choisit dans `Defs.MENTAL_BREAKS` selon traits (pyromaniac → pyromanie) et humeur ; état `ST_BREAK` avec comportement dédié (attaquer colons, boire, errer, se cacher) pendant une durée, puis retour.
   - Vêtements/armure : `take_damage` réduit dmg selon armure du slot de la partie touchée (ex. `armor_rating`), durabilité sur l'item qui s'use.
4. **`hud.gd`** : onglet « Histoire » (backstory + traits avec infobulles) et onglet « Social » (liste des autres colons, opinion, tags) dans `_inspect_pawn` ; onglet **Schedule** (grille 24 h éditable par colon, clic = cycle 0→1→2→3) dans les onglets du bas ; passion 🔥 dans `_rebuild_work_panel`.
5. **Tests** : `tests/test_social.gd` (simuler 5 jours, vérifier qu'au moins une relation/opinion a changé et une pensée sociale est apparue), `tests/test_traits.gd` (pawn pyromaniac forcé en crise → break « pyromania »), `tests/test_schedule.gd` (schedule sommeil la nuit → le colon dort aux heures dites).
6. **Validation** : tous les tests au vert.
7. **SUIVI.md** : §2 traits/backstories/passions/relations/joie/schedule/âge/vêtements 🔴→✅, crise mentale 🟡→✅ ; §9 onglets Schedule + icône passion ; global ~70 % → ~78 % ; historique « Session 6 — Profondeur sociale ».

### Pièges
- `Pawn.randomize_look` est appelé dans `Game._spawn_starting_colony` et `SaveLoad.load_game` : la personnalité doit être sérialisée (save v5) et regénérée au load si absente (`.get`).
- Le schedule par défaut doit être « tout travail » pour ne pas casser `test_gameplay`.
- Les interactions sociales ne doivent pas cibler les colons draftés/ennemis.

---

## Vague 3 — Économie & progression (argent, commerce, recherche, bills, factions, quêtes) — ✅ TERMINÉE (session 9)

> Réalisé : argent (piles de silver, trésorerie 250 au départ), `ResearchSystem`
> (22 nœuds / 7 branches, banc de recherche, métier Recherche + compétence
> Intellect), 14 recettes + bills (quotas « jusqu'à N », pause, qualité des
> fabrications), `Caravan` (commerce ~10 j, panneau achat/vente, prix selon
> goodwill + Négociation) et marchand orbital (100 argent, pod de largage),
> `FactionSystem` (4 factions, cadeaux, renforts alliés, raids attribués),
> `QuestSystem` (livraison, hospitalité via `Visitor`, réfugié ; max 3),
> repas fins/somptueux + intoxication alimentaire, onglets
> Recherche/Factions/Quêtes, save **v6** + migrations, optimisations perf
> (smoke 14,0 s). Écarts vs plan : arbre condensé (22 nœuds au lieu de ~80,
> même couverture de gameplay), renforts = 2 alliés temporaires (pas des
> colons), camp de bandits reporté à la carte du monde (vague 4, champ
> `bandit_camp` déjà prévu dans `QuestSystem`).

**Recommandé n°3 dans SUIVI.md.** Couvre §8 (tout), §3 « Bills », §4 « Qualité »
(fabrication), §5 « Repas de qualité ».

### Étapes

1. **`defs.gd`** : `SILVER` (déjà posé vague 0) ; `RECIPES` (craft) : `{"simple_meal": {in: {RICE: 3}, out: {MEAL: 1}, work: 650, bench: B_FIRE}, "fine_meal": {in: {MEAL: 1, BERRIES: 2}, out: {FINE_MEAL: 1}, …}, "bandage": …, "bow": {in: {WOOD: 30}, out: {WEAPON_BOW: 1}, bench: B_TABLE}, …}` ; `FINE_MEAL`, `LUXURY_MEAL` items ; bâtiment `B_RESEARCH := "research_bench"` (cost, `research: true`).
2. **Commerce** :
   - `Game.next_caravan_tick` ; tous les ~10 jours, spawn `Caravan` (nouveau `scripts/entities/caravan.gd`, Node2D qui marche jusqu'à la colonie, reste 2 jours, repart) avec `stock: Array[ItemStack]` + prix = valeur × f(goodwill).
   - UI panneau de commerce (clic sur marchand) : liste stock marchand + stock colonie, boutons acheter/vendre (1 / 10 / tout), solde silver affiché ; `Game.silver` = total_item(SILVER).
   - Marchand orbital : bouton « Appeler marchand orbital » (coûte 100 silver) → pod de largage après 1 jour (`world.add_item` près du camp + notification).
3. **`scripts/systems/research.gd`** — `class_name ResearchSystem extends RefCounted` sur `Game.research` :
   - `RESEARCH_TREE` dans defs : ~80 nœuds `{id, name, desc, cost, requires: [ids], unlocks: {buildings: [], weapons: [], plants: []}}` en ~10 branches (Agriculture, Construction, Armes, Défense, Médecine, Électricité…, la branche Électricité est le gate de la vague 5).
   - `var done := {}`, `var current := ""`, `var progress := 0.0` ; `tick()` appelé depuis `Game.sim_tick` si un colon travaille au `research_bench` (job `research` dans JobBoard, WORK_RESEARCH ajouté, skill nouveau `SK_INTELLECT := "intellectual"`) : points = `work_speed(SK_INTELLECT)`.
   - Quand `progress >= cost` → nœud débloqué, applique `unlocks` (`Defs.BUILDINGS[id].unlocked = true`, `BUILD_MENU` filtré, `WEAPONS` idem via `requires_research`).
   - UI : onglet « Recherche » plein panneau (arbre scrollable, nœud courant + barre de progression, liste des débloqués).
4. **Bills** :
   - `Building.bills: Array[Dictionary]` : `{recipe, count_mode ("forever"/"until"/"target"), target_n, paused}` ; sérialiser.
   - Job `craft` dans `job_board.gd` : pour chaque bâtiment avec `bench` non-blueprint ayant un bill actif et les ingrédients en stock à portée → job fetch+deliver+work (réutiliser le pattern fetch/deliver de `build`).
   - `Pawn.finish_job` « craft » : consomme `in`, produit `out` avec `quality` = f(compétence + inspirition aléatoire) si qualifiable.
   - UI : panneau du bâtiment (clic sur bâtiment) → liste des bills, « + Ajouter », réordonner (haut/bas), pause, supprimer ; recettes disponibles filtrées par bâtiment et recherche débloquée.
5. **Factions** — `scripts/systems/factions.gd` sur `Game.factions` : `FACTIONS := {"pirates": {hostile}, "tribe": …, "merchants": …, "empire": …}` chacun avec `goodwill: float` ; `Game.start_raid` choisit la faction hostile dont le camp est ciblé ; caravanes = faction « merchants » ; UI onglet « Factions » (goodwill, bouton « Envoyer un cadeau » (coûte des items, +goodwill), « Demander renforts » (coûte silver, spawne 2 colons alliés temporaires)).
6. **Quêtes** — `scripts/systems/quests.gd` sur `Game.quests` : générateur (tous les 2–4 jours, max 3 actives) : types « hospitalité » (visiteurs 3–5 jours, à nourrir/loger), « livraison » (N objets contre silver), « camp de bandits » (site sur la carte monde, à raser), « réfugié à soigner » ; récompenses : silver, items, goodwill, recrutement. UI onglet « Quêtes » (ou panneau alertes). Visiteurs = nouveaux PNJ `Visitor` (comme Caravan).
7. **Repas de qualité** : `FINE_MEAL`/`LUXURY_MEAL` donnent pensées `ate_fine_meal` (+12) / `ate_luxury` (+20) ; intoxication : si ROTTEN mangé → hediff `food_poisoning`.
8. **Tests** : `tests/test_economy.gd` (caravane forcée, acheter/vendre, solde cohérent), `tests/test_research.gd` (faire recherche au banc → nœud débloqué → bâtiment débloqué dans BUILD_MENU), `tests/test_bills.gd` (bill « until 10 meals » → production s'arrête à 10), `tests/test_factions.gd` (goodwill change, raid attribué à une faction).
9. **Validation** : tous les tests au vert + `analyze_hud` si UI lourde.
10. **SUIVI.md** : §8 tout 🔴→✅, §3 bills 🔴→✅, §4 qualité ✅, §5 repas qualité/intoxication 🔴→✅ ; §9 onglets Recherche/Factions/Quêtes ; global ~78 % → ~88 % ; historique « Session 7 — Économie & progression ».

### Pièges
- `BUILD_MENU` est statique dans defs : le filtrage par recherche se fait dans `hud._rebuild_architect_menu` (ne pas modifier la constante).
- Les bills ne doivent pas réserver les mêmes piles que la cuisine auto : priorité au bill manuel (réservation existante).
- Le marchand doit despawn proprement (comme `Raider._despawn`) et être sérialisé (save v6).

---

## Vague 4 — Environnement (saisons, météo, température, biomes, ruines, carte du monde) — ✅ TERMINÉE (session 10)

> Réalisé tel que spécifié, avec les adaptations suivantes (choix de conception,
> documentés dans SUIVI.md) :
> - **lutte anti-incendie** : nouveau métier `WORK_FIREFIGHT` (priorité 1 par
>   défaut, compétence Plantes) plutôt qu'un job de Manutention — les feux sont
>   des chantiers implicites, mais uniquement dans un rayon de 45 tuiles du camp
>   (au-delà, ils s'éteignent seuls) : évite que toute la colonie traverse la
>   carte pour chaque éclair d'orage ;
> - **foudre/canicule** : probabilité par passe météo (`strike`) au lieu d'un
>   risque par tick ; seuls les feux proches de la colonie déclenchent le toast ;
> - **pluie** : éteint 900 d'intensité par passe réussie (sinon un feu survivait
>   16 h de pluie) ;
> - **caravanes du joueur** : les colons embarqués sont sérialisés dans la
>   caravane (`SaveLoad.pawn_data`/`restore_pawn` mutualisés) et quittent
>   `Game.pawns` — pas de simulation à double carte ; résolution abstraite sur
>   site (commerce, fouille, assaut), retour avec butin ;
> - **avant-postes** : version simplifiée du « multi-sites » — rente d'argent
>   quotidienne versée au camp, fondables sur ruine fouillée ou camp rasé ;
> - **quête « raser le camp »** : branche `bandit_camp` du `QuestSystem`
>   activée (génération ~16 %, complétion automatique quand la caravane rase le
>   camp, échec au délai) ;
> - **température** : hypothermie < 4 °C ressentis, coup de chaleur > 36 °C
>   (isolation des vêtements, +5 °C abri murs, +12 °C feu de camp) ; le gel
>   extrême de la toundra hivernale reste jouable avec vêtements + abri ;
> - **fix bonus** : les montagnes reposent de nouveau toutes leurs roches
>   simples (régression introduite puis corrigée pendant la session : seuls les
>   gisements d'acier étaient générés) ; les piles de départ ne tombent plus sur
>   des tuiles d'eau (inatteignables) ;
> - **tests migrés** (monde généré modifié par les ruines) : `test_prisoner`
>   (spawn sur tuile franchissable), `test_bills` (≥ 11 riz restants),
>   `test_gameplay` (zone de stock dans le dégagement de départ, garanti sans
>   roche) ; save **v7** (biome, météo, carte du monde) — migrations v6 et
>   antérieures conservées.

**Recommandé n°4 dans SUIVI.md (avant la session).** Couvre §1 : biomes, saisons/météo, ruines,
carte du monde/caravanes/sites.

### Étapes

1. **Calendrier** dans `game.gd` : `func quarter() -> int` (4 quadrimestres de 15 jours), `func season() -> String` (« spring/summer/autumn/winter ») ; affichage dans `date_string()` (HUD) ; sérialiser via `tick` (déjà sauvé).
2. **Créer `scripts/systems/weather.gd`** — `class_name WeatherSystem extends RefCounted` sur `Game.weather_sys` :
   - `var current := "clear"`, `var until_tick := 0` ; `Defs.WEATHERS := {"clear": …, "rain": {move_mult 0.9, fire_risk…}, "snow": {move_mult 0.75}, "fog": {vision 12}, "storm": {fire_risk, lightning}, "heat_wave": …, "cold_snap": …}`.
   - `tick()` depuis `Game.sim_tick` tous les 1000 ticks : transition selon probabilités saisonnières + biome ; `Game.rng_event`.
   - Rendu : particules pluie/neige dans `world_view.gd _process` (nœud `GPUParticles2D` ou dessin custom léger), brouillard = overlay sombre + réduction visibilité (combat : range limité).
3. **Température** : `Game.ambient_temp()` = f(biome, saison, météo, heure — courbe jour/nuit) ; par pawn : température ressentie = ambiante + bonus abri (toit au-dessus : scan bâtiment `roof` dans un rayon) + proximité feu/chauffage ; si < 5 °C → hediff `hypothermia` (dps croissant), si > 40 °C → `heatstroke` ; vêtements chauds (vague 2) réduisent l'écart. Incendies : orage + sécheresse → départ de feu sur tuile bois/plante sèche (`world` : `fire` layer, propagation tous les N ticks), job « éteindre » (WORK_HAUL ou nouveau WORK_FIREFIGHT, skill plantes), pluie éteint.
4. **Biomes** : `WorldGen.generate(world, rng, biome := "temperate")` : biome modifie bruits, terrains (désert = SAND dominant + peu d'eau, toundra = GRAVEL + neige visuelle, jungle = végétation dense + RICH, aride = peu de ressources), palettes `Defs.T` couleurs overrides, faune (`game._spawn_fauna` selon biome), température de base. Écran « Nouvelle partie » (panneau au lancement dans `main.gd`) : choix du biome + seed.
5. **Ruines** : dans `worldgen`, disperser 3–6 ruines (amas de murs cassés `hp` bas, sarcophages = bâtiments `B_SARCOPHAGUS` fouillables, trésors) ; désignation « fouiller » (nouveau tool dans `hud._build_orders_menu`) → job `loot` (récompense aléatoire + risque piège : dégâts/explosion/insectes — lien vague 7).
6. **Carte du monde** — `scripts/systems/world_map.gd` sur `Game.world_map` :
   - Génération procédurale de sites : colonie (position), 4–8 camps de factions, 5–10 ruines, caravanes en déplacement (trajet animé).
   - UI plein écran (touche `M` ou bouton HUD) : planète/sites cliquables ; actions : « Envoyer une caravane » (sélection colons + items → trajet animé → arrivée site), « Fonder un nouveau site » (coûteux, débloque multi-sites simplifié : le site secondaire se simule en arrière-plan simplifié).
   - Sérialiser sites + caravanes.
7. **Tests** : `tests/test_weather.gd` (forcer transitions, vérifier move_mult pluie, feu qui se propage puis s'éteint sous la pluie), `tests/test_temperature.gd` (hiver + pas d'abri → hypothermia ; près d'un feu → pas d'hypothermie), `tests/test_biomes.gd` (generate désert vs toundra : comptages terrains/faune différents), `tests/test_worldmap.gd` (sites générés, caravane envoyée arrive).
8. **Validation** : tous les tests au vert.
9. **SUIVI.md** : §1 biomes/saisons/météo/ruines/carte du monde 🔴→✅ ; global ~88 % → ~93 % ; historique « Session 8 — Environnement ».

### Pièges
- La météo ne doit pas ralentir la sim : particules = rendu uniquement (`_process`), logique = ticks espacés.
- `WorldGen.generate` a une signature existante (`generate(world, rng)`) appelée dans `game.new_game` et les tests : ajouter le biome en 3ᵉ paramètre **avec valeur par défaut** pour ne rien casser.
- Température : ne pas tuer les colons pendant `test_gameplay` (seed 777, biome tempéré, printemps) — vérifier que ce test reste vert.

---

## Vague 5 — Électricité & bâtiments avancés — ✅ TERMINÉE (session 11)

**Recommandé n°5 dans SUIVI.md.** Couvre §4 : réseau électrique, réfrigérateur,
chauffage/clim, lampes, serrures, tourelles + §5 hydroponie/serres.
**Prérequis** : vague 3 (recherche débloque la branche Électricité), vague 1 (tourelles tirent via `Combat`).

### Adaptations par rapport au plan initial
- `PowerGrid` (`scripts/systems/power.gd`) : composantes connexes par adjacence
  4-voisins des bâtiments `power` (câble compris) ; tick réseau toutes les
  60 ticks **avant** `world.tick_items()` (carte `refrigerated` fraîche),
  tick tourelles toutes les 15 ticks.
- Tourelle : pas de réutilisation directe de `Combat.shoot` (le tireur y est un
  `Pawn`) — tir maison : cible la plus proche ≤ portée avec LOS Bresenham,
  précision 72 %, 14 dégâts, 1 munition/tir, tracer + texte « raté » identiques.
- Ravitaillement : jobs de type `haul` avec champ `fuel_to` (bois aux
  générateurs < 50 %, munitions aux tourelles < 40 %) plutôt qu'un métier dédié.
- Lampe : halos `PointLight2D` synchronisés au réseau toutes les 30 frames
  (dans `world_view._process`), pas de système de lumière générique.
- Porte automatique : `move_cost` ×1.0 si alimentée, sinon battant ×2.5 (le
  modèle de `B_DOOR` est conservé).
- Hydroponie : le bassin porte la plante posée par une zone de culture peinte
  dessus (semis/récolte à tuile adjacente, `sow` accepte une tuile non
  franchissable si elle porte un bassin) ; croissance ×1.5, fertilité 1.2.
- Court-circuit : 3 %/passe réseau par câble exposé (non « abrité » par des
  murs — réutilise `is_sheltered` de la vague 4) quand il pleut ; câble et
  porte auto ajoutés aux bâtiments inflammables (isolant).
- Serrures et qualité des meubles : **coupées** de la vague (faible valeur
  gameplay ici, reportées) — l'essentiel (réseau, frigo, tourelles, hydroponie)
  est livré.
- Save **v8** : charges d'accumulateurs sérialisées, `fuel`/`ammo` des
  bâtiments, `prime()` au chargement (états alimentés sans brûler de bois ni
  recharger les batteries — pas d'exploit save/load).
- Aperçu réseau : touche **P** — tuiles élec teintées (rouge = panne) + bilan
  « prod / conso / pile » au centroïde de chaque composante ; alerte HUD
  « Panne de courant » cliquable.
- Piège rencontré : `godot --headless -- --screenshot` ne rend jamais
  `frame_post_draw` (pilote facticiel) → capture bloquée à l'infini ; garde
  ajoutée dans `main.gd::_capture` (les captures se font en mode fenêtré).

### Étapes

1. **Créer `scripts/systems/power.gd`** — `class_name PowerGrid extends RefCounted` sur `Game.power` :
   - Graphe implicite par les bâtiments : defs `BUILDINGS[id].power := {produce: W, consume: W, battery: Wh, cable: bool}`.
   - `B_CABLE` (câble, walkable, peint au sol), `B_GENERATOR` (bois, produit), `B_WIND_TURBINE`, `B_BATTERY`, `B_LAMP` (consume, `light: true`), `B_FRIDGE`, `B_HEATER`, `B_COOLER`, `B_DOOR_AUTO`, `B_TURRET`, `B_HYDRO` (hydroponie).
   - `recompute()` (appelé quand un bâtiment élec est posé/retiré) : composantes connexes via câbles/bâtiments adjacents ; par composante : `production`, `consumption`, `battery_charge` ; si conso > prod → blackout (lampes éteintes, tourelles off, frigo off).
   - `tick()` : générateurs consomment 1 WOOD/… ticks → production ; batteries stockent le surplus (max Wh) et restituent ; **court-circuit** si `weather == rain` et câble non sous toit → chance d'incendie électrique (`world` fire + `damage_building`).
   - UI overlay : touche `P` → `world_view` dessine les composantes colorées + infobulle prod/conso/batterie.
2. **Comportements des bâtiments** (tick via `Game.sim_tick` ou `Building.tick`) :
   - Lampe : `light_glow` la nuit dans un rayon (déjà géré pour le feu de camp — généraliser via `world.light_sources`).
   - Frigo : zone 3×3 autour → `world.tick_items` ralenti ×10 dans la zone (flag `refrigerated` sur les tuiles) ; péremption normale ailleurs.
   - Chauffage/clim : modifient la température ressentie des colons dans leur zone (lien vague 4 `ambient_temp`).
   - Porte auto : `door` + s'ouvre au passage (pas de `move_cost` ×2.5) si alimentée.
   - Serrure : `B_DOOR` avec `lock: true` + `allowed_pawns` ; non-autorisé = bloquant.
   - Tourelle : bâtiment `B_TURRET` (consume élec + 1 AMMO par tir) ; tick : cible raider dans `range` avec LOS → `Combat.shoot`-like automatique.
   - Hydroponie : `B_HYDRO` (consume élec) + zone culture spéciale : croissance ×1.5, ne dépend pas de la fertilité du sol.
3. **Qualité des meubles** : `ItemStack.quality` des meubles construits = f(compétence construction) ; HP et « beauté » (pensée `beautiful_room` si somme beauté zone > seuil) — beauté = champ `beauty` dans BUILDINGS.
4. **Tests** : `tests/test_power.gd` (générateur + câble + lampe : prod > 0, lampe allumée la nuit ; débrancher → blackout ; pluie sur câble → court-circuit possible), `tests/test_fridge.gd` (viande dans zone frigo : rot divisé par ~10), `tests/test_turret.gd` (tourelle + raider à portée → raider prend des dégâts sans colon).
5. **Validation** : tous les tests au vert.
6. **SUIVI.md** : §4 électricité/réfrigération/chauffage/lampes/serrures/tourelles/qualité meubles 🔴→✅, §5 hydroponie/serres 🔴→✅ ; global ~93 % → ~96 % ; historique « Session 9 — Électricité & bâtiments avancés ».

### Pièges
- Le réseau doit se recalculer à chaque pose/démolition de câble/bâtiment élec : hook dans `world.add_building/remove_building` ou `world.dirty` → `Game.power.recompute()` différé (tous les 60 ticks si `dirty_power`).
- Ne pas casser `walkable()` : le câble est walkable, la tourelle bloque.
- La branche recherche « Électricité » (vague 3) gate ces bâtiments dans `BUILD_MENU`.

---

## Vague 6 — Animaux avancés — ✅ TERMINÉE (session 12)

Couvre §6 : diversité 30+ espèces, prédation, domestication/dressage,
production (lait/laine/œufs), reproduction, enclos + §9 onglet Animaux + §3 Restrictions.

### Étapes

1. **`defs.gd ANIMALS`** : 30+ espèces `{name, hp, speed, meat, diet ("herbivore"/"carnivore"), predator: bool, products: {MILK: {n, every_days}}, breed: {gestation_days, babies}, tameable: bool, trainable: [], biome_tags: [], c}`. Nouveaux items : `MILK`, `WOOL`, `EGG`, `LEATHER`.
2. **`animal.gd`** : champs `tame_progress`, `train_flags {}`, `owner: Pawn`, `zone_allowed` (restriction), `pregnant_until`, `age_days` ; IA : prédateurs affamés chassent colons/bétail (`target` comme Raider simplifié) ; herbivores fuient (existant) ; reproduction : adulte + adulte apprivoisé même espèce → gestation → bébé.
3. **Compétence/métier** : `SK_ANIMALS := "animals"` (« Animaux ») + `WORK_ANIMALS` dans `WORKS`/`WORK_ORDER` ; jobs : `tame` (nourrir approcher), `train` (répéter action → train_flags), `milk`/`shear`/`collect_eggs` (produits), `slaughter` (abattage domestique, malus mood), `release`.
4. **Enclos** : bâtiment `B_FENCE` (mur bas, bloque animaux non autorisés) + `B_FENCE_GATE` ; zone « animaux autorisés » = `world.animal_zones` (comme grow_zones).
5. **Prédation** : événement aléatoire « prédateur enragé » + spawn loups/ours près de la colonie ; alerte HUD ; chiens dressés « garde » (vague 7) les attaquent.
6. **UI onglet Animaux** (`hud._build_sub_panel`) : table de tous les animaux apprivoisés : espèce, santé, faim, obéissance, dressage (icônes), zone autorisée, statut (gestation…).
7. **Restrictions** (§3) : `pawn.allowed_zones: Array` (zones par pawn) + onglet Restrictions ; `world.walkable` reste, mais le cerveau (`JobBoard`) filtre les cibles hors zones autorisées.
8. **Tests** : `tests/test_animals.gd` (apprivoiser un cerf avec nourriture → `tame_progress` 100 ; traite : vache produit MILK tous les N jours ; reproduction : 2 adultes → bébé ; loup attaque un colon).
9. **Validation** : tous les tests au vert.
10. **SUIVI.md** : §6 tout 🔴→✅ ; §3 Restrictions + onglet Animaux 🔴→✅ ; global ~96 % → ~98 % ; historique « Session 10 — Animaux avancés ».

### Pièges
- `Animal._ready()` fixe `hp = def().hp` : comme pour Raider, restaurer les champs après `add_child` dans `SaveLoad`.
- Les prédateurs ne doivent pas spawner pendant `test_gameplay` (seed 777) ou alors loin : garder le comportement déterministe des tests existants.

---

## Vague 7 — Menaces avancées (raids variés, sièges, infestations, mécanoïdes, prisonniers complets) — ✅ TERMINÉE (session 13)

Couvre §7 : tireurs d'élite, sapeurs, sièges/mortiers, prisonniers complets,
tourelles/chiens de garde (lien vague 5/6), infestations, mécanoïdes, anciens dangers.

### Étapes

1. **Types de raids** : `Game.start_raid(force_size, raid_type := "melee")` avec `Defs.RAID_TYPES` : `melee` (existant), `sappers` (raiders avec explosifs : posent une charge sur mur/porte puis explosent — `Combat.explode`), `snipers` (raiders équipés armes distance, tirent de loin via `Combat.shoot`), `siege` (mortiers hors range qui bombardent la base : explosions aléatoires dans la base, dure 2 jours, puis contre-attaque), `drop_pods` (spawn au-dessus de la base avec effet visuel).
   - `raider.gd` : `var weapon := ""`, `var explosives := 0` ; IA : sniper tire si LOS et dist > 4 ; sapeur pose charge si bloqué.
2. **Prisonniers complets** : interactions : recruter (négociation, skill social vague 2), vendre à un marchand d'esclaves (caravane), exécuter, libérer contre rançon ; besoins : nourriture, confort ; risque d'évasion (si faim basse) → redevient raider hostile ; cellule = zone prison + lit prison (vague 1) + porte verrouillée.
3. **Infestations** — `scripts/systems/infestation.gd` : événement « ruche dans la roche/plancher » : spawn 5–15 insectes (`Animal` kinds `megaspider`, `megabeetle`, `spelopede`, `hive`), qui construisent des tunnels (creusent la roche : `damage_building` sur rock), mangent les stocks (prennent items) ; job « exterminer » ; la ruche (bâtiment `B_HIVE`) produit de nouveaux insectes tant qu'elle existe.
4. **Mécanoïdes & anciens dangers** : événement mid-game « vaisseau défectueux » : drop pods de `Mechanoid` (nouvelle classe ou Raider avec `mech: true`, hp/dmg élevés, immunisé blessures légères) — scythers (mêlée rapide), lancers (distance). Ancien danger simplifié : sarcophage ancien (ruine vague 4) qui se réveille.
5. **Chiens de garde** : animaux dressés « garde » (vague 6) attaquent automatiquement les hostiles proches.
6. **Tests** : `tests/test_raid_types.gd` (sapeur pose une charge et fait des dégâts AoE au mur ; sniper tire à distance ; siège déclenche des explosions), `tests/test_infestation.gd` (ruche spawn insectes, ils prennent de la nourriture), `tests/test_prisoner_full.gd` (recruter, vendre, évasion si affamé).
7. **Validation** : tous les tests au vert (notamment `test_raid` qui doit rester deterministic).
8. **SUIVI.md** : §7 tout 🔴→✅ ; global ~98 % → ~99 % ; historique « Session 11 — Menaces avancées ».

### Pièges
- `test_raid` force `Game.start_raid(4)` : garder la signature compatible (`force_size` 1ᵉʳ param, `raid_type` par défaut "melee").
- Les explosions doivent notifier le rendu (`world.dirty` + flash écran via HUD).

---

## Vague 8 — Interface avancée & polish — ✅ TERMINÉE (session 14)

Couvre §9 : onglets Animaux (fait vague 6) / Assign / Restrictions (fait vague 6) /
Schedule (fait vague 2) / Historique / Stats + filtres de recherche +
arborescence priorités par colon + raccourcis + options.

### Étapes

1. **Onglet Historique** (`hud.gd`) : `Game.history: Array` (ring buffer 500 entrées `{tick, text, type}`) alimenté par un signal `Game.log_event(text, type)` émis par tous les systèmes (morts, raids, quêtes, recherches, naissances…) ; UI liste scrollable avec filtres par type.
2. **Onglet Stats** : courbes dans le temps (nourriture, population, silver, goodwill) collectées tous les 6 h dans `Game.stats_history` ; dessin custom dans un `Control` (`_draw` polyline).
3. **Assign (uniformes)** : `pawn.outfit` = set de vêtements requis ; onglet Assign : matrice colons × tenues, éditer ; le cerveau ne prend que les jobs si tenue équipée (simplifié : filtre sur un métier).
4. **Filtres de recherche** : `LineEdit` au-dessus des listes longues (Architecte, bills, commerce, onglet Animaux) filtrant les boutons affichés.
5. **Arborescence priorités par colon** : dans l'onglet Travail, déplier un colon → toutes les cases 1–4 de tous les métiers éditables individuellement (en plus de la ligne globale).
6. **Raccourcis & options** : `main.gd _unhandled_input` : `D` draft, `M` carte du monde, `P` overlay élec, `H` historique, `Échap` fermer panneaux ; menu Options (plein écran, volume — factice si pas d'audio, vitesse par défaut).
7. **Tests** : `tests/analyze_hud.gd` étendu : capturer chaque nouvel onglet ouvert et vérifier visuellement (SUCCÈS si panneaux présents) ; `tests/test_ui.gd` headless : ouvrir/fermer chaque onglet, changer un schedule, vérifier `pawn.schedule`.
8. **Validation** : `smoke`, `test_gameplay`, `test_raid`, tous les tests de vagues, `analyze` + `analyze_hud` → SUCCÈS.
9. **SUIVI.md** : §9 tout 🔴→✅ ; global → **100 % (hors DLC)** ; historique « Session 14 — Interface avancée & polish ».

---

## Vague 9 — Médecine, Artisanat/Beauté, Serrures & Serres — ✅ TERMINÉE (session 15)

Clôture les systèmes manquants hors DLC de §2, §4, §5 et §8 (`SaveLoad.VERSION := 12`).

- **Médecine avancée** : grippe saisonnière (`flu`, épidémies d'automne/hiver via `trigger_flu_outbreak`) et prothèses bioniques (`Defs.BIONIC_PART`, `PawnHealth.install_bionic`, +15 % mobilité/manipulation/vue, pensée `installed_bionic`, bouton inspecteur et commerce).
- **Artisanat, couture & beauté** : `Defs.B_SCULPTURE` (`beauty: 18`, qualifiable), score de beauté des meubles (`Building.beauty_score()`, `GWorld.beauty_around()`, pensée `beautiful_room`), 5 recettes (`tailor_shirt`, `tailor_pants`, `tailor_cap`, `tailor_vest`, `craft_bionic`) et équipement automatique des tenues depuis le stock (`equip_outfit_from_stock`).
- **Serrures & serres** : `Building.locked` (porte verrouillable dans l'inspecteur, blocage A* via `GWorld.walkable`), serres chauffées (`Game.is_greenhouse_tile` → croissance ×1,35, gel hivernal ×0,25 dehors).
- **Test** : `tests/test_wave9.tscn` + migration v11→v12 dans `tests/test_save_migration.tscn`.

---

## Vague 10 — Structures complexes multi-tuiles & Draft multiple — ✅ TERMINÉE (session 15)

Clôture §1 (structures multi-tuiles), §7 (escouade en draft) et l'audit qualité/HUD (`SaveLoad.VERSION := 13`).

- **Complexes multi-tuiles** : `_complex_structures` (`worldgen.gd`) génère un avant-poste ancien 9×7 multi-pièces (`world.complex_sites`) avec porte d'entrée ouverte, salle d'accueil (`B_TABLE`, `B_SCULPTURE`, munitions), cloison interne, porte verrouillée de chambre forte (`B_DOOR` avec `locked = true`), batterie, sarcophage et butin technologique (`STEEL`, `MED2`, `BIONIC_PART`).
- **Draft multiple d'escouade** : `Game.selected_pawns`, `Game.select_add` (`Maj+Clic` carte/portraits), `Game.draft_squad()`, `Game.draft_squad_order()` (déplacement en formation / attaque / soin groupé), anneau doré multi-pions et bouton « Libérer tout ».
- **Stabilité & HUD** : cache de connectivité O(1) (`GWorld._recompute_regions`, `Building.lock_epoch`, `mark_unreachable` sur `source`/`stand`) évitant tout A* sur les salles scellées ; barre inférieure unifiée (`bottom_bar` sans superposition), grille Architecte multi-lignes (`HFlowContainer`) et affichage `Argent`/`Douleur`.
- **Test** : `tests/test_wave10.tscn` + migration v12→v13 dans `tests/test_save_migration.tscn`.

---

## Vagues 11–15 — Vagues 11 à 15 terminées

> Écarts constatés face au RimWorld Wiki (pages *Guides* + *Main Page*,
> déc. 2026) pour le **jeu de base** (hors DLC). Chaque vague suit les règles
> absolues §0.5 : tests verts avant/après, migration de save obligatoire, perfs
> smoke < 20 s, `SUIVI.md`/`README.md` à jour. Versions de save : **v14**
> (vague 11, ✅), **v15** (12, ✅), **v16** (13, ✅), **v17** (14, ✅),
> **v18** (15, ✅).

### Vague 11 — Sols, salles, propreté & besoins d'environnement — ✅ TERMINÉE (save v14, session 17)

Objectif : la couche « habitat » du wiki (*Floors*, *Rooms*, *Zones → nettoyage*,
*Needs* Confort/Beauté/Extérieur/Espace). Plan détaillé :

1. **`defs.gd`** : `FLOORS` (bois/pierre/métal/moquette : `cost`, `move_mult`,
   `beauty`, `cleanliness`, couleur) ; catégorie « Sols » dans `BUILD_MENU` ;
   `WORK_CLEAN := "cleaning"` dans `WORKS` + `WORK_ORDER` (entre `WORK_HAUL` et
   `WORK_BUILD` — l'onglet Travail itère déjà `WORK_ORDER`, `hud.gd:1419`) ;
   `FILTH_TYPES` (sang/vomi/débris/cendres/bouse) ; `ROOM_ROLES` (chambre, dortoir,
   salle à manger, cuisine, hôpital, labo, salle de séjour, prison, stockage) ;
   pensées (`ate_without_table`, `comfortable_bed`, `uncomfortable_bed`,
   `slept_in_dorm`, `slept_in_bedroom`, `dirty_surroundings`, `cramped_space`,
   `spacious_room`, `cabin_fever`, `beautiful_outdoors`, `ugly_outdoors`,
   `kitchen_in_bedroom`) ; nœud recherche `flooring` (débloque métal/moquette).
2. **`world.gd`** : `floors: PackedInt32Array` (−1 = sol nu, resize dans `setup()`)
   + `floor_plans: Dictionary` (chantiers de sol : `{floor_id, delivered, work_left}`)
   + `filth: Dictionary` (idx → `{type, amt}`) + `room_map`/`rooms`/`rooms_dirty`
   + `recompute_rooms()` (flood-fill 4-voisins sur tuiles sans bâtiment bloquant,
   **portes = murs**, appelé depuis `sim_tick` toutes les 60 ticks si dirty — poser
   `rooms_dirty = true` dans `add_building`/`remove_building` si `blocks`/`door`) ;
   `outdoor_beauty(v)` O(1) ; `move_cost(v)` × `move_mult` du sol (l'A* consomme
   déjà `world.move_cost`, `pathfinding.gd:74`) ; `flammable_at` inclut le sol bois ;
   `set_floor`/`floor_at`/`add_filth`/`clean_filth` posent `dirty[idx]`.
3. **`scripts/world/room.gd`** (`class_name Room extends RefCounted`) : `id`,
   `tiles`, `role := "none"`, stats cachées 600 ticks : `size()`, `cleanliness()`,
   `wealth()` (valeur items + bâtiments), `beauty()`, `impressiveness()`.
4. **`job_board.gd`** : job `build_floor` dans `_build_or_deconstruct` (même
   pattern livraison → construction que les plans ; refusé sur eau/bâtiment
   bloquant) + démolition de sol (désignation `deconstruct`, 50 % remboursé) ;
   `_clean(pawn)` pour `WORK_CLEAN` (scan throttlé 120 ticks comme `_fire_scan_cd`,
   rayon 60, tri `_sorted_candidates`, réservation `clean_<idx>`, `_stand_near`).
5. **`pawn.gd`** : `needs` (`pawn.gd:49`) += `comfort`, `beauty`, `outdoors`,
   `space` (départ ~60, pleine→vide en ~3 jours pour ne pas casser `test_gameplay`) ;
   calcul dans `_update_needs` (cadence 25 ticks, `pawn.gd:365`) : comfort = qualité
   du lit (`_try_start_sleep`, `pawn.gd:1101`), beauty = `room_at(tile()).beauty()`
   ou `outdoor_beauty`, space = `room.size()`, propreté salle ; pensées associées ;
   `ate_without_table` dans `_eat_step` (`pawn.gd:1050`, aucune table à ≤ 3 tuiles) ;
   spawn filth : sang dans `take_damage` (`pawn.gd:455`), vomi (hediffs), cendres
   dans `GWorld.extinguish`, bouse (tick animaux).
6. **Rendu** : `TexGen.floor(floor_id, variant)` + `TexGen.filth(type, variant)`
   (16×16 procédural, même style) ; `world_view._sync_tile` (`world_view.gd:414`)
   dessine le sol **par-dessus le terrain, sous plantes/bâtiments**, le filth
   par-dessus le sol.
7. **`hud.gd`** : outil `{"kind": "build_floor", "floor_id": …}` dans
   `apply_tool_rect` (`hud.gd:3057`, pose des `floor_plans` sur le rect) ;
   panneau « Salle » (rôle en OptionButton + taille/propreté/richesse/beauté) dans
   `_inspect_tile` (`hud.gd:2922`) ; 4 nouveaux besoins dans `_inspect_pawn`
   (`hud.gd:2632`).
8. **`game.gd`** : `sim_tick` (`game.gd:265`) → `world.recompute_rooms()` si
   `rooms_dirty` (toutes les 60 ticks) ; `new_game` reset floors/filth/rooms_dirty.
9. **`save_load.gd`** : `VERSION := 14` (sérialiser `floors`, `floor_plans`,
   `filth`, rôles des rooms ; `room_map` recalculé au load via `rooms_dirty`) +
   migration v13 → v14 (tout par défaut via `.get`).
10. **Tests** : `tests/test_wave11.tscn/.gd` (pattern `check()`/`SUCCÈS`/quit comme
	`test_wave9.gd`) : sol posé/livré/bâti/démoli + `move_cost` ; filth nettoyé via
	`find_job_for(p0, WORK_CLEAN)` ; boîte 5×5 → 1 salle, rôles, mur = 2 salles ;
	besoins & pensées (outdoors, cramped, ate_without_table, comfort lit) ; save v14
	aller-retour + migration v13. Validation : `smoke`, `test_gameplay`,
	`test_raid` + les 32 tests existants au vert, smoke < 20 s, `analyze`/`analyze_hud`.

### Vague 12 — Minage profond, minerais avancés & géothermie — ✅ TERMINÉE (save v15)

Implémentée : items `COMPONENT/GOLD/JADE/PLASTEEL/URANIUM/CHEMFUEL/CLOTH`, culture
**coton** (`P_COTTON`, nœud `cotton_cultivation`) ; `GWorld.deep` (filons
`{id, qty, revealed}` sous les montagnes, ~8 % des tuiles + roches du camp) et
`GWorld.geysers` (≥ 2 par carte, tuile GRAVEL franchissable) générés par
`worldgen._mountains` ; bâtiments `B_GROUND_SCANNER`, `B_DEEP_DRILL`,
`B_LONG_SCANNER`, `B_MOISTURE_PUMP`, `B_BRIDGE`, `B_WATERMILL`,
`B_STEAM_TURBINE` (catégorie Architecte « Minage & Énergie ») ; nœuds recherche
`deep_mining`, `advanced_minerals`, `geothermal_energy`, `hydraulics` ; métier
`WORK_DRILL` (Forage profond) et job `deep_drill` (`JobBoard._deep_drill`,
`Pawn._deep_drill_work_tick`, extraction d'un minerai par cycle) ; effets dans
`Game._deep_tick` (scanner géologique : `reveal_deep_near` rayon 8 ; pompe :
`drain_near` rayon 7 ; long-range scanner : gisement minier via
`WorldMapSystem.add_mining_site`) ; `PowerGrid.unit_output` (turbine 1200 W sur
geyser, moulin 600 W près de l'eau) ; ponts franchissables (`walkable`,
`move_cost`, `_recompute_regions`) ; rendu (`texture_gen` : 7 bâtiments, 7 items,
`vapor` ; `world_view` : panaches de geyser, marqueur de filon révélé) ; UI
(zones coton, inspection foreuse/scanners/turbine/pompe/moulin) ; `VERSION := 15`
+ migration v14 (`deep`/`geysers` par défaut). Test `test_deepmining.tscn` (41
vérifications) + les 33 tests existants.

### Vague 13 — Défense active : pièges, mortiers, firefoam, comms — ✅ TERMINÉE (save v16, session 19)

Implémentée : `scripts/systems/defense.gd` (`class_name DefenseSystem`) — **pièges IED**
(5 variantes incendiaire/EMP/mousse/antigrain/fumigène, `trigger_trap` déclenché au
passage des pillards dans `Raider._move`, usage unique, pose non adjacente), **mortier**
(`bombard` / `shell_tick`, portée 15–80, **sans ligne de vue**, impacts différés de
45 ticks, obusiers `SHELL_HE/INC/SMOKE`), **éteigneur à mousse** (`popper_tick`,
éteint un feu de sa salle, charges ravitaillées), **console de comms**
(`request_call` / `calls_tick` : renforts 200, marchand orbital 100, quête — réponse
sous 6 h) et **nuages de fumée** (`Game.smoke_zones`, vision réduite à 6 tuiles).
Définitions : 5 `B_IED_*`, `B_MORTAR`, `B_FIREFOAM_POPPER`, `B_COMMS_CONSOLE`, items
`SHELL_HE/INC/SMOKE`, catégorie Architecte « Défense », nœuds `ied_traps`,
`mortars`, `firefoam`, `comms_console`, 3 recettes d'obusiers. `Building` : `armed`,
`shells`, `foam_charges` ; `PowerGrid` : coupure EMP (`emp_component_at`) et
ravitaillement des éteigneurs ; `Game` : `smoke_zones` / `pending_shells` /
`pending_calls` ; HUD : inspection mortier/éteigneur/console et outil « Bombarder » ;
rendu : 8 textures HD + nuages de fumée. `SaveLoad.VERSION := 16` + migration v15.
Test `test_defense.tscn` (39 vérifications) + les 34 tests existants.

### Vague 14 — Drogues, maladies, conteurs & événements — ✅ TERMINÉE (save v17, session 20)

Implémentée : `Defs.STORYTELLERS` (Équilibré/Paisible/Aléatoire : courbe de points
de menace, tailles et intervalles de raid) et `Defs.SCENARIOS` (Rescapés du crash,
Tribu perdue, Explorateur fortuné, Nudité brutale) appliqués par
`Game.new_game(seed, biome, scénario, conteur)` ; `Game.threat_points()` /
`Game.raid_size()` pilotent `start_raid`. **`Defs.DRUGS`** (bière, herbe à fumer,
go-juice, wake-up, flake, ambroisie, luciferium, thé de psychite) avec hediffs
temporaires (`move_mult`, `work_mult`, `relief`, `heal`), **tolérance**, **overdose**
et **dépendance/sevrage** par colon (`Pawn.addictions/tolerance/drug_policy`, job
`drug`, bouton « Prendre » et politique dans l'onglet Tenues, recettes
Pharmacologie/Chimie avancée). Maladies **peste** (contagion entre colons proches
via `Game._disease_tick`), **paludisme**, **maladie du sommeil**, **retombées
toxiques**, avec **immunité** après guérison (`PawnHealth.immunities`, sérialisée).
**`EventSystem`** (`scripts/systems/events.gd`) : 15 événements pondérés selon le
jour/le biome/le conteur, effets persistants (aurore, éclipse, éruption solaire
coupant `PowerGrid`, retombées, hiver volcanique, bourdonnements psychiques) et
instantanés (vagabond, pod, débris, troupeau, animal apprivoisé, bétail, épidémie,
grappe mécanoïde). **Learning helper** : `Defs.LESSONS` déclenchées par
`Game.log_event(tag)`, panneau haut-droite avec bouton « Compris ». Rendu : 8
textures d'objets. `SaveLoad.VERSION := 17` + migration v16.
Test `test_wave14.tscn` (66 vérifications) + les 35 tests existants.

### Vague 15 — Caravane avancée, armure fine & QoL — ✅ TERMINÉE (save v18, session 21)

Implémentée : **armure fine** — types de dégâts canoniques `sharp/blunt/heat`
(`Defs.DMG_CANON` mappe cut/bullet/bite/explosion ; hediff `burn` pour la
chaleur), `dmg_type` + `ap` (pénétration d'armure) sur les `WEAPONS`,
protections par type dans `Pawn.take_damage` (plastron/casque/grèves d'acier,
vêtements en repli), **ceintures utilitaires** automatiques (`shield_belt`
amortit un coup avec cooldown, `jump_pack` bondit sous 35 % de vie,
`smokepop_belt` fume sous 40 %), recettes + nœuds `plate_armor`/`utility_belts`,
équipement auto étendu, retrait depuis l'inspecteur, textures des 6 pièces.
**Allow/Forbid** — `ItemStack.forbidden` (5ᵉ champ sérialisé),
`world.set_tile_forbidden`, filtrage JobBoard (haul, repas, armes, munitions,
cuisson, fetch), `Building.forbidden` sur les portes (walkable/A*), boutons
inspecteur, rendu rouge. **QoL bâtiments** — `minifiable` sur 10 meubles
(dépose → `minified_*` → réinstallation à qualité conservée, travail ÷ 4),
étagère (3 piles/tuile, `_stock_dest_for` conscient), lit médical + moniteur
de vitaux (`_hospital_care_mult` ×1.5/×2 en salle « hôpital » propre, nœud
`hospital`), ventilation (relais des appareils de température ×0.75 à
travers les murs). **Caravane avancée** — provisions (1 repas/membre/jour,
malus de pénurie), animaux de bât (cheval +40, dromadaire +60, bœuf musqué
+50 ; lenteur ≤ 25 % ; retour apprivoisé), foraging (bonus landmarks),
embuscades journalières (conteur + menace du site), campement au 3ᵉ jour
(8 h + soin), caravanes multiples, routes + landmarks dessinés sur la carte,
capacité limitant le butin (le surplus le moins précieux reste sur place).
`SaveLoad.VERSION := 18` (forbidden, minifiables, portes interdites, champs
de caravane, routes/landmarks) + migration v17 (tronquée aux 15 champs
bâtiment / 4 champs pile). Tests : `test_armor.tscn` (30 vérifications),
`test_qol.tscn` (32), `test_caravan2.tscn` (31) + les 36 existants
(`test_items` migré au format 5 champs, `test_save_migration` étendu v18).

---

## Vague 16 — Écran de démarrage & tutoriel guidé — ✅ TERMINÉE (session 22)

**Objectif** : accueillir le joueur — un écran de démarrage (le jeu ne se
lançait plus tout seul dans une partie) et un tutoriel optionnel de 14 étapes,
bloquant (jeu en pause, entrées filtrées), qui enseigne le principe et les
bases ; rejouable, sa progression sauvegardée.

**Écran de démarrage** : `MainMenu` (`scripts/ui/main_menu.gd`, CanvasLayer
20) — *Continuer la dernière partie* (sauvegarde rapide `user://colonie.save`,
grillée si absente, tooltip daté via `SaveLoad.quick_meta()`), *Charger une
partie* (liste des emplacements), *Tutoriel guidé*, *Nouvelle partie libre*,
*Options* (plein écran, volume, vitesse, biome/scénario/conteur/graine par
défaut), *Quitter*. `main.gd` ne lance plus `new_game()` au `_ready` : le HUD
reste invisible tant que `Game.world == null`, le menu se referme sur
`world_changed` (nouvelle partie ou chargement) ; les modes `--screenshot*`
ouvrent une partie libre directe.

**Options globales** : `GameOptions` (`scripts/util/options.gd`) — ConfigFile
`user://options.cfg` indépendant des sauvegardes (fullscreen, volume,
vitesse, prénoms, vignettage, défauts de nouvelle partie, tutoriel terminé),
chargées dans `Game._ready()`, écrites à chaque réglage (menu de démarrage et
onglet Partie & Options).

**Tutoriel guidé** : `TutorialSystem` (`scripts/systems/tutorial.gd`, nœud de
`Game`) consomme `Defs.TUTORIAL_STEPS` — 14 étapes `{kind: info|do, action,
target_ui, target_world, allow_keys, allow_camera}` : principe, caméra,
sélection, temps, zone de stock, abattage (≥ 3 arbres), culture, lit, feu de
camp, priorités de travail, nourriture, santé, recherche, mobilisation &
sauvegarde. Jeu en pause forcé (`speed 0`, vitesse restaurée en sortie) ;
`input_locked()`/`allowed_keys()` filtrent `main._unhandled_input` (clics
souris et touches de l'étape passent, Échap/F1 toujours) ; la caméra est
figée hors des étapes dédiées (`camera_rig`). Détection des gestes :
`action_seen()` pour les événements ponctuels (caméra, F5) + poll 0,25 s des
conditions du monde (zones, désignations, plans, priorité Cuisine ≤ 2,
draft). UI : `TutorialPanel` (progression 14 pastilles, Précédent/Suivant/
Passer l'étape/Passer le tutoriel à double confirmation, réduction en
pastille), `TutorialHighlight` (cadre doré clignotant sur la cible UI via
`HUD.tutorial_target`), `TutorialMarker` (anneau pulsant au point de départ,
centrage caméra). Le learning helper (vague 14) s'efface pendant le tutoriel ;
rejouable depuis Aide & Guide. Sauvegarde **v19** (`tutorial.state/step_index`,
reprise à l'étape courante au chargement, migration v18 sans clé → inactif).
Tests : `test_tutorial.tscn` (33 vérifications), `test_main_menu.tscn` (15),
`analyze_v16.tscn` (captures `-- --screenshot-start`/`-- --screenshot-tutorial`),
`test_save_migration` étendu v19, `test_qol` migré au contrat v19.

---

## Checklist de fin de vague (référence)

1. `smoke`, `test_gameplay`, `test_raid` + ensemble des `tests/test_*.tscn` → SUCCÈS (`rc=0`, 0 warning/leak)
2. Si UI modifiée : `-- --screenshot` + `analyze` + `analyze_hud` → SUCCÈS
3. `SUIVI.md` et `README.md` tenus à jour, aucun `print` de debug hors tests

## État de la feuille de route

```
✅ Vague 0 → ✅ Vague 1 → ✅ Vague 2 → ✅ Vague 3 → ✅ Vague 4 → ✅ Vague 5 → ✅ Vague 6 → ✅ Vague 7 → ✅ Vague 8 → ✅ Vague 9 → ✅ Vague 10
✅ Vague 11 → ✅ Vague 12 → ✅ Vague 13 → ✅ Vague 14 → ✅ Vague 15 → ✅ Vague 16
```

**Toutes les vagues 0 à 16 sont terminées et validées (100 % du périmètre hors DLC).**
La **vague 16** (écran de démarrage et tutoriel guidé) est livrée en save v19
avec ses deux tests dédiés (`test_tutorial`, `test_main_menu`). La
**vague 15** (armure fine, allow/forbid, minifiables, étagères, hôpital,
ventilation et caravane avancée) est livrée en save v18 avec ses trois tests
dédiés (`test_armor`, `test_qol`, `test_caravan2`).
Au-delà : brouillard de guerre temps réel, cartes multiples simultanées et contenus
inspirés des DLC (idéologies, royauté, génétique, anomalies).
