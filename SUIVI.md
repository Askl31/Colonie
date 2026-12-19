# 📋 Suivi des avancées — Colonie vs RimWorld

Ce fichier recense toutes les fonctionnalités de RimWorld et leur état
d'implémentation dans ce projet. À mettre à jour à chaque session de
développement.

**Légende**
- ✅ **Fait** — implémenté et couvert par un test
- 🟡 **Partiel** — implémenté en version simplifiée, améliorable
- 🔴 **Absent** — non implémenté
- 🚫 **Hors périmètre** — DLC / volontairement exclu

---

## Vue d'ensemble

| Domaine | Avancement | Détail |
|---|---|---|
| Monde & génération | **100 %** | ✅ carte procédurale, 5 biomes, saisons, météo, température, ruines, **structures complexes multi-tuiles (avant-poste verrouillé + coffre)**, carte du monde |
| Colons & besoins | **100 %** | ✅ faim/sommeil/joie/humeur/compétences/passions, traits, backstories, relations, planning, âge, vêtements (chemise/pantalon/casquette/gilet pare-balles + Assign), hypothermie/coup de chaleur, **grippe saisonnière, prothèses bioniques** |
| Travail & métiers | **100 %** | ✅ 14 métiers (dont Recherche, Fabrication, Lutte anti-incendie, Animaux, **Forage profond**), désignations, réservations, planning par colon, bills de production (dont couture & prothèse bionique), ravitaillement élec automatique (bois/munitions), restrictions de zones par colon, onglet Animaux, onglet Tenues (Assign) |
| Construction | **100 %** | ✅ 34 bâtiments construisibles (dont 11 électriques + clôture/porte de clôture + **sculpture qualifiable** + scanner géologique/foreuse/scanner longue portée/pompe/turbine/moulin/pont) + plans, **qualité & beauté des meubles**, **serrures de portes (verrouillage joueur & complexe verrouillé)**, lit de prison, blackout/batteries/court-circuit |
| Agriculture & cuisine | **100 %** | ✅ riz, pomme de terre, maïs, baies, guimauve, cuisine (dont repas fins/somptueux), péremption (ralentie ×10 par frigo), intoxication alimentaire, hydroponie hors-sol ×1.5, **serres chauffées (×1.35 sous abri chauffé/éclairé, gel hivernal ×0.25 dehors)** |
| Animaux | **100 %** | ✅ 15 espèces par biome, pâture/faim, prédation, bêtes enragées, apprivoisement, dressage (obéissance/garde), production (lait/laine/œufs + cuir), reproduction, enclos & clôtures, câlins, achat aux caravanes |
| Combat & menaces | **100 %** | ✅ mêlée, armes à distance (LOS/couverture/munitions), **draft individuel ou multiple (Maj+Clic / escouade)**, raids variés (assaut, tireurs d'élite, sapeurs explosifs, sièges au mortier, pods de largage), factions, renforts alliés, médecine, dégâts localisés, incendies/pompiers, tourelles, chiens/loups/ours de garde, prisonniers complets, infestations d'insectes, mécanoïdes, anciens dangers |
| Économie & progression | **100 %** | ✅ argent, commerce (caravanes + bétail + orbital + bioniques/tenues), recherche (30 nœuds, 9 branches), bills/qualité, **artisanat avancé (sculpture, couture, prothèse bionique, beauté des salles)**, factions (4), quêtes (4 types), carte du monde, caravanes du joueur, avant-postes |
| Interface | **100 %** | ✅ **écran de démarrage** (Continuer/Charger/Tutoriel/Partie libre/Options/Quitter), **tutoriel guidé 14 étapes bloquantes** (panneau, cadre clignotant, anneau monde, rejouable), HUD RimWorld complet, alertes cliquables (incendie, panne de courant, bêtes enragées, infestation), barre de mobilisation (individuelle & escouade), inventaire, onglets Planning/Animaux/Accès/Recherche/Factions/Quêtes/Monde/Tenues/Historique/Stats, filtres de recherche, arborescence priorités par colon, inspecteur (prothèse bionique, qualité/beauté, verrou de porte, substances), **learning helper** (leçons contextuelles), menu système + Options (conteur & scénario), **menu Graphismes** (préréglages, affichage, résolution, échelle UI, VSync, FPS, effets), **HUD v3** (alertes triées et nommées, journal d'événements, flèches hors écran, inspecteur à onglets + actions contextuelles, barre du bas groupée avec raccourcis F2–F8), **HUD v2** (tendance des ressources ▲/▼, bandeau PAUSE, pastille de mode, portraits d'état), aperçu réseau élec (P) |
| **Vagues 0–14 (hors DLC)** | **100 %** | vagues 0 à 14 complètes — implémentées et testées (save v17) |
| **Vague 15** | **100 %** | armure fine & types de dégâts, allow/forbid, minifiables, étagères, hôpital & ventilation, caravane avancée (provisions, animaux de bât, embuscades, campement, routes & landmarks) — implémentées et testées (save v18) |
| **Vague 16** | **100 %** | écran de démarrage (6 actions), tutoriel guidé 14 étapes (pause, verrouillage, détection d'actions, reprise save), options globales `user://options.cfg` — implémentées et testées (save v19) |
| **Qualité & robustesse** | **~98 %** | sessions 23–26 : audit, ~30 bugs corrigés, sauvegarde atomique + chargement transactionnel, index des bâtiments par catégorie, simulation et rendu ~2× plus rapides, `hud.gd`/`game.gd`/`pawn.gd`/`job_board.gd` découpés en modules, tests `test_audit_fixes` / `test_save_roundtrip` / `test_minor_ai` / `test_minor_systems` + bancs `bench_sim` / `bench_big` / `--bench-render` ; reste : points mineurs (voir « Dette technique connue ») |

---

## 1. Monde & génération

- ✅ Carte 150×150 procédurale : lacs, rivière, montagnes, forêts, clairière de départ
- ✅ Terrains : terre, terre riche (fertilité), sable, gravier, marais, eau (blocs le passage)
- ✅ Ressources naturelles : roche (pierre), acier compacté, chêne, bouleau, buisson à baies, guimauve, herbe décorative
- ✅ **Flore variée (session 34)** : 14 espèces ajoutées — arbres à bois (érable, hêtre, mélèze, sapin enneigé, baobab, palétuvier, kapokier, arbre de Josué), buissons (arbuste fleuri, saguaro), décors (fleurs sauvages, hautes herbes, roseaux près de l'eau, lichens) ; chaque biome a ≥ 3 essences et ≥ 7 espèces ; **feuillage saisonnier** des caducs (chêne, bouleau, érable, hêtre, mélèze) : vert tendre, vert, couleurs d'automne, branches nues (enneigées en biome froid)
- ✅ Faune de départ : cerfs et lapins (errance, fuite)
- ✅ Cycle jour/nuit avec éclairage (aube/crépuscule chauds, lumières des feux)
- ✅ **Saisons (vague 4)** : 4 saisons de 15 jours (année de 60 jours), affichées
  dans la barre de temps (`Game.season()`, `Defs.SEASONS`)
- ✅ **Météo (vague 4)** : `WeatherSystem` — ciel dégagé, pluie, neige, brouillard,
  orage (foudre qui allume des incendies + flash rendu), canicule, vague de froid ;
  tirage pondéré par biome et saison, rendu plein écran (particules pluie/neige,
  voiles de brouillard, teintes de température), pluie qui éteint les feux,
  brouillard qui limite la portée de vue (12 tuiles), pluie/neige qui ralentissent
- ✅ **Température (vague 4)** : `Game.ambient_temp()` = f(biome, saison, heure,
  météo) ; ressentie = abri derrière des murs (+5 °C) + proximité d'un feu de camp
  (+12 °C) + isolation des vêtements ; sous 4 °C → **hypothermie**, au-delà de
  36 °C → **coup de chaleur** (hediffs existants désormais actifs), résorption au
  chaud/frais, pensées « il caille » / « chaleur écrasante »
- ✅ **5 biomes (vague 4)** : Forêt tempérée (référence), Désert brûlant, Brousse
  aride, Jungle humide, Toundra gelée — terrains, végétation, roches, clairières
  fertiles, faune (10-30), poids de météo et températures modulés ; choix à la
  création d'une carte (Menu → Partie & Options)
- ✅ **Lutte anti-incendie (vague 4)** : métier dédié (priorité 1) — les colons
  éteignent les feux proches de la colonie (pyromanie, foudre, sécheresse) ;
  alerte colonie « Incendie ! » cliquable
- ✅ **Ruines anciennes (vague 4)** : 3-6 amas de murs de pierre ébréchés avec
  sarcophages fouillables (ordre Fouiller : argent/acier/médecine, 18 % de piège
  explosif ancien)
- ✅ **Carte du monde (vague 4)** : sites procéduraux (villages alliés, camps de
  bandits, ruines), caravanes du joueur (1-3 colons, voyage aller/retour simulé,
  mission commerciale / fouille / assaut), fondation d'avant-postes à rente
  d'argent ; panneau plein écran (touche M ou onglet Monde)
- ✅ **Structures complexes multi-tuiles (vague 10)** : avant-poste ancien 9×7 multi-pièces (salle d'entrée avec table, sculpture et batterie, salle forte séparée avec porte verrouillée et sarcophage ancien), butin (acier, médecine avancée, prothèse bionique, munitions), génération déterministe à distance du départ (`complex_sites`)
- ✅ **Minage profond & géothermie (vague 12)** : **filons cachés** sous les montagnes (composant, or, jade, plasteel, uranium, acier), **scanner géologique** (révèle les filons dans son rayon), **foreuse profonde** (métier Forage profond, extraction d'un minerai par cycle), **scanner longue portée** (gisements miniers sur la carte du monde) ; **geysers de vapeur** + **turbine géothermique** (électricité sans carburant) ; **pompe à humidité** (assèche eau et marais), **ponts** franchissables et **moulin à eau** (électricité au bord de l'eau). *(Routes & landmarks livrés en vague 15.)*

## 2. Colons & besoins

- ✅ Faim (2 jours), sommeil (lits ou sol, malus d'humeur), **joie** (s'érode
  sans loisir, se recharge aux bâtiments de divertissement)
- ✅ Humeur + **45 pensées** (nourriture, sommeil, joie, combat, soin, douleur,
  maladie, recrutement, social : compliment/insulte/flirt/amitié/rivalité/
  amour/mariage/rupture/deuil…)
- ✅ **Crises mentales multiples** : sous le seuil personnel d'humeur (décalé
  par les traits), le colon craque — mineures : errance triste, repli,
  beuverie (+ gueule de bois) ; majeures : furie meurtrière, rage sadique,
  **pyromanie** (réservée au trait pyromane : vrais incendies qui se
  propagent, consumment plantes et bâtiments puis s'éteignent)
- ✅ **8 compétences avec XP** : Construction, Minage, Plantes, Cuisine, Mêlée, **Tir**, Médecine, **Intellect** (vague 3 : vitesse de recherche)
- ✅ **Passions** par compétence (0-2 flammes) : XP ×1.5 / ×2.25, affichées
  dans l'onglet Travail et l'inspection
- ✅ **Traits de personnalité** (16) : sanguine, optimiste, pessimiste,
  dépressif, travailleur acharné, paresseux, coureur, brave, lâche,
  bienveillant, rude, gourmand, pyromane, oiseau de nuit, volonté de fer,
  nerveux — effets sur humeur, vitesse de travail/déplacement, seuil de
  crise, fuite, interactions sociales, faim
- ✅ **Backstories** (10) : enfant des rues, ancien soldat, fermier, guérisseuse,
  traqueur, mineur, forgeron, cuisinier, colporteur, bagarreur — bonus de
  compétences, passion garantie et traits associés
- ✅ **Âge** (21-47 ans au départ, +1 an tous les 60 jours)
- ✅ **Relations sociales** : interactions de proximité (discussion,
  compliment, insulte, flirt) pondérées par les traits ; opinions
  bidirectionnelles, amitié (opinion ≥ 45), rivalité (≤ −30), amour
  (flirt + opinion ≥ 55), **mariage** (opinion ≥ 80), rupture, deuil des
  proches ; visible dans la section Social de l'inspection
- ✅ **Planning 24 h par colon** (onglet Planning) : chaque heure programmable
  Libre/Travail/Sommeil/Loisir ; coucher et lever imposés aux heures dites ;
  pensées `bored`/`entertained` liées à la Joie
- ✅ **Vêtements & armure (base)** : tunique, pantalon, casquette ou veste de
  cuir équipés au départ ; absorbent une part des dégâts de la partie couverte
  (torse/jambes/tête) et s'usent jusqu'à destruction
- ✅ Santé (PV), famine mortelle, soin au lit, docteur
- ✅ Noms FR, apparences aléatoires (couleurs, 13 coiffures) ; **genre homme/femme** (session 33) : prénom et dessin assortis (barbe, coiffure, silhouette, visage), ♂/♀ dans l'inspecteur
- ✅ **Corps détaillé par membre** : 8 parties (tête, torse ×2, bras, jambes, yeux),
  dégâts localisés pondérés (le torse encaisse), blessures qui saignent,
  infections depuis les blessures non soignées, cicatrices, douleur (pensée),
  jambes abîmées = lenteur, bras abîmés = travail ralenti ; tête ou torse
  détruit = mort ; l'hp global affiché reste 0..100 (compatible HUD)
- ✅ **Hypothermie et coup de chaleur (vague 4)** : déclenchées par la température
  ressentie (vêtements, abris, feux de camp), soignables, résorption naturelle
  au retour d'une température clémente
- ✅ **Grippe saisonnière (vague 9)** : épidémies d'automne/hiver (`flu`) ou événement dédié, immobilisation partielle et soin médical ; **prothèses bioniques (vague 9)** : objet `bionic_part` (fabriqué ou acheté) implantable via l'inspecteur (`install_bionic_on`), bonus permanent +15 % mobilité / manipulation / vue + pensée positive (`installed_bionic`)
- ✅ **Tenues complètes (vague 9)** : chemise, pantalon, casquette et gilet pare-balles fabriqués en couture ou achetés, équipement automatique depuis le stock selon la tenue assignée (`equip_outfit_from_stock`)
- ✅ **Besoins d'environnement (vague 11)** : **Confort** (qualité du lit), **Beauté** (salle/extérieur), **Extérieur** (outdoors), **Espace** (taille de salle) + pensées associées (ate_without_table, slept_in_dorm/bedroom, cramped, cabin_fever…) — calibrées pour ne pas punir en permanence
- ✅ **Maladies & drogues (vague 14)** : **peste** (contagieuse entre colons proches), **paludisme** (jungle), **maladie du sommeil** (climats chauds), **retombées toxiques** + **immunité** temporaire après guérison ; **8 drogues** (bière, herbe à fumer, go-juice, wake-up, flake, ambroisie, luciferium, thé de psychite) avec effets temporaires (humeur, douleur, vitesse/travail), **tolérance**, **overdose**, **dépendance** et **sevrage** (luciferium mortel), politique d'usage par colon (onglet Tenues) et bouton **Prendre** dans l'inspecteur

## 3. Travail & métiers

- ✅ **14 métiers** avec priorités manuelles 1→4 (table façon onglet Travail), dont
  **Recherche**, **Fabrication** (vague 3), **Lutte anti-incendie** (vague 4,
  priorité 1 par défaut), **Animaux** (vague 6 : apprivoisement, dressage,
  traite/tonte/œufs, abattage) et **Forage profond** (vague 12)
- ✅ **Restrictions de zones (vague 6)** : `allowed_zones` par colon (onglet Accès) — le cerveau (`JobBoard`) filtre les chantiers hors zone
- ✅ **Onglet Animaux (vague 6)** : liste du bétail apprivoisé, santé, faim, dressage, gestation, actions Abattre/Relâcher
- ✅ **Onglet Tenues / Assign (vague 8 & 9)** : uniformes configurables (pièces requises, équiper depuis le stock, matrice colons × tenues)
- ✅ Désignations : abattre, miner, récolter, démolir, chasser, annuler (drag rectangulaire)
- ✅ Réservations de cibles, blocage des chantiers inaccessibles, refus des postes de travail inatteignables
- ✅ Livraison des matériaux avant construction (cycles récupérer/livrer/bâtir)
- ✅ **Planning horaire par colon** (vague 2) — onglet Planning 24 h
- ✅ **Lutte anti-incendie** (vague 4) : tout feu proche de la colonie est un
  chantier implicite (désignation automatique)
- ✅ **Fouille des ruines** (vague 4) : désignation « Fouiller » (Ordres), job
  de manutention
- ✅ **Ravitaillement électrique (vague 5)** : les colons affectés à la
  Manutention apportent le bois aux générateurs à sec et les munitions aux
  tourelles (jobs de transport dédiés, sans désignation)
- ✅ **Bills de fabrication** (vague 3) : commandes par poste de travail
  (recette, mode « indéfini »/« jusqu'à N », pause), cycle
  apporter-les-ingrédients → travailler → produire ; la qualité du produit
  suit la compétence (voir §4), le bill s'arrête au quota
- ✅ **Équipement des tenues depuis le stock (vague 9)** : bouton dans Tenues + attribution automatique périodique selon le profil du colon
- ✅ **Nettoyage (vague 11)** : métier **Nettoyage** (priorité 3 par défaut) — saleté des tuiles (sang, vomi, débris, cendres, bouse) nettoyable, propreté des salles

## 4. Construction & bâtiments

- ✅ 23 bâtiments : mur bois, mur pierre, porte, lit, **lit de prison**, feu de
  camp (lumière + cuisson), table, tabouret, **table de billard, échiquier,
  télévision** (loisir : remontent la Joie, pensées dédiées), **banc de
  recherche** (vague 3) et la catégorie **Électricité** (vague 5) : câble,
  générateur à bois, éolienne, accumulateur, lampe, porte automatique,
  chauffage, climatiseur, réfrigérateur, tourelle, bassin hydroponique
- ✅ Plans de construction translucides, progression persistée, percement de mur libère les colons
- ✅ Démolition (50 % des ressources remboursées), dégâts de bâtiments (pillards)
- ✅ **Qualité des objets** (vague 3) : les fabrications aux postes de travail
  (armes…) portent une qualité Médiocre→Légendaire = f(compétence +
  inspiration) ; pastille colorée au sol et dans l'inspection, influe sur le
  prix de vente et les dégâts des armes ; le menu Architecte ne propose que
  les bâtiments débloqués par la recherche
- ✅ **Réseau électrique** (vague 5) : composantes connexes par câbles
  4-voisins, production (générateur 1000 W au bois, éolienne 300-900 W selon
  la météo), consommation (30-150 W par appareil), **accumulateurs** tampon
  (surplus stocké, déficit restitué), **blackout** quand production +
  réserve < consommation (alerte « Panne de courant » cliquable), brûlage
  du bois (1/2000 ticks), ravitaillement automatique par les colons (bois,
  munitions), **court-circuit** : un câble exposé à la pluie peut s'enflammer
  (3 %/min réseau) — couvrir son réseau le protège
- ✅ **Réfrigérateur** : rayon 3×3, péremption ralentie ×10 ; **chauffage**
  (+9 °C ressentis, rayon 4) et **climatiseur** (−9 °C) branchés sur la
  température ressentie de la vague 4 ; **lampes** allumées la nuit (halos) ;
  **porte automatique** fluide si alimentée (sinon battant lourd ×2.5)
- ✅ **Tourelle automatique** : cible le pillard le plus proche ≤ 9 tuiles avec
  ligne de vue, 72 % de précision, 14 dégâts, cadence 80 ticks, munitions
  apportées par les colons
- ✅ **Meubles de qualité, sculpture & beauté des salles (vague 9)** : lits, tables, tabourets, billard, échiquier, TV et **sculpture** (`B_SCULPTURE`, `beauty: 18`) portent une qualité Médiocre→Légendaire, PV modulés et score de beauté (`beauty_around`, pensée `beautiful_room` ≥ 12)
- ✅ **Serrures de portes (vague 9)** : verrouillage/déverrouillage joueur depuis l'inspecteur sur les portes (`Door`/`AutoDoor`, blocage A* et passage) et portes verrouillées dans les complexes anciens
- ✅ **Sols & salles (vague 11)** : **sols construisibles** (plancher bois, dalles de pierre, tôle, moquette : chantiers avec livraison, coût de déplacement, beauté, propreté, bloquent les cultures, démolition remboursée) et **salles** avec rôles (chambre, dortoir, salle à manger, cuisine, hôpital, labo…) et stats (propreté, richesse, beauté, espace, impressivité), panneau d'inspection de salle
- ✅ **Minage profond & énergie (vague 12)** : foreuse profonde + scanner géologique + scanner longue portée, pompe à humidité, pont, moulin à eau, turbine géothermique (geysers), nouveaux minerais (composant, or, jade, plasteel, uranium, carburant chimique)
- ✅ **Défense active (vague 13)** : **pièges IED** (incendiaire, EMP, mousse, antigrain, fumigène — posés au sol, armés, non adjacents, usage unique, déclenchés au passage des pillards), **mortier joueur** (obusiers HE/incendiaire/fumigène, tir indirect sans ligne de vue, portée 15–80, impacts différés), **éteigneur à mousse** (électrique, éteint un feu de sa salle, charges ravitaillées par les colons) et **console de comms** (renforts 200, marchand orbital 100, quête — réponse sous 6 h)
- ✅ **Drogues (vague 14)** : recettes à la table (recherche **Pharmacologie** : bière de baies, herbe, go-juice, wake-up, flake, thé de psychite ; **Chimie avancée** : luciferium), consommables depuis l'inspecteur ou automatiquement selon la politique du colon
- ✅ **Armure fine & meubles démontables (vague 15)** : **types de dégâts** tranchant/contondant/thermique (armes AP, brûlures), **plastron/casque/grèves d'acier** (protection par type), **ceintures utilitaires** automatiques (bouclier, jump pack, fumigène), **étagères** (3 piles/tuile), bâtiments **minifiables** (lit, table, tabouret, loisirs, lampe, sculpture, étagère : dépose → item → réinstallation à qualité conservée), **lit médical + moniteur de vitaux** (soins ×1.5/×2 en salle d'hôpital propre) et **ventilation** (relais des appareils de température à travers les murs)

## 5. Agriculture & cuisine

- ✅ Riz : semis, croissance par fertilité du sol, récolte automatique des cultures mûres
- ✅ **Pomme de terre et maïs** (vague 3) : débloqués par la recherche
  (Agriculture), semés depuis l'onglet Zones ; la fertilisation (recherche)
  accélère toutes les cultures de 15 %
- ✅ Récolte sauvage régénérante : baies, guimauve (médecine herbale)
- ✅ Cuisine : 3 riz ou viande → 1 repas (meilleure humeur que le cru)
- ✅ **Péremption des aliments** : chaque pile périssable vieillit (riz 30 j,
  viande 6 j, baies 10 j, repas 5 j, médecine 60 j) et devient de la
  nourriture avariée (comestible en dernier recours, mauvaise humeur) ;
  teinte verdâtre quand la fraîcheur est presque écoulée
- ✅ **Repas de qualité** (vague 3) : **repas fin** (pensée +12) et **repas
  somptueux** (+20) fabriqués au feu de camp (recettes débloquées par la
  branche Cuisine de la recherche) ; nourriture avariée → 30 % d'**intoxication
  alimentaire** (hediff `food_poisoning`, pensée « malade »)
- ✅ **Hydroponie (vague 5)** : bassin électrique — la plante installée
  dessus croît ×1.5 en fertilité hors-sol 1.2, insensible au sol sous-jacent
  (peindre une zone de culture sur le bassin) ; verrouillé par la recherche
- ✅ **Serres chauffées (vague 9)** : culture protégée sous abri fermé avec chauffage ou lampe allumée (`is_greenhouse_tile` → croissance ×1.35) ; gel hivernal extérieur ralenti à ×0.25 sans serre
- ✅ **Culture de coton (vague 12)** : zone de culture après la recherche « Coton » ; la récolte donne du **tissu**, utilisé pour coudre tunique et pantalon en coton

## 6. Animaux

- ✅ **15 espèces par biome (vague 6)** : cerf, lapin, renard, sanglier, poule, vache, mouton, cochon, cheval, labrador, chat, loup, ours brun, bœuf musqué, dromadaire ; textures procédurales HD dédiées
- ✅ Marquage pour la chasse (désignation + marque rouge)
- ✅ **Prédation & bêtes enragées (vague 6)** : les carnivores affamés chassent gibier et bétail ; meutes de loups/ours enragés en mid-game (alerte HUD cliquable)
- ✅ **Domestication & dressage (vague 6)** : outil/bouton Apprivoiser (nourrissage au métier Animaux), dressage **Obéissance** (suit son maître) et **Garde** (attaque les pillards et prédateurs enragés), câlins (`pet`)
- ✅ **Production animale (vague 6)** : lait (vache), laine (mouton, bœuf musqué), œufs (poule), cuir à l'abattage/chasse
- ✅ **Reproduction & enclos (vague 6)** : gestation des adultes apprivoisés → portées de petits déjà apprivoisés ; **clôtures**, **portes de clôture** et zones d'**Enclos** (`pen_zones`) ; achat de bétail aux caravanes

## 7. Combat & menaces

- ✅ Mêlée pour tous (compétence Mêlée, XP, dégâts selon niveau, localisation
  des coups sur le corps : chaque coup touche une partie pondérée)
- ✅ Riposte automatique, engagement via métier Défense, fuite si < 30 PV
- ✅ Raids programmés : premier vers le jour 6, puis tous les 3-5 jours, taille croissante (jusqu'à 14), **attribués à la faction hostile** (toast nominatif, vague 3) ; chaque raid repoussé réchauffe les factions non hostiles
- ✅ **Renforts alliés** (vague 3) : 200 argent aux colporteurs → 2
  combattants amis (anneau bleu) traquent les pillards hostiles puis repartent
- ✅ Percement des murs par les pillards si le chemin est bloqué, fuite si gravement blessés, butin d'acier
- ✅ Médecine : métier Docteur, +30 PV avec médicament / +15 sans, répit de 12 h, guérison au lit
- ✅ Retour visuel : dégâts flottants, flash de coups, barres de vie
- ✅ **Armes à distance** : 6 armes (arc, arbalète, pistolet, fusil, fusil de
  précision, lance-grenades) avec dégâts, portée, cadence, précision, qualité ;
  ligne de vue Bresenham (murs/roches/eau bloquent), couverture des murs
  adjacents (-30 %), précision selon distance/compétence Tir/mouvement de la
  cible, munitions pour les armes à feu (recharge auto depuis les stocks),
  équipement automatique d'une meilleure arme ramassée, tracés de tir,
  explosions AoE (`Combat.explode`)
- ✅ **Incendies & pompiers (vague 4)** : pyromanie, foudre d'orage et sécheresse
  allument des feux qui se propagent ; le métier Lutte anti-incendie (priorité 1)
  les combat à l'eau (seau animé) dans un rayon de 45 tuiles autour du camp, la
  pluie les éteint ; alerte « Incendie ! » cliquable
- ✅ **Mobilisation manuelle & escouade (draft, vague 1 + vague 10)** : `R` suspend le cerveau d'un colon ou d'une **escouade sélectionnée (`Maj+Clic` sur carte ou portraits)** ; clic droit = déplacer en formation / attaquer / soigner un allié ; barre de mobilisation + bouton « Libérer tout » ; besoins vitaux prioritaires ; `R` ou « Libérer tout » rend la main au cerveau
- ✅ **Prisonniers complets (vague 1 + vague 7)** : reddition des pillards
  gravement blessés (drapeau blanc), capture automatique vers un **lit de
  prison**, nourrissage automatique ; **interactions complètes** : recrutement par
  négociation sociale (chance modulée par repas reçus, faim et compétence
  Sociale), libération contre **rançon (+75 argent)**, libération simple,
  **vente à une caravane** (marchand présent), **exécution** (malus d'humeur
  `executed_prisoner`) ; risque d'**évasion** dès que la faim passe sous 15 %
- ✅ **Variété de raids (vague 7)** : **5 types** (`Defs.RAID_TYPES`) — assaut
  mêlée, **tireurs d'élite** (armés à distance : arc/arbalète/pistolet/fusil/sniper),
  **sapeurs** (charges explosives pour éventrer murs et portes), **sièges au
  mortier** (bombardement de la base pendant 2 jours avant l'assaut, pensée
  `siege_fear`) et **pods de largage** (atterrissage direct près du camp)
- ✅ **Tourelles & animaux de garde (vague 5/6/7)** : tourelles automatiques
  (alimentées, munitions, LOS) + chiens/loups/ours dressés « Garde » engageant
  pillards, bêtes enragées et insectes d'infestation
- ✅ **Infestations d'insectes (vague 7)** : `InfestationSystem` — ruche
  souterraine (`B_HIVE`) apparaissant en mid-game avec **mégascarabées**,
  **spélopèdes** et **mégaraignées** (textures dédiées), engendrement continu de
  renforts, creusement des roches et pillage de nourriture ; destruction de la
  ruche par les colons, pensée `infestation_fear`, alerte HUD cliquable
- ✅ **Mécanoïdes & anciens dangers (vague 7)** : vaisseau mécanoïde défectueux
  (`start_mech_ship`) larguant **Faucheurs** (mêlée rapide) et **Lanciers**
  (tir à distance), immunisés à la fuite et à la reddition, butin d'acier ;
  **anciens dangers** déclenchables à la fouille de ruines (14 %) réveillant un
  groupe de mécanoïdes ou une infestation
- ✅ **Armure fine (vague 15)** : **types de dégâts** canoniques sharp/blunt/heat avec canonisation des alias historiques (cut/bullet/bite → sharp, explosion → blunt), **pénétration d'armure (AP%)** par arme (balles perforantes, masses écrasantes), **protections par type et par partie du corps** (plastron/casque/grèves d'acier + vêtements existants en repli), hediff **brûlure** pour le thermique, et **ceintures utilitaires** à usage automatique (bouclier amortissant un coup avec cooldown, jump pack bondissant à l'opposé de l'agresseur sous 35 % de vie, smokepop déployant un nuage de fumée sous 40 %) — usure jusqu'à la casse, équipement/retrait depuis l'inspecteur
- ✅ **Défense active (vague 13)** : pièges IED et mortier joueur (voir §4), nuages de fumée (vision réduite à 6 tuiles) et coupure EMP du réseau électrique

## 8. Économie & progression

- ✅ **Argent (silver)** : trésorerie = piles d'argent au sol/stock (départ
  250), affichée dans les ressources ; sert aux achats, cadeaux, renforts,
  marchand orbital
- ✅ **Commerce** : caravanes de faction (colporteurs ou tribu) arrivant tous
  les 8-12 jours — elles marchent jusqu'au camp, échangent ~2 jours
  (bannière dorée) puis repartent ; panneau d'échange (achat ×1/×10/tout,
  vente idem) avec prix modulés par le goodwill de la faction et la
  recherche « Négociation » (±8 %) ; le marchand vend ~1,5× la valeur et
  rachète ~0,55× ; budget d'achat propre à la caravane
- ✅ **Marchand orbital** : recherche « Balise orbitale » + 100 argent →
  pod de largage près du camp ~1 jour plus tard (argent, acier, médecine
  propre, munitions)
- ✅ **Recherche** : arbre de **30 nœuds en 9 branches** (Cuisine,
  Agriculture, Médecine, Armes, Loisir, Construction, Commerce, Électricité,
  Minage — Électricité ouvre la catégorie du même nom de l'Architecte, vague 5) ; banc de
  recherche (30 bois, 10 pierre),
  métier Recherche (compétence Intellect), sélection d'un projet, barre de
  progression, déverrouillage des recettes, bâtiments et cultures
- ✅ **Fabrication & bills** : 21 recettes aux postes (feu : repas
  simples/fins/somptueux/de survie ; table : bandages, médecine propre,
  munitions, arc, arbalète, pistolet, fusil, fusil de précision,
  lance-grenades) ; commandes par poste (mode indéfini ou « jusqu'à N »,
  pause), livraison des ingrédients sur la tuile du poste, qualité du
  produit = f(compétence + inspiration)
- ✅ **Factions** (4) : Pirates des Terres Rouges (hostiles, −60), Tribu de
  la Rivière (+20), Ligue des Colporteurs (+40), Ancien Empire (0) ;
  goodwill −100..+100, cadeaux diplomatiques (50 argent → +10), demande de
  renforts (200 argent, goodwill ≥ 20), meilleurs prix à bon goodwill,
  raids attribués à la faction hostile
- ✅ **Quêtes** : générateur (tous les 2-4 jours, max 3 actives, échéance
  4 j) — livraison de marchandises (N objets contre argent + goodwill),
  hospitalité (2-3 visiteurs à nourrir 3 jours comme des prisonniers),
  réfugié à soigner ; onglet Quêtes avec bouton « Livrer » et complétion
  automatique
- ✅ **Carte du monde & caravanes du joueur (vague 4)** : sites procéduraux
  (villages alliés, camps de bandits, ruines), caravanes de 1-3 colons qui
  quittent la carte, agissent (commerce, fouille, assaut) et reviennent avec le
  butin ; **avant-postes** fondables sur les sites épuisés (rente quotidienne) ;
  **quête « raser le camp de bandits »** complétée par l'assaut d'une caravane
- ✅ **Artisanat avancé, couture & bioniques (vague 9)** : 5 nouvelles recettes (chemise, pantalon, casquette, gilet pare-balles, prothèse bionique `craft_bionic`), sculpture en bois/pierre (`B_SCULPTURE`), meubles qualifiables (lits, tables, tabourets, loisirs, sculpture) influant sur la beauté de la pièce (`beauty_around`, pensée `beautiful_room`) ; achat de bioniques & gilets aux caravanes
- ✅ **AI storytellers, scénarios & événements (vague 14)** : conteurs **Équilibré / Paisible / Aléatoire** (courbe de points de menace → taille et fréquence des raids) et **4 scénarios** (Rescapés du crash, Tribu perdue, Explorateur fortuné, Nudité brutale) choisis dans le menu Partie & Options ; **15 événements aléatoires** (`EventSystem` : aurores, éclipse, éruption solaire, retombées toxiques, hiver volcanique, grappe mécanoïde, bourdonnements psychiques, vagabond, pod écrasé, débris de vaisseau, migration de troupeau, animal apprivoisé, bétail égaré, épidémie)
- ✅ **Caravane avancée (vague 15)** : **provisions** embarquées depuis le stock (1 repas/membre/jour, faim et malus en cas de pénurie), **animaux de bât** (cheval +40, dromadaire +60, bœuf musqué +50 de portage ; lenteur cumulée ≤ 25 %), **foraging** en route (bonus près des landmarks), **embuscades** journalières (résolution pondérée par la force de la caravane, la menace du site et le conteur — butin ou blessés), **campement** au 3ᵉ jour (8 h de repos qui soignent), **plusieurs caravanes simultanées**, **routes** entre sites proches et **landmarks** (lac, col, bosquet) sur la carte du monde, capacité limitant le butin ramené (le surplus le plus lourds reste sur place)
- 🚫 Multijoueur (mod communautaire)

## 9. Interface

- ✅ HUD fidèle : barre des colons (humeur/santé), ressources en haut-droite, alerte raid, temps/date en bas-droite, Architecte en bas-gauche avec coûts (filtrés par recherche), onglets Ordres/Zones/Travail/Planning/Recherche/Factions/Quêtes, grande table des priorités, panneau d'inspection (portrait, tâche, besoins, compétences, pensées)
- ✅ Infobulles, bannière d'alerte, toasts, indication d'outil contextuelle, prénom au-dessus du colon sélectionné
- ✅ Barre des colons cliquable (sélection + suivi caméra)
- ✅ **Menu système modal** : onglets Sauvegardes (emplacements nommés
  multi-emplacements + sauvegarde/chargement rapides), Commandes, Aide & Guide,
  Partie & Options (dont graine personnalisée pour Nouvelle partie) ; pause
  automatique à l'ouverture, vitesse restaurée à la fermeture
- ✅ **Alertes colonie cliquables** (sous les ressources) : colons blessés,
  humeur critique, famine, nourriture épuisée, incendie (vague 4), panne de
  courant (vague 5) — clic = sélection + caméra
- ✅ Raccourcis clavier : `F1` menu système · `H` aide · `F5`/`F9` save/load
  rapide · `Tab` onglet Travail · `R` mobiliser/démobiliser · `M` carte du
  monde · `P` aperçu réseau électrique · `Échap` fermer/désélectionner
- ✅ **Barre de mobilisation** : portraits des colons draftés sous la barre
  des colons (clic = sélection + caméra) ; anneau bleu et arme visible sur le
  pion ; inspection enrichie : **Inventaire** (arme équipée, qualité,
  munitions, déposer), bouton Mobiliser, panneau prisonnier
  (faim, repas reçus, chance de recrutement, Recruter/Libérer)
- ✅ Inspection enrichie : affections détaillées du colon (blessure — partie —
  gravité, en couleur), mobilité/manipulation/douleur en %, barres d'XP,
  recentrage caméra, chasse directe depuis l'inspecteur ; qualité et fraîcheur
  des piles au sol ; **vague 2** : barre de Joie, sections **HISTOIRE**
  (backstory, âge, traits avec infobulles) et **SOCIAL** (opinions, tags
  Ami/Amoureux/Rival/Marié), vêtements portés avec usure, flammes de passion
- ✅ **Onglet Planning (vague 2)** : grille 24 h par colon, clic = cycle
  Libre → Travail → Sommeil → Loisir, légende, indicateur de l'heure courante
- ✅ **Onglets Recherche / Factions / Quêtes (vague 3)** : arbre de recherche
  par branches avec projet courant et barre de progression ; panneau
  factions (goodwill, cadeaux, renforts, appel orbital) ; panneau quêtes
  (description, échéance, bouton Livrer) ; panneau d'échange des caravanes
  (stocks des deux parties, prix, solde) ; bills dans l'inspection des
  postes de travail (recettes filtrées par recherche) ; visiteurs et
  caravanes sélectionnables (bouton Commercer)
- ✅ **Flammes de passion** dans l'onglet Travail (par métier/compétence)
- ✅ **Barre de temps enrichie (vague 4)** : date + saison + météo courante ;
  température ambiante dans Menu → Partie & Options
- ✅ **Onglet Monde (vague 4)** : carte du monde plein écran (M) — sites
  cliquables, sélection des membres d'une caravane, routes animées, fiche site,
  fondation d'avant-poste ; pause automatique comme le menu système
- ✅ **Ordre Fouiller (vague 4)** dans l'onglet Ordres + badge de désignation doré
- ✅ **Alerte « Incendie ! »** cliquable (centre la caméra sur le feu)
- ✅ **Alerte « Panne de courant » (vague 5)** cliquable (centre sur le
  consommateur éteint) ; **aperçu du réseau (P)** : tuiles électriques
  teintées par composante (rouge = blackout), bilan production /
  consommation / réserve au centroïde
- ✅ **Onglets Animaux & Accès / Restrictions (vague 6)** : tableau du bétail apprivoisé (santé, faim, dressage, gestation, abattage/relâchement) ; restrictions de zones autorisées par colon ; ordres Apprivoiser / Abattre bétail ; zone Enclos ; alerte « Bête enragée » cliquable ; achat de bétail au comptoir des caravanes
- ✅ **Onglets Tenues (Assign), Historique (H) & Stats (vague 8)** : matrice colons × tenues configurables (pièces requises + restriction de métier si incomplète) ; anneau d'historique 500 entrées (`Game.log_event`) filtrable par catégorie (`Raids`, `Morts`, `Quêtes`, `Recherche`, `Animaux`, `Commerce`, `Colonie`) ; courbes d'évolution toutes les 6 h (nourriture, population, argent, réputation)
- ✅ **Filtres de recherche, arborescence Travail & Options (vague 8)** : barres de recherche `LineEdit` dans Architecte, Animaux, Commerce et Commandes de fabrication (bills) ; arborescence détaillée dépliable par colon dans l'onglet Travail ; menu **Partie & Options** (plein écran, volume audio, vitesse par défaut) ; `Échap` referme le panneau ouvert avant de désélectionner ; `H` bascule l'Historique (`F1` pour l'Aide)
- ✅ **Sols & salles (vague 11)** : inspection de **salle** (rôles + stats) au clic sur une tuile ; catégorie **Sols** dans l'Architecte ; affichage des besoins Confort/Beauté/Extérieur/Espace dans l'inspection du colon
- ✅ **Learning helper (vague 14)** : panneau de leçons contextuelles en haut-droite (`Defs.LESSONS`, déclenché par `Game.log_event`/tags : départ, raid, prisonnier, maladie, drogues, commerce, recherche, événement), rejouable leçon par leçon avec bouton « Compris »
- ✅ **Allow/Forbid (vague 15)** : bouton **« Interdire/Autoriser les objets »** dans l'inspection de tuile (piles teintées en rouge) — les colons ne les rangent, ne les mangent, ne s'en servent plus ; **« Interdire le passage »** sur les portes (verrouillage distinct de la serrure, A* et pathfinding contournent)
- ✅ **Écran de démarrage & tutoriel guidé (vague 16)** : écran titre au lancement (`MainMenu` : Continuer la sauvegarde rapide, Charger une partie, Tutoriel guidé, Nouvelle partie libre, Options, Quitter — « Continuer » grillé sans sauvegarde) ; le HUD n'apparaît qu'à la première partie. **Tutoriel guidé** (`TutorialSystem` + `Defs.TUTORIAL_STEPS`, panneau `TutorialPanel`) : 14 étapes bloquantes — jeu en pause (vitesse restaurée à la fin), entrées monde filtrées (`main._tutorial_input_allowed` : clics + touches de l'étape + Échap/F1), caméra figée hors des étapes dédiées (`camera_rig`), panneau avec progression en pastilles, Précédent/Suivant/Passer l'étape/Passer le tutoriel (double confirmation), **cadre clignotant** autour de l'élément d'UI cible (`HUD.tutorial_target`), **anneau doré pulsant** sur la tuile cible (`TutorialMarker`) ; détection des gestes par signaux (`action_seen` : caméra, save F5) et poll 0,25 s (zones, désignations, plans, priorités, draft) ; learning helper masqué pendant le tutoriel ; rejouable depuis Aide & Guide, reprise à l'étape courante après chargement (save v19) ; options globales persistées dans `user://options.cfg` (`GameOptions` : plein écran, volume, vitesse, prénoms, vignettage, biome/scénario/conteur/graine par défaut, tutoriel terminé)

## 10. Contenu DLC (hors périmètre)

- 🚫 **Royalty** : titres nobiliaires, psionique
- 🚫 **Ideology** : idéologies, rituels, rôles
- 🚫 **Biotech** : gènes, enfants et croissance, mécanoïdes jouables
- 🚫 **Anomaly** : entités anormales, culte
- 🚫 **Odyssey** : mécanique orbitale et gravures

---

## Tests automatisés (tous au vert ✅)

| Test | Vérifie | Commande |
|---|---|---|
| `smoke` | Génération, pathfinding, 1 jour in-game | `Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/smoke.tscn` |
| `test_gameplay` | ~9 jours : stock, construction, agriculture, cuisine, chasse, raid naturel, save/load | `… res://tests/test_gameplay.tscn` |
| `test_raid` | Raid forcé de 4 pillards : survie, soin, XP mêlée | `… res://tests/test_raid.tscn` |
| `test_items` | Piles : fusion par qualité, péremption → nourriture avariée, sérialisation | `… res://tests/test_items.tscn` |
| `test_health` | Corps détaillé : dégâts localisés, saignement, soins, guérison, mort | `… res://tests/test_health.tscn` |
| `test_save_migration` | Charge une save v2 (migration à la volée), aller-retour v3, v6, v9, v10, v11, **v12**, **v13**, **v14**, **v15** et **v18** (armure fine, ceinture, forbid, minifiables, routes/landmarks) + migration v17→v18 tronquée + migrations v4→v18 + **v19** (aller-retour tutoriel en cours, reprise à l'étape, migration v18 sans clé tutorial) | `… res://tests/test_save_migration.tscn` |
| `test_menu_saves` | Menu système : sauvegardes nommées multi-emplacements (écrire/lister/charger/supprimer), ouverture/fermeture, pause auto | `… res://tests/test_menu_saves.tscn` |
| `test_ranged` | Combat à distance : LOS/couverture, précision, dégâts à distance sans mêlée, munitions, qualité | `… res://tests/test_ranged.tscn` |
| `test_draft` | Mobilisation : ordres move/attack tenus, cerveau suspendu, besoins vitaux, reprise après démobilisation | `… res://tests/test_draft.tscn` |
| `test_prisoner` | Prisonniers : reddition, capture au lit, nourrissage, recrutement (+1 colon), libération | `… res://tests/test_prisoner.tscn` |
| `test_social` | Interactions sociales, opinions, amitié/rivalité/amour/mariage/rupture, deuil, sérialisation | `… res://tests/test_social.tscn` |
| `test_traits` | Passions (XP ×1.5/×2.25), effets de traits, seuils de crise, pyromanie avec incendie, vêtements, furie | `… res://tests/test_traits.tscn` |
| `test_schedule` | Planning 24 h : sommeil forcé, réveil programmé, heures de loisir avec Joie | `… res://tests/test_schedule.tscn` |
| `test_ui` | Onglet Planning, flammes de passion, sections Histoire/Social, loisir de bout en bout | `… res://tests/test_ui.tscn` |
| `test_economy` | Trésorerie, caravane (achat/vente, marge du marchand), quête de livraison, cadeau, marchand orbital, aller-retour save v6 | `… res://tests/test_economy.tscn` |
| `test_research` | Banc de recherche, progression par un colon, déverrouillage recettes/bâtiments/cultures, fertilisation, persistance | `… res://tests/test_research.tscn` |
| `test_bills` | Bill « jusqu'à 3 repas » (production stoppée au quota), bill en pause, recette verrouillée sans recherche, arc de qualité, aller-retour des bills | `… res://tests/test_bills.tscn` |
| `test_factions` | Goodwill de départ, cadeaux, prix selon relations, raid attribué aux pirates, renforts alliés au combat, raid repoussé | `… res://tests/test_factions.tscn` |
| `test_panels` | Robustesse UI vague 3 : tous les onglets/panneaux (Recherche, Factions, Quêtes, Commerce, bills, inspection caravane/visiteur) s'ouvrent sans erreur de script, actions des boutons, persistance quêtes/renforts | `… res://tests/test_panels.tscn` |
| `test_weather` | Vague 4 : saisons dérivées du jour, pluie (vitesse ×0.9, -3 °C), brouillard (vision 12), pluie qui éteint un feu, foudre qui en allume un, transitions pondérées, aller-retour save v7 (biome + météo) | `… res://tests/test_weather.tscn` |
| `test_temperature` | Vague 4 : courbe jour/nuit, hypothermie hivernale dehors, feu de camp qui réchauffe, abri des murs (+5 °C), isolation vestements, coup de chaleur en canicule, résorption au frais | `… res://tests/test_temperature.tscn` |
| `test_biomes` | Vague 4 : désert (sable dominant, torride), toundra (glaciale, arbres rares), jungle (dense, fertile), tempéré équilibré, déterminisme par graine | `… res://tests/test_biomes.tscn` |
| `test_worldmap` | Vague 4 : sites générés, caravane (départ, fouille de ruine, retour avec butin), quête de camp de bandits accomplie par l'assaut, avant-poste à rente, aller-retour save v7 avec colons embarqués | `… res://tests/test_worldmap.tscn` |
| `test_power` | Vague 5 : composante productrice, lampe alimentée, blackout au câble coupé, accumulateur tampon puis vidé, éolienne selon la météo, porte auto fluide/lourde, court-circuit câble exposé sous pluie, aller-retour save v8 | `… res://tests/test_power.tscn` |
| `test_fridge` | Vague 5 : viande réfrigérée (péremption ×10), viande à l'air libre avariée, zone réfrigérée effacée à la panne | `… res://tests/test_fridge.tscn` |
| `test_turret` | Vague 5 : tourelle alimentée qui engage seule un pillard à portée, silence sans munitions/hors de portée, tir au retour en portée | `… res://tests/test_turret.tscn` |
| `test_animals` | Vague 6 : apprivoisement, lait/laine/œufs, reproduction, prédation, chien de garde, enclos/clôtures, restrictions de zones, achat caravane, save v9 | `… res://tests/test_animals.tscn` |
| `test_raid_types` | Vague 7 : sapeurs (explosifs), tireurs d'élite, siège au mortier, pods de largage, vaisseau mécanoïde (faucheur/lancier), save v10 | `… res://tests/test_raid_types.tscn` |
| `test_infestation` | Vague 7 : ruche, 3 espèces d'insectes, pillage de nourriture, renforts, ancien danger, destruction de ruche | `… res://tests/test_infestation.tscn` |
| `test_prisoner_full` | Vague 7 : rançon (+75), vente à caravane, exécution, recrutement social, évasion si affamé | `… res://tests/test_prisoner_full.tscn` |
| `test_wave9` | Vague 9 : grippe saisonnière, prothèse bionique (bonus mobilité/manip/vue + pensée), couture & tenues depuis le stock, meubles qualifiables + sculpture + beauté de salle, serrures de portes (A*/passage), serre chauffée ×1.35 vs gel ×0.25, save v12 | `… res://tests/test_wave9.tscn` |
| `test_wave10` | Vague 10 : structure complexe multi-tuiles (avant-poste verrouillé + coffre + butin), sélection multiple (`Maj+Clic`) et draft d'escouade (déplacement en formation / attaque groupée / « Libérer tout »), save v13 | `… res://tests/test_wave10.tscn` |
| `test_wave11` | Vague 11 : sol posé/bâti/démoli (coût de déplacement, cultures bloquées, remboursement), saleté nettoyée par le métier Nettoyage, salles détectées (taille, rôle, cloisonnement), besoins Confort/Extérieur/Espace + pensées (sans table, à l'étroit), textures sol/saleté, save v14 + migration v13 | `… res://tests/test_wave11.tscn` |
| `test_deepmining` | Vague 12 : filons cachés & geysers générés, scanner qui révèle, foreuse qui extrait un minerai (job Forage profond), turbine productive seulement sur un geyser, moulin près de l'eau, pompe à humidité qui assèche, pont franchissable, coton récolté en tissu, save v15 + migration v14 | `… res://tests/test_deepmining.tscn` |
| `test_defense` | Vague 13 : piège IED armé/déclenché/détruit (usage unique), pose adjacente refusée, fumée (zone, vision, expiration), mortier (portée 15–80, obus consommé, impact sans LOS), ravitaillement des mortiers, éteigneur qui éteint un feu alimenté, console de comms (renforts avec délai, coût), save v16 (armé/obusiers/charges restaurés) | `… res://tests/test_defense.tscn` |
| `test_wave14` | Vague 14 : conteurs (points de menace, tailles de raid), 4 scénarios de départ, drogues (tolérance, overdose, dépendance, sevrage, job de prise), peste contagieuse, immunité post-guérison, 15 événements (aurore, éruption solaire, hiver volcanique, vagabond, pod, grappe mécanoïde, épidémie…), leçons contextuelles, save v17 + migration v16 | `… res://tests/test_wave14.tscn` |
| `test_armor` | Vague 15 : canonisation des types de dégâts (cut/bullet → sharp, explosion → blunt, heat → brûlure), plastron (sharp/blunt), AP (fusil 0.35), usure jusqu'à la casse, ceinture bouclier (absorption, cooldown, usure), jump pack (bond sous 35 %), smokepop (fumée sous 40 %), équipement auto, dépose, recettes/nœuds plate_armor & utility_belts | `… res://tests/test_armor.tscn` |
| `test_qol` | Vague 15 : pile interdite (plus de job haul/repas), porte interdite (walkable), démontage/réinstallation d'un meuble (qualité conservée), étagère (3 piles, dépôt en excès), salle d'hôpital (×1.5 lit médical, ×2 + moniteur alimenté), ventilation (relais thermique +6.75 °C), save v18 aller-retour | `… res://tests/test_qol.tscn` |
| `test_audit_fixes` | Session 23 : soin 12 h, faim sans nourriture, sommeil au lit, mobilisation qui interrompt, défense collective/reddition, piège EMP, objet porté sauvegardé, sélection purgée, `list_saves`, caches thermiques | `… res://tests/test_audit_fixes.tscn` |
| `test_save_roundtrip` | Session 24 : aller-retour save → load → save sans divergence, fichiers tronqués/vides/absents/invalides refusés sans toucher la partie, écriture atomique | `… res://tests/test_save_roundtrip.tscn` |
| `test_minor_ai` | Session 25 : nettoyage (saleté réservée/bloquée ignorée), colon mobilisé touché qui tient son poste, jump pack qui annule le job, médecin qui ramasse le médicament réservé | `… res://tests/test_minor_ai.tscn` |
| `test_minor_systems` | Session 25 : raid/caravane sans entrée replanifiés, `new_game` déterministe, suppressions pendant le tick et l'explosion, hospitalité sans orphelins, récupération du `.bak` | `… res://tests/test_minor_systems.tscn` |
| `bench_big` | Banc de grosse colonie : 18 colons, ~2 500 bâtiments, champs, animaux, raid au tick 2 500, 5 000 ticks ; ms/tick + empreinte déterministe | `… res://tests/bench_big.tscn` |
| `bench_sim` | Banc de performance : ms/tick sur 3 000 ticks d'une colonie chargée + empreinte déterministe de l'état final (doit rester identique après une optimisation ou un refactoring) | `… res://tests/bench_sim.tscn` |
| `test_caravan2` | Vague 15 : routes & landmarks générés, provisions déduites/consommées (1/jour), embuscade (victoire → butin, défaite → blessés), campement du 3ᵉ jour (retard 8 h + soin), cheval de bât (portage +40, lenteur, retour apprivoisé), deux caravanes simultanées, save v18 (routes/landmarks/provisions/capacité restaurés) | `… res://tests/test_caravan2.tscn` |
| `analyze` / `analyze_hud` | Captures d'écran : richesse visuelle, placement des panneaux (dont Historique, Stats, Assign) | `… res://tests/analyze.tscn` / `… res://tests/analyze_hud.tscn` |
| `test_tutorial` | **Vague 16** : moteur du tutoriel — pause forcée, verrouillage, navigation next/prev/skip, détection des 8 gestes (caméra, sélection, vitesse, stock, abattage, culture, plans, priorité, draft, save), sérialisation/restore, reset par new_game | `… res://tests/test_tutorial.tscn` |
| `test_main_menu` | **Vague 16** : écran de démarrage — six actions, sous-vues Charger/Options, « Continuer » grillé sans save, partie libre vs partie tutorée, chargement via « Continuer » | `… res://tests/test_main_menu.tscn` |
| `test_pawn_gender` | **Session 33** : prénom dans la liste de son genre, aucune femme barbue (300 pions), pondération des coiffures, genre conservé par `pawn_data`/`restore_pawn`, déduction pour un look sans genre, visiteur et recrue, sprite différent selon le genre | `… res://tests/test_pawn_gender.tscn` |
| `test_flora` | **Session 34** : ≥ 3 essences et ≥ 7 espèces par biome, poids d'arbres sommant à 1, toutes les plantes définies et utilisées, sprites générés (5 variantes), bois des nouveaux arbres, sauvegarde/chargement des nouvelles plantes, ≥ 6 espèces présentes sur chaque carte | `… res://tests/test_flora.tscn` |
| `test_seasons_flora` | **Session 34** : caducs × 5 variantes — vert en été, tons chauds à l'automne, nus en hiver ; conifères/persistants identiques toute l'année ; texture d'un arbre posé rafraîchie aux 4 saisons et après chargement | `… res://tests/test_seasons_flora.tscn` |
| `test_perf_indexes` | **Session 35** : index des piles cohérent avec un scan complet (600 mutations, péremption, rebuild, save/load), `nearest_stack`/`nearest_food` identiques à l'ancienne implémentation, `buildings_in_radius` et `Combat.explode` égaux au scan complet | `… res://tests/test_perf_indexes.tscn` |
| `test_ui_redraw` | **Session 35** : aucun redraw carte du monde fermée ni cadre de tutoriel sans cible ; ≤ ~20 redraws/s affichés | `… res://tests/test_ui_redraw.tscn` |
| `analyze_v16` | **Vague 16** : captures `-- --screenshot-start` / `-- --screenshot-tutorial` (menu composé, panneau tutoriel haut-gauche, anneau doré au départ, HUD présent) | `… res://tests/analyze_v16.tscn` |

---

## Historique des sessions

| Session | Contenu | Résultat |
|---|---|---|
| 1 — Fondations | Moteur de simulation complet : monde, pathfinding A*, pions (besoins, cerveau), 7 métiers, construction, agriculture, chasse, sauvegarde, UI de base | Tous les tests verts, 0 erreur |
| 2 — Rendu & combat | Refonte graphique (contours, ombrage, rivages, variantes, animations), raids avec percement de murs, riposte/fuite, médecine, save v2 | Raid : 4/4 survivants |
| 3 — HUD RimWorld | Interface restructurée fidèle à l'original (barre colons, ressources, Architecte, table Travail, inspection, infobulles) | Analyse des panneaux : SUCCÈS |
| 4 — Fondations transversales | `ItemStack` (qualité + péremption → nourriture avariée), corps détaillé par membre (`PawnHealth`/`Hediff` : localisation pondérée, saignement, infections, cicatrices, douleur, lenteurs), RNG par domaine (+ fix du RNG global de l'errance animale → sim déterministe), save v3 + migration v2, inspection des affections et fraîcheur, 3 nouveaux tests | 6 tests + analyze au vert, raid 4/4 déterministe |
| 5 — Refonte graphique & HUD HD | Textures procédurales HD anti-aliasées (`TexGen`), shader GPU de terrain fondu + eau animée et rivages, auto-raccordement des murs et roches (bitmask 4-voisins), vent sur arbres/cultures, braises de feu de camp, correction miroir des noms sur pions, HUD ardoise/laiton avec portraits buste, icônes vectorielles et disposition sans chevauchement | Tous les tests + `analyze` / `analyze_hud` au vert |
| 6 — Menu système & polish HUD | `SystemMenu` modal (Sauvegardes multi-emplacements nommées + rapide, Commandes, Aide & Guide, Partie & Options + graine personnalisée), alertes colonie cliquables, lecture curseur dynamique, inspecteur enrichi (barres XP, mobilité/manip/douleur, bouton recentrer, chasse directe), raccourcis `F1`/`H`/`F5`/`F9`/`Tab`/`Échap`, `test_menu_saves` | Tous les tests au vert |
| 7 — Combat tactique (vague 1) | Armes à distance complètes (`Combat` : LOS Bresenham, couverture, précision distance/Tir/mouvement, munitions, explosions, tracés), 6 armes qualifiables + butin des pillards, équipement automatique, mobilisation (draft : `R`, ordres clic droit move/attack/tend, barre de mobilisation, besoins vitaux prioritaires), prisonniers (reddition → capture au lit de prison → nourrissage → recrutement/libération, évasion), inventaire dans l'inspection, save **v4** + migrations v2/v3, fix d'un gel du colon affamé (interruption vitale vs job eat), 3 nouveaux tests | 10 tests + analyze au vert, raid 4/4 déterministe |
| 8 — Profondeur sociale (vague 2) | **Personnalité** : 16 traits, 10 backstories, passions (XP ×1.5/×2.25, flammes), âge, vêtements/armure qui s'usent ; **crises mentales multiples** (6 : errance, repli, beuverie, furie, sadisme, pyromanie — avec vrais incendies qui se propagent puis s'éteignent) ; **relations sociales** (`SocialSystem` : interactions de proximité, opinions, amitié, rivalité, amour, mariage, rupture, deuil) ; **joie & loisir** (besoin Joie, bâtiments billard/échiquier/TV) ; **onglet Planning 24 h** par colon + inspection Histoire/Social/Joie ; save **v5** + migrations v2/v3/v4 ; 4 nouveaux tests (`social`, `traits`, `schedule`, `ui`), migration de `test_gameplay` (crise : `break_id`), fix HUD (`daze_until` → break) | 14 tests + analyze/analyze_hud au vert |
| 9 — Économie & progression (vague 3) | **Argent** (piles de silver, trésorerie) ; **recherche** (`ResearchSystem` : 22 nœuds, 7 branches, banc, métier Recherche, compétence Intellect, déverrouillages recettes/bâtiments/cultures, fertilisation) ; **fabrication & bills** (14 recettes, cycles apporter/travailler/produire, qualité = f(compétence), quotas « jusqu'à N », pause) ; **commerce** (`Caravan` : arrivée/échange ~2 j/retour, prix selon goodwill, panneau d'achat-vente, marchand orbital à 100 argent) ; **factions** (`FactionSystem` : 4 factions, goodwill, cadeaux, renforts alliés, raids attribués) ; **quêtes** (`QuestSystem` : livraisons, hospitalité avec `Visitor`, réfugié) ; repas fins/somptueux + intoxication alimentaire ; onglets Recherche/Factions/Quêtes ; save **v6** + migrations ; optimisations perf (caches de traits, humeur tous les 25 ticks, cadence plantes 120, cache des postes) ; 4 nouveaux tests (`economy`, `research`, `bills`, `factions`) + `test_panels` (stress UI des panneaux, 41 vérifications), capture du panneau Recherche + check `analyze_hud` | 19 tests + analyze/analyze_hud au vert, smoke 12,8 s |
| 10 — Environnement (vague 4) | **Saisons** (4 × 15 jours, année de 60 j, affichage dans la barre de temps) ; **météo** (`WeatherSystem` : 7 méteos pondérées par biome/saison, rendu particules/teintes/éclairs, pluie qui éteint, foudre/canicule qui allument, brouillard qui coupe la vision, pluie/neige qui ralentissent) ; **température** (ambiante par biome/saison/heure/météo, ressentie avec abri +5 °C et feu +12 °C, hypothermie/coup de chaleur actifs, isolation des vêtements) ; **lutte anti-incendie** (métier priorité 1, alerte cliquable) ; **5 biomes** (tempéré, désert, aride, jungle, toundra — terrains/végétation/faune/météo/températures, choix au menu) ; **ruines anciennes** (murs ébréchés + sarcophages fouillables, ordre Fouiller, pièges) ; **carte du monde** (`WorldMapSystem` + panneau plein écran M : sites, caravanes du joueur 1-3 colons, commerce/fouille/assaut, avant-postes à rente, quête « raser le camp ») ; save **v7** + migrations ; fix worldgen (les montagnes re-portent des roches simples), fix des piles de départ sur l'eau, pluie qui éteint 3× plus vite ; 4 nouveaux tests (`weather`, `temperature`, `biomes`, `worldmap`) ; tests migrés (`prisoner` spawn franchissable, `bills` ≥ 11 riz, `gameplay` zone de stock dans le dégagement) | 23 tests + analyze/analyze_hud au vert, smoke 14,1 s |
| 11 — Électricité (vague 5) | **Réseau électrique** (`PowerGrid` : composantes connexes par câbles 4-voisins, tick/60 s, tourelles/15 s) : générateur à bois 1000 W (1 bois/2000 ticks, ravitaillement automatique par les colons), éolienne 300-900 W **selon la météo** (vague 4 réutilisée), accumulateurs (surplus/deficit, charge persistante en save), **blackout** si conso > prod+réserve (alerte « Panne de courant » cliquable) ; **11 bâtiments** (câble auto-raccordé, générateur, éolienne, batterie, lampe, porte auto, chauffage, clim, frigo, tourelle, hydroponie) dans la catégorie Architecte « Électricité », gated par la recherche ; **comportements** : lampes allumées la nuit (halos synchronisés au réseau), frigo ×10 péremption (rayon 3×3, carte `refrigerated`), chauffage +9 °C / clim −9 °C ressentis (branchés sur `felt_temp` vague 4), porte auto ×1.0 sinon ×2.5, **tourelle autonome** (portée 9, LOS Bresenham, 72 %, 14 dmg, cd 80, munitions), hydroponie ×1.5 hors-sol (semis/récolte à côté du bassin) ; **court-circuit** : câble exposé à la pluie +3 %/min réseau → incendie (l'abri des murs protège) ; **aperçu réseau P** (composantes colorées, bilan prod/conso/pile au centroïde) ; save **v8** (charges/combustible/munitions, `prime()` sans effet de bord au chargement) + migrations v7 ; garde anti-headless pour les captures d'écran | 26 tests + analyze/analyze_hud au vert, smoke 14,4 s |
| 12 — Animaux avancés (vague 6) | **15 espèces** par biome (cerf, lapin, renard, sanglier, poule, vache, mouton, cochon, cheval, labrador, chat, loup, ours brun, bœuf musqué, dromadaire — textures HD dédiées) ; **domestication & dressage** (`SK_ANIMALS` / `WORK_ANIMALS`, apprivoisement au nourrissage, dressage Obéissance/Garde, câlins des pets) ; **élevage & produits** (lait, laine, œufs, cuir, gestation → portées apprivoisées, **enclos** `pen_zones`, **clôtures** & portes de clôture, achat de bétail aux caravanes) ; **prédation & bêtes enragées** (chasse des carnivores affamés, meutes enragées + alerte HUD) ; **onglet Animaux** + **onglet Accès / Restrictions** (`allowed_zones` filtrées par `JobBoard`) ; save **v9** + migration v8 ; fix perf critique `_graze_step()` + `_flee_step()` + `PathFinder` rejet immédiat des cibles bloquées ; migration `test_gameplay` (vérification du butin de chasse avant péremption des anciens stocks) ; `test_animals` + `test_panels`/`test_save_migration` étendus | 27 tests + analyze/analyze_hud au vert, smoke 11,5 s |
| 13 — Menaces avancées (vague 7) | **5 types de raids** (`melee`, `snipers` armés à distance, `sappers` aux charges explosives défonçant les murs, `siege` avec pilonnage mortier 2 j + pensée `siege_fear`, `drop_pods` près du camp) ; **mécanoïdes** (vaisseau défectueux `start_mech_ship` → **Faucheurs** mêlée et **Lanciers** tir à distance, immunisés à la fuite/reddition, butin d'acier) ; **infestations d'insectes** (`InfestationSystem` + `B_HIVE` destructible, mégascarabées/spélopèdes/mégaraignées, pillage nourriture, creusement roche, renforts, pensée `infestation_fear`, alerte HUD) ; **anciens dangers** (14 % à la fouille de ruines) ; **prisonniers complets** (négociation sociale, rançon +75, vente aux caravanes, exécution + malus humeur, évasion sous 15 % faim) ; ciblage des insectes et ruches par défense, gardes et tourelles ; save **v10** + migration v9 ; 3 nouveaux tests (`test_raid_types`, `test_infestation`, `test_prisoner_full`) + `test_save_migration` étendu | 30 tests + analyze/analyze_hud au vert, smoke 13,1 s |
| 14 — Interface avancée & polish (vague 8) | **Historique** (`Game.history` 500 entrées + filtres par catégorie, raccourci `H`) ; **Stats dans le temps** (`Game.stats_history` toutes les 6 h, tracé multi-courbes `StatsGraph`) ; **Assign / Tenues** (`Defs.OUTFITS` + éditeur de pièces requises, blocage métier si incomplet, matrice colons × tenues) ; **filtres de recherche** (`Architecte`, `Animaux`, `Commerce`, `bills`) ; **arborescence détaillée par colon** dans l'onglet Travail ; **Options système** (plein écran, volume audio, vitesse par défaut) et `Échap` fermeture du panneau actif ; scroll d'inspection + ajustement compact des 13 onglets bas de HUD (0 chevauchement vérifié par captures) ; save **v11** + migration v10 ; `test_ui`, `test_panels`, `test_save_migration`, `analyze_hud` étendus | **30 tests + analyze/analyze_hud au vert (100 % vagues 0-8)**, smoke 13,0 s |
| 17 — Vague 11 : sols, salles, propreté & besoins d'environnement | `Defs.FLOORS` (bois/pierre/tôle/moquette, nœud recherche `flooring`), `GWorld.floors`/`floor_plans` (chantiers avec livraison), `filth` (sang/vomi/débris/cendres/bouse) + métier `WORK_CLEAN`, `Room` (`class_name`, rôles + stats taille/propreté/richesse/beauté/impressivité), besoins comfort/beauty/outdoors/space + pensées calibrées, TexGen floor/filth, outil Architecte « Sols », panneau Salle dans l'inspection, `SaveLoad.VERSION := 14` + migration v13 ; recalibrage après un effondrement d'humeur détecté par `test_gameplay` (kitchen_in_bedroom restreinte, seuils adoucis) | **33 tests au vert** (`test_wave11` + les 32 existants), save v14 |
| 16 — Documentation vagues 11–15 (analyse RimWorld Wiki) | PLAN.md : section « Vagues 11–15 — PRÉVUES » (plan détaillé vague 11, fiches 12–15, saves v14–v18 prévues) ; SUIVI.md : écarts 🔴 listés par domaine ; README.md : pistes d'extension mises à jour. Aucun code modifié | Documents à jour, tests inchangés (32 au vert, save v13) |
| 15 — Médecine, Artisanat, Serres, Complexes & HUD unifié (vagues 9 & 10) | **Audit zéro-fuite & débugger** (correction des `HBoxContainer` orphelins dans `hud.gd`, cache de connectivité O(1) `_recompute_regions`/`Building.lock_epoch` + `mark_unreachable` sur `source`/`stand`, 0 avertissement/fuite Godot) ; **Vague 9** : grippe saisonnière (`flu`), prothèses bioniques (`BIONIC_PART`, +15 % mobilité/manip/vue, bouton inspecteur), couture (chemise/pantalon/casquette/gilet) + équipement auto depuis le stock, meubles qualifiables + sculpture (`B_SCULPTURE`, beauté `beauty_around`, pensée `beautiful_room`), serrures de portes (`locked` bloquant A*), serres chauffées ×1,35 vs gel ×0,25 ; **Vague 10** : complexe ancien multi-tuiles 9×7 (`complex_sites` : salle d'entrée + salle forte verrouillée + butin), sélection & draft multiple d'escouade (`Maj+Clic`, `selected_pawns`, `draft_squad_order`, formation) ; **Refonte HUD bas** : barre unique `bottom_bar` sans chevauchement (`tab_dock` + `time_panel` 2 lignes), grille Architecte multi-lignes (`HFlowContainer`), ressource `Argent`, échelle `Douleur` corrigée ; saves **v12/v13** + migrations, `test_wave9` & `test_wave10` | **32 tests + `analyze`/`analyze_hud` + `main` au vert, 0 warning/leak** |

| 18 — Vague 12 : minage profond, géothermie & hydraulique | **Définitions** : `COMPONENT/GOLD/JADE/PLASTEEL/URANIUM/CHEMFUEL/CLOTH`, culture `P_COTTON` (nœud `cotton_cultivation`), 7 bâtiments (`B_GROUND_SCANNER`, `B_DEEP_DRILL`, `B_LONG_SCANNER`, `B_MOISTURE_PUMP`, `B_BRIDGE`, `B_WATERMILL`, `B_STEAM_TURBINE`), catégorie Architecte « Minage & Énergie », nœuds recherche `deep_mining`/`advanced_minerals`/`geothermal_energy`/`hydraulics`, métier `WORK_DRILL` ; **monde** `GWorld.deep` (filons `{id, qty, revealed}`) et `GWorld.geysers` générés dans les montagnes, `reveal_deep_near`/`drain_near`, ponts franchissables (`walkable`/`move_cost`/régions) ; **jobs** forage (`JobBoard._deep_drill`, `Pawn._deep_drill_work_tick`) ; **systèmes** `Game._deep_tick` (scanner, pompe, long-range scanner), `PowerGrid.unit_output` (turbine sur geyser 1200 W, moulin 600 W près de l'eau), gisements miniers de la carte du monde ; **rendu** textures des 7 bâtiments + items + `TexGen.vapor` + panaches de geyser + marqueur de filon ; **UI** zones coton, inspection (filon, geyser, rayons) ; `SaveLoad.VERSION := 15` + migration v14 (deep/geysers par défaut) | **34 tests** (`test_deepmining` + les 33 existants) ; `smoke` au vert (proche du seuil de 20 s sur la machine de dev, variable selon la charge) |

| 19 — Vague 13 : défense active | **Système** `DefenseSystem` (`scripts/systems/defense.gd`) : pièges IED (5 variantes, `trigger_trap` au passage des pillards, usage unique, non adjacents), mortier (`bombard`/`shell_tick`, portée 15–80, impacts différés 45 ticks, obusiers HE/INC/SMOKE), éteigneur à mousse (`popper_tick`, feu de la salle + charges), console de comms (`request_call`/`calls_tick` : renforts 200, marchand orbital 100, quête — réponse sous 6 h), fumée (`Game.smoke_zones`, vision réduite à 6 tuiles) ; **définitions** 8 bâtiments + 3 items + catégorie Architecte « Défense » + 4 nœuds de recherche + 3 recettes ; **monde** `Building.armed/shells/foam_charges`, `PowerGrid.emp_component_at` (coupure EMP) et ravitaillement des éteigneurs ; **jobs** obusiers livrés au mortier, charges à l'éteigneur ; **UI** inspection mortier/éteigneur/console + outil « Bombarder » ; **rendu** 8 textures HD + nuages de fumée ; `SaveLoad.VERSION := 16` + migration v15 ; `test_defense` | **35 tests au vert** (`test_defense` + les 34 existants), `analyze`/`analyze_hud`, save v16. Note perf : `smoke` mesuré ~28 s sur la machine de dev lors de cette session, **identique sur le commit d'origine** (vérification comparative) — lenteur de l'environnement, pas de régression liée à la vague |

| 20 — Vague 14 : drogues, maladies, conteurs & événements | **Définitions** : `STORYTELLERS` (Équilibré/Paisible/Aléatoire), `SCENARIOS` (4 départs), `DRUGS` (8 drogues + effets, tolérances, overdoses, sevrages), hediffs `plague`/`malaria`/`sleeping_sickness`/`toxic_buildup` + immunités, items drogues, recettes Pharmacologie/Chimie avancée, nœuds `drug_production`/`advanced_drugs`, `EVENTS` (15) et `LESSONS` (8) ; **santé** immunités + douleur soulagée + multiplicateurs drogue ; **colons** `addictions`/`tolerance`/`drug_policy`, job `drug`, sevrage, overdose ; **monde** `Game.threat_points`/`raid_size`, conteurs/scénarios dans `new_game`, `_disease_tick` (contagion), `trigger_plague_outbreak`, `spawn_wanderer`, `log_event(tag)` + leçons ; **système** `EventSystem` (effets persistants, tirage pondéré, solar flare sur `PowerGrid.flare_until`, éclipse dans `WorldView.day_factor`) ; **UI** panneau de leçons haut-droite, section SUBSTANCES + bouton Prendre, politique de drogues dans l'onglet Tenues, sélecteurs conteur/scénario ; **rendu** 8 textures d'objets ; `SaveLoad.VERSION := 17` + migration v16 | **36 tests au vert** (`test_wave14` + les 35 existants), `smoke` inchangé (~17 s), `analyze`/`analyze_hud`, save v17 |

| 21 — Vague 15 : armure fine, allow/forbid, QoL & caravane avancée | **Armure fine** : types de dégâts canoniques `sharp/blunt/heat` (alias cut/bullet/bite/explosion mappés, hediff `burn`), `dmg_type` + `ap` (pénétration) sur les armes, protections par type dans `Pawn.take_damage` (plastron/casque/grèves d'acier, vêtements en repli), ceintures utilitaires automatiques (bouclier amorti + cooldown, jump pack sous 35 % de vie, smokepop sous 40 %), recettes + nœuds `plate_armor`/`utility_belts`, textures des 6 pièces, vente aux caravanes, équipement auto étendu + retrait depuis l'inspecteur ; **Allow/Forbid** : flag `ItemStack.forbidden` (5ᵉ champ sérialisé), `world.set_tile_forbidden/tile_forbidden`, filtrage dans JobBoard (haul, repas, armes, munitions, cuisson, fetch), `Building.forbidden` sur les portes (walkable/A*), boutons inspecteur + rendu rouge ; **QoL bâtiments** : `minifiable` sur 10 meubles (dépose → item `minified_*` → réinstallation à qualité conservée, travail ÷ 4), **étagère** (3 piles distinctes/tuile, stockage intelligent), **lit médical + moniteur de vitaux** (soins ×1.5/×2 en salle d'hôpital propre, nœud `hospital`), **ventilation** (relais des chauffages/clims à travers les murs, ×0.75) ; **Caravane avancée** : provisions (1 repas/membre/jour, malus de pénurie), animaux de bât (cheval/dromadaire/bœuf musqué : portage +40..+60, lenteur ≤ 25 %, retour apprivoisé), foraging (bonus landmarks), embuscades journalières (conteur + menace), campement au 3ᵉ jour (8 h + soin), caravanes multiples, routes + landmarks dessinés sur la carte, capacité limitant le butin ; `SaveLoad.VERSION := 18` (forbidden/minifié/portes interdites, champs caravane, routes/landmarks) + migration v17 | **39 tests au vert** (`test_armor` + `test_qol` + `test_caravan2` + les 36 existants dont `test_items` migré au format 5 champs), `smoke` ~17 s, `analyze`/`analyze_hud`, save v18 |

| 22 — Vague 16 : écran de démarrage & tutoriel guidé | **Écran de démarrage** (`MainMenu`, CanvasLayer 20) : Continuer la sauvegarde rapide (grillé si absente, tooltip daté), Charger une partie (liste `SaveLoad.list_saves`), Tutoriel guidé, Nouvelle partie libre (défauts des options), Options (plein écran, volume, vitesse, biome/scénario/conteur/graine), Quitter — le HUD reste caché (`ui_root.visible`) jusqu'au premier monde, le menu se referme sur `world_changed` ; `main.gd` ne lance plus `new_game()` au démarrage (les modes `--screenshot*` lancent une partie libre directe) ; **Tutoriel guidé** : `TutorialSystem` (`scripts/systems/tutorial.gd`, 14 étapes `Defs.TUTORIAL_STEPS` info/do, pause forcée `speed 0` + restauration, `input_locked`/`allowed_keys` filtrés par `main._tutorial_input_allowed`, caméra figée hors étapes dédiées dans `camera_rig`), panneau `TutorialPanel` (progression 14 pastilles, Précédent/Suivant/Passer l'étape/Passer le tutoriel à double confirmation, réduction en pastille), `TutorialHighlight` cadre clignotant sur la cible UI (`HUD.tutorial_target`), `TutorialMarker` anneau doré pulsant au point de départ, détection par `action_seen` (caméra, save F5) + poll 0,25 s (stock, chop ≥ 3, culture, plans lit/feu, priorité Cuisine ≤ 2, draft), learning helper masqué pendant le tuto, rejouable depuis Aide & Guide, `GameOptions` (`user://options.cfg` : options globales + tutoriel terminé), save **v19** (état + étape du tutoriel, migration v18 sans clé → inactif) | **41 tests au vert** (`test_tutorial` 33 vérifs + `test_main_menu` 15 + `test_qol` migré v19 + les 38 existants), `analyze`/`analyze_hud`/`analyze_v16`, captures `--screenshot-start`/`--screenshot-tutorial`, save v19 |

| 23 — Audit & correctifs (IA, sauvegarde, interface) | **Audit complet** du code (cœur/sauvegarde, entités/IA, UI/rendu, doc) ; **IA & combat** : répit de soin 12 h (au lieu de 12 j), colon affamé sans nourriture qui ne se fige plus (`eat_retry_cd`), sommeil effectivement au lit, défense collective sans réservation exclusive, arrêt du combat sur un pillard rendu, `is_instance_valid` sur cibles/patients, mobilisation qui interrompt la tâche en cours ; **sauvegarde & systèmes** : `list_saves` sans boucle infinie, objet porté sauvegardé, multi-sélection purgée (chargement, caravane), caches thermiques réinitialisés, piège IED EMP opérant (`PowerGrid.emp_area`) sans double tick ; **interface** : pas de pan caméra pendant une saisie ou un menu, M ferme la carte du monde, F5/F9 menu ouvert, boutons du HUD sans focus clavier (Espace = pause), onglet Monde resynchronisé à la fermeture, scroll conservé lors des reconstructions de panneaux, toast en temps réel, inspecteur rafraîchi ~2×/s, R/M retirés des raccourcis de l'onglet Ordres (raccourcis documentés) ; `test_infestation` adapté au tir auto mobilisé (compte les naissances) | **Tous les tests au vert** (45 scènes), 0 erreur/warning moteur, save v19 inchangée |
| 24 — Sauvegarde sûre & tests de non-régression | **Sauvegarde** : écriture atomique (`_write_atomic` : `.tmp` → renommage, `.bak` restauré en cas d'échec), chargement transactionnel (`_read_file` + `_validate` avant toute purge : fichier absent/vide/tronqué/invalide refusé sans toucher la partie), `skin`/`hair` des pillards relus, crise mentale en cours (`break_id`/`break_until`) sauvegardée, volume/vitesse par défaut retirés des sauvegardes (options globales), dérive de `next_id` à chaque chargement corrigée ; **tests** : `test_save_roundtrip` (save → load → save identique, fichiers corrompus, échec d'écriture simulé) et `test_audit_fixes` (37 vérifications sur les correctifs de la session 23) | **47 scènes de test au vert**, save v19 inchangée |
| 25 — Bugs mineurs, performance & architecture | **Bugs** : nettoyage sur les 8 saletés les plus proches (blocage des inaccessibles), colon mobilisé touché qui tient son poste, jump pack qui annule le job, médecin qui prend le médicament réservé, raids/caravanes sans entrée replanifiés (~4 h), `new_game` déterministe (`pawn_seq`/`animal_seq`/biome), itérations sur copies dans `sim_tick` et `Combat.explode`, quêtes sans orphelins, récupération du `.bak` ; **performance** : index `GWorld` par catégorie (plans, lits, prison, loisirs, ruches, cuisine, forage, bloquants, électricité, postes) utilisé par `JobBoard`, les sapeurs et `PowerGrid` (nœuds par composante), index des relations dans `SocialSystem`, rendu redessiné à la demande dans `world_view.gd` ; **architecture** : `hud.gd` 3 668 → 664 lignes (11 modules `scripts/ui/hud/`), `game.gd` 1 753 → 750 lignes (`ClimateSystem`, `TradeSystem`, `RaidDirector`, `SquadSystem`, `EcologySystem`, `SelectionModel` sur le contrat `GameSystem`) ; tests `test_minor_ai`, `test_minor_systems`, banc `bench_sim` (empreinte identique avant/après), `test_raid_types` adapté | **50 scènes au vert** (smoke + 45 tests + banc + 3 analyses), save v19 inchangée |
| 26 — Performance & découpage de pawn/job_board | **Simulation** (banc `bench_big` : 2,12 → 0,74 ms/tick) : tri des plans en cache par bâtisseur, index `bp` exact (`blueprint_done`), catégories `fire`/`heat`/`vent`/`mortar`, A* à tampons réutilisés, `walkable` allégé, défs de hediffs en cache ; **bug** : bâtisseur sans matériau qui reprenait le même plan à chaque tick (plan mis de côté comme une cible inaccessible, test dans `test_minor_ai`) ; **rendu** (`--bench-render` : ~11,7 → ~5,9 ms/frame, draw calls −33 %) : braises en quads texturés, culling des calques avec marge, badges texturés, lampes/alertes/inspecteur via les index ; **architecture** : `pawn.gd` 2 832 → 875 lignes (9 modules `scripts/entities/pawn/`), `job_board.gd` 1 218 → 145 lignes (9 modules `jobs_*.gd`, sans cycle RefCounted), `GameSystem.tick(t)` branché dans `sim_tick` avec ordre d'appel identique | **52 scènes au vert**, empreintes identiques avant/après chaque refactoring, save v19 inchangée |
| 27 — Graphismes : personnages & biomes (sous-agents Sonnet supervisés) | **Personnages** (`scripts/render/pawn_art.gd`, `TexGen.pawn` y délègue) : 3 corpulences, 10 teintes de peau, 13 coiffures, 5 barbes (~42 %), yeux/sourcils/bouches variés, cheveux gris et rides selon l'âge, pantalons/cols/motifs/couvre-chefs tirés, équipement porté visible (gilet, plastron, casque, grèves, ceinture) avec redessin au changement (`Pawn.gear_sig`) ; pillards 6 têtes × 4 tenues, visiteurs cape + sac (tribu, marchand) ; champ `look` sauvegardé (anciennes sauvegardes : tiré de l'id) ; **Environnements** (`scripts/render/flora_art.gd`) : 4 biomes (`boreal`, `swamp`, `savanna`, `glacier`), flore par biome (`flora` dans `BIOMES`, `WorldGen.pick_tree`) avec 12 plantes (pin, épicéa, palmier, acacia, saule, cyprès chauve, bambou, arbre mort, cactus, arbuste sec, fougère, champignons), herbes de sol par biome, texture du coton, shader de terrain à palettes par biome (cailloux, fissures, mousse, aiguilles, roseaux, glace), transitions bruitées, neige au sol saisonnière ; galeries `tests/gallery_pawns`/`gallery_biomes` (sortie `user://gallery/`) | **Toutes les scènes au vert** (+ `test_biomes2` : 9 biomes × 3 graines), `--bench-render` 5,9 → 6,7 ms/frame (shader plus riche), save v19 inchangée |
| 28 — Retour à l'écran d'accueil | Bouton **« Écran d'accueil »** dans l'en-tête du menu système (à gauche de « Reprendre », visible sur tous les onglets ; double clic « Confirmer ? » : la partie non sauvegardée est perdue) ; signal `SystemMenu.home_requested` → `Main.show_start_screen()` : menu et panneaux fermés, outil/sélection annulés, tutoriel remis à zéro (`reset()`, non compté comme terminé), jeu en pause, HUD caché, `MainMenu` réaffiché sur la vue principale ; le monde reste figé derrière l'écran opaque, entrées monde et caméra bloquées tant qu'il est visible (`cam.ui_blocked`, `_input`/`_unhandled_input`) ; Continuer/Charger/Nouvelle partie/Tutoriel referment l'écran via `world_changed` | `test_return_home` (18 vérifs) + `test_main_menu`, `test_menu_saves`, `test_tutorial`, `test_ui`, `smoke` au vert |
| 29 — Prénoms uniques & raccourcis de l'onglet Ordres | **Prénoms** : `Defs.rand_name(rng, taken, soft)` évite les prénoms déjà portés par un colon (et si possible par un visiteur) en avançant au prénom libre suivant, toujours 2 tirages de rng (parties sans collision inchangées) ; liste épuisée : doublon accepté avec un nom de famille différent ; `Game.unique_name` utilisé par `PawnIdentity.randomize_look` (départ, vagabonds, réfugiés, recrues) et les visiteurs ; **Raccourcis Ordres** : le pan caméra lisait A/D en continu (`Input.is_key_pressed`) et M/R tombaient sur les raccourcis globaux (mobiliser, carte) — table `Main.ORDER_KEYS` (9 lettres) prioritaire panneau ouvert, touches réservées à la caméra via `CameraRig.key_reserved`, aide « Commandes » mise à jour (la mention « R/M retirés » de la session 23 est caduque) | `test_unique_names` (245 parties) + `test_order_hotkeys` + suite complète au vert |
| 30 — HUD v2 & menu Graphismes | **HUD** : tendance des ressources ▲/▼ sur ~3 h de jeu avec infobulle, nourriture orange/rouge selon le stock par colon, ligne Argent corrigée (affichait 0), bord des portraits coloré selon l'état (crise, mobilisé, blessé, humeur critique), bandeau PAUSE permanent + rappel « Vitesse ×N » + libellé de vitesse, pastille « MODE ▸ … · Clic droit / Échap : annuler », jusqu'à 5 alertes + « + N autres », infobulles avec raccourcis (Architecte, Ordres, Zones, Menu) ; **Graphismes** (`scripts/ui/graphics_settings_panel.gd`, `fps_overlay.gd`, `GameOptions`) accessible depuis l'écran de démarrage et l'onglet « Graphismes » du menu système : préréglages Bas/Moyen/Haut/Ultra/Personnalisé, mode d'affichage (fenêtré/plein écran/sans bordure, migration de l'ancienne clé `fullscreen`), résolution, échelle d'interface, Appliquer avec retour automatique après 10 s, VSync, limite FPS, MSAA 2D, compteur FPS, densité des particules météo, éclairage dynamique, vent sur la végétation, braises, vignettage, Rétablir par défaut | `test_hud_v2` + `test_graphics_options`, captures `--screenshot-graphics` / `--screenshot-graphics-game` |
| 31 — Zéro avertissement GDScript | Paramètres inutilisés préfixés `_`, proxys morts supprimés (`job_board`, `game`) avec tests redirigés vers les modules, variables partagées entre modules renommées sans `_` (`pawn`, `hud`), divisions entières explicites ou annotées, faux positif `draft_changed` annoté, masquages et locales inutilisées corrigés dans les tests. Détection : avertissements passés en erreur dans un `[debug]` temporaire + chargement de tous les `.gd` | 52 tests verts |
| 32 — HUD : refonte UX (phases 1 & 2) | **Panneaux d'onglets** : fabrique commune `HudStyle.tab_panel` (scroll, hauteur ≤ 55 %, entre l'inspecteur et la colonne droite, largeurs S/M/L), états vides, Travail lisible (survol de ligne), Planning non tronqué, Recherche par branche avec coûts. **Colonne droite** : alertes triées par gravité et nommées (raid intégré, clic = cycle des cibles), résumé de colonie (colons, vivres en jours, richesse), ressources secondaires repliables, clic = centrer sur une pile. **Journal d'événements** (`hud_log.gd`) cliquable, sans doublons, figé en pause, compact quand un panneau est ouvert ; **flèches hors écran** (`hud_offscreen.gd`) vers pillards et incendies. **Barre des colons** incrémentale + badge de mobilisation + « Libérer tous (R) ». **Barre du bas** en 3 groupes, noms complets, icônes distinctes, raccourcis F2 Architecte · F3 Ordres · F4 Zones · F6 Travail · F7 Planning · F8 Recherche. **Architecte** par catégories (coûts manquants en rouge, verrous de recherche), visible avec l'inspecteur. **Inspecteur de colon** : en-tête (tâche, humeur, 3 pensées clés, besoins critiques) + onglets Besoins/Santé/Équipement/Social/Caractère, mise à jour sans reconstruction ; **actions contextuelles** (`hud_gizmos.gd`) selon la sélection ; inspecteur de bâtiment/tuile harmonisé (bills sur deux lignes). Typographie unifiée `HudStyle.FS_*` (12 px minimum), bandeaux du haut empilés | `test_hud_v3_alerts`, `test_bottom_bar`, `test_inspector_v2` ; 55 tests verts |
| 33 — Personnages genrés & nettoyage (sous-agents Sonnet supervisés) | **Diagnostic** : import sans avertissement, 54 scènes au vert ; deux messages moteur supprimés — `save_load._read_file` contrôle la longueur annoncée (`get_32`) avant `get_var` (sauvegarde tronquée rejetée sans `ERROR` moteur), `test_graphics_options` libère les ancres de `weather_fx` avant d'en fixer la taille. **Genre** (`male`/`female`, clé `look.gender`) : prénoms scindés en `Defs.FIRST_NAMES_M`/`FIRST_NAMES_F` (30 chacun, `FIRST_NAMES` = union), `rand_name`/`Game.unique_name` prennent un genre, `Defs.gender_of_name` ; genre tiré d'abord puis prénom, coiffure et look assortis (colons, visiteurs) ; recrue renommée selon le genre du dessin du pillard ; pillards/alliés : `PawnArt.seeded_gender` ; anciennes sauvegardes : `PawnArt.ensure_gender` déduit du prénom (sinon barbe), une femme perd sa barbe — save v19 inchangée. **Dessin** (`pawn_art.gd`, cache `pawn_v3`) : femmes sans barbe, coiffures pondérées par genre (`HAIR_W_FEMALE`/`HAIR_W_MALE`), silhouette (épaules, taille, hanches), cils, lèvres, sourcils fins ; hommes en trapèze, sourcils marqués ; pour tous ombre de la tête, plis, manchettes, reflets ; ♂/♀ dans l'onglet Personnage de l'inspecteur ; galerie `gallery_pawns` par genre (`-- --zoom=N`). `test_unique_names` limité à 30 recrues (taille d'une liste par genre) | `test_pawn_gender` ; 56 scènes vertes, 0 avertissement |
| 34 — Flore : diversité & saisons (sous-agents Sonnet supervisés) | **Espèces** (`defs.gd` `PLANTS` + `BIOMES.flora`, nouveau `scripts/render/flora_art_ext.gd`) : 8 arbres à bois (`kind: tree`, coupe/incendie/passabilité par le `kind`) — érable, hêtre, mélèze, sapin enneigé, baobab, palétuvier, kapokier, arbre de Josué ; 2 buissons (arbuste fleuri, saguaro) ; 4 décors `kind: grass` (fleurs sauvages, hautes herbes, roseaux, lichens) placés par une passe `extras` de `worldgen.gd` indépendante du tirage des arbres (roseaux ×6 sur marais/près de l'eau). **Rendu** : `FloraArt.polish` (liseré de lumière haut-gauche, ombre bas-droite) sur toute la flore, chêne/bouleau retravaillés (écorce, mousse, glands, chatons, sous-feuillage), couronnes en grappes `FloraArtExt._crown`. **Saisons** : `FloraArtExt.DECIDUOUS` (chêne, bouleau, érable, hêtre, mélèze), `TexGen.plant(…, season)` avec clé `_q<saison>` (+ `n` hiver froid) pour les seuls caducs ; `WorldView` suit les sprites caducs, pré-génère la saison suivante (≤ 2 ms/frame) et bascule les textures au changement de saison (~8 ms pour 2 123 arbres) ; bonne saison dès le chargement ; galerie `gallery_biomes -- --seasons` | `test_flora` + `test_seasons_flora` ; 58 scènes vertes ; banc de rendu 5,80 → 5,89 ms/frame, `bench_sim` empreinte inchangée |
| 35 — Dette technique (3 sous-agents Sonnet en parallèle) | **Simulation** : `GWorld` indexe les piles (`_item_ids` par id, rang d'insertion `_item_seq`, `item_tiles_ordered`, `rebuild_item_index`, `set_item_stacks` au chargement) — `nearest_stack`/`nearest_food` partent de l'index avec le même ordre que l'ancien scan ; `buildings_in_radius` (boîte englobante, ordre des clés via `_bseq`) pour `Combat.explode`. **UI** : `world_map_panel` et `TutorialHighlight` ne tournent plus hors affichage, redraw ≤ 20 Hz (`redraw_count`) ; capture `-- --screenshot-hud --capture-size=WxH` (base, inspecteur, Travail, Architecte) ; badges de raccourci décalés. **Flore** : `FloraArtExt.SEASONAL` (caducs + buisson à baies + arbuste fleuri) — fleurs, baies mûres, feuillage roussi, ramure nue (neige en biome froid), baies visibles toute l'année ; baobab redessiné (tronc évasé à contreforts, branches tortueuses, couronne plate clairsemée) ; `test_flora` fait abattre les 8 nouveaux arbres par des colons | `test_perf_indexes`, `test_ui_redraw` ; empreintes `bench_sim`/`bench_big` identiques |

### Dette technique connue (issue de l'audit, session 23)

> À vérifier manuellement en jeu (non couvert par les tests headless) : pan
> caméra pendant la saisie, M sur la carte du monde, Espace après un clic sur
> un bouton de vitesse, scroll conservé des panneaux, inspecteur rafraîchi.

- ~~**Gameplay**, **Performance**, **Robustesse**, **Architecture** (audit session 23)~~ ✅ traités en sessions 24–25.
- ~~**Performance**, **Architecture** (reste de la session 25)~~ ✅ traités en session 26.
- **Performance (reste)** : ~~`combat.explode` parcourt tous les `world.buildings`~~ (seules les tuiles du rayon, ordre des clés conservé, session 35) ; ~~`nearest_stack`/`nearest_food` rescannent `world.items`~~ (index des piles par id + rang d'insertion, session 35) ; ~2 000 draw calls restants (un sprite par tuile : regroupement par chunk possible mais change l'ordre de tri) ; ~~`HUD._on_stats` reconstruit la barre des colons~~ (barre incrémentale, session 32) ; ~~`world_map_panel`/`tutorial_panel` redessinent à chaque frame~~ (process coupé hors affichage, pulsation à 20 Hz au plus, session 35).
- **HUD (session 32)** : ~~non vérifié sous 1600×900~~ (vérifié en 1600×900 et 1920×1080 via `-- --screenshot-hud --capture-size=WxH`, rien à corriger, session 35) ; icônes interdire/autoriser des portes non vues en capture ; ~~badges de raccourci serrés~~ (session 35) ; panneau Travail en scroll horizontal au-delà d'environ 12 colons.
- ~~**Flore (session 34)** : baobab stylisé ; buissons identiques toute l'année ; coupe testée sans colon~~ ✅ traités en session 35.
- **Index des piles (session 35)** : tout accès direct à `world.items` qui ajoute/retire des clés doit être suivi de `rebuild_item_index()` (passer par `add_item`/`take_items`).
- **Personnages (session 33)** : à la taille réelle du sprite, la différence de silhouette homme/femme reste discrète (la coiffure et le visage portent l'essentiel) ; au-delà de 30 colons d'un même genre, prénom en doublon (nom de famille différent).
- **Graphismes (session 30)** : l'échelle d'interface agrandit toute la fenêtre (monde compris) ; plein écran exclusif et limite FPS non vérifiés visuellement.
- **Architecture (reste)** : la sérialisation reste centralisée dans `save_load.gd` (pas de `serialize/deserialize` par système) ; `ecology` et `trade` ont plusieurs points d'appel dans `sim_tick` (phases nommées, pour garder l'ordre exact des appels).

## Feuille de route vagues 0–16 terminée ✅

Toutes les vagues 0 à 16 définies dans [PLAN.md](PLAN.md) sont implémentées et couvertes par les 55 tests automatisés (`smoke` + 54 `test_*` dont `test_tutorial`, `test_main_menu`, `test_audit_fixes`, `test_save_roundtrip`, `test_minor_ai`, `test_minor_systems`) + les bancs `bench_sim` et `bench_big`, `analyze`/`analyze_hud`/`analyze_v16` et l'audit zéro-fuite (**save v19**). Les sessions 23–26 (maintenance) ont corrigé les bugs relevés par l'audit, sécurisé la sauvegarde, optimisé la simulation et le rendu et découpé `hud.gd`/`game.gd` ; la dette restante est listée ci-dessus.

La **vague 16** (écran de démarrage et tutoriel guidé) est **livrée en save v19** avec ses deux tests dédiés. La **vague 15** (armure fine, allow/forbid, minifiables, étagères, hôpital, ventilation et caravane avancée) est livrée en save v18. Les seuls éléments volontairement exclus restent les extensions DLC (🚫) et, au-delà : brouillard de guerre temps réel, cartes multiples simultanées et contenus inspirés des DLC (idéologies, royauté, génétique, anomalies).
