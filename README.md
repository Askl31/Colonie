# Colonie — un clone de RimWorld en Godot 4.7

> 📋 **Avancement détaillé** : voir [SUIVI.md](SUIVI.md) — inventaire complet des
> fonctionnalités implémentées vs RimWorld, avec tests et prochaines étapes.

Un jeu de gestion de colonie type *RimWorld* : quatre colons s'écrasent sur une
planète sauvage générée procéduralement (9 biomes, saisons, météo). Il faut les
nourrir, les loger, exploiter la forêt et la mine, cultiver, cuisiner,
rechercher, commercer, câbler l'électricité — et survivre aux raids, aux hivers
rigoureux et aux incendies.

**Aucun asset externe** : toutes les textures (terrains, arbres, bâtiments,
objets, colons, animaux, flammes, lumières) sont générées par code
(`scripts/render/texture_gen.gd`).

## Lancer le jeu

1. Ouvrir le dossier dans **Godot 4.7** (le projet a été créé avec 4.7.2).
2. Appuyer sur **F5** (Lancer le projet).

Ou en ligne de commande :

```
Godot_v4.7.2-stable_win64.exe --path .
```

## Commandes

| Action | Commande |
|---|---|
| Sélectionner (colon, animal, pillard, objet) | Clic gauche (`Maj+Clic` pour une escouade de colons) |
| Annuler l'outil / désélectionner / Menu | Clic droit ou Échap |
| Mobiliser / démobiliser un colon ou une escouade (draft) | R sur le colon ou l'escouade sélectionnée |
| Ordre à un colon mobilisé : déplacer / attaquer / soigner | Clic droit sur la carte / un ennemi / un allié blessé |
| Vitesse : pause / x1 / x2 / x3 | Espace / 1 / 2 / 3 (bas-droite) |
| Déplacer la caméra | ZQSD, WASD, flèches ou clic milieu |
| Zoom | Molette |
| Suivre un colon / colon suivant | Portrait en haut-gauche ou Tab |
| Construire | 🔨 Architecte (bas-gauche) → clic pour poser, glisser pour les murs |
| Défense active (pièges IED, mortier, éteigneur, console de comms) | Architecte → **Défense** ; mortier : inspecter → **Bombarder** puis clic gauche sur la zone (15–80 tuiles) |
| Ordres (abattre, miner, récolter, démolir, chasser, apprivoiser, abattre bétail, fouiller) | Onglet ⛏ Ordres ; panneau ouvert : A Abattre, M Miner, R Récolter, D Démolir, C Chasser, T Apprivoiser, B Abattre bétail, F Fouiller, X Annuler (ces lettres priment alors sur la caméra et sur R/M) |
| Raccourcis de l'onglet Ordres | A abattre, **M miner**, **R récolter**, D démolir, C chasser, T apprivoiser, B abattre bétail, F fouiller, X annuler — tant que le panneau Ordres est ouvert, M et R priment sur la carte du monde et sur Mobiliser |
| Ouvrir un onglet du bas au clavier | F2 Architecte, F3 Ordres, F4 Zones, F6 Travail, F7 Planning, F8 Recherche (H Historique, M Carte du monde) |
| Annuler des désignations et plans (outil Annuler) | X (depuis n'importe quel onglet) |
| Carte du monde (ouvrir / fermer) | M |
| Sauvegarde / chargement rapide | F5 / F9 (aussi menu ouvert) |
| Zones (stock, culture, enclos) | Onglet ▤ Zones |
| Priorités de travail & arborescence | Onglet ✎ Travail — table 1-4, `+` par colon pour déplier ses métiers |
| Planning horaire par colon (sommeil/travail/loisir) | Onglet ⏰ Plan. — clic sur un bloc d'heure |
| Tenues / uniformes des colons | Onglet Tenues (Assign) — matrice colons × tenues & pièces requises |
| Drogues : prendre une dose / politique par colon | Inspecteur du colon → section SUBSTANCES → **Prendre** ; Onglet Tenues → **Politique de drogues** |
| Conteur, scénario de départ, nouvelle carte | Menu (Échap) → Partie & Options |
| Animaux apprivoisés (santé, dressage, gestation, abattage) | Onglet Animaux (avec filtre de recherche) |
| Restrictions de zones par colon | Onglet Accès — tracer une zone autorisée |
| Recherche (projet, progression, déverrouillages) | Onglet ◎ Rech. — cliquer un nœud pour le sélectionner |
| Factions (goodwill, cadeaux, renforts, orbital) | Onglet ⚑ Fact. |
| Quêtes (livraisons, hospitalité, réfugiés) | Onglet ? Quêtes — bouton Livrer quand le stock le permet |
| Journal historique de la colonie | Onglet Hist. ou H (filtres par catégorie) |
| Courbes de statistiques dans le temps | Onglet Stats (nourriture, population, argent, réputation) |
| Commercer avec une caravane | Sélectionner la caravane → bouton Commercer (achat/vente ×1/×10/tout + filtre) |
| Fabriquer (repas, bandages, armes…) | Cliquer un poste de travail (feu, table) → bills (filtre, ajouter, quota, pause) |
| Carte du monde (sites, caravanes, avant-postes) | Onglet 🗺 Monde ou M |
| Aperçu du réseau électrique (production/consommation, pannes) | P |
| Menu système (Sauvegardes, Commandes, Aide, Options) | Bouton Menu (bas-droite), Échap, ou F1 pour l'aide |
| Tutoriel guidé (14 étapes, jeu en pause) | Écran de démarrage → « Tutoriel guidé » ; rejouer : Menu → Aide & Guide → Rejouer le tutoriel |
| Sauvegarde / Chargement rapide | F5 / F9 ou Menu → Sauvegardes |
| Retour à l'écran d'accueil (partie non sauvegardée perdue, confirmation) | Menu (Échap) → bouton « Écran d'accueil » de l'en-tête (2 clics) |

## Interface

Disposition inspirée de RimWorld : barre des colons en haut-gauche
(portraits buste, barres d'humeur et de santé, couleur selon l'état d'esprit),
lecture des ressources (dont l'Argent) en haut-droite, alertes de colonie cliquables juste
dessous (blessés, famine, humeur critique — clic = caméra), alerte de raid,
barre inférieure unifiée sans superposition (Architecte en grille multi-lignes en bas-gauche,
13 onglets au centre, bloc temps/météo 2 lignes et vitesse/Menu en bas-droite), panneau d'inspection en bas-gauche (portrait, tâche en
cours, besoins, compétences avec barres d'XP, affections, mobilité/douleur,
pensées), prénom affiché au-dessus du colon sélectionné, infobulles partout.
Au lancement, un **écran de démarrage** propose *Continuer la dernière
partie*, *Charger une partie*, *Tutoriel guidé*, *Nouvelle partie libre*,
*Options* et *Quitter* ; le HUD n'apparaît qu'une fois une partie ouverte.
Pendant le tutoriel guidé, un panneau dédié (progression en 14 pastilles,
boutons Précédent/Suivant/Passer, cadre clignotant autour de l'élément à
utiliser, anneau doré sur la tuile cible) garde le jeu en pause.
Un menu système modal (F1 ou Échap) regroupe Sauvegardes (emplacements nommés),
Commandes, Aide & Guide, Partie & Options (graine personnalisée) et **Graphismes**
(également accessible depuis l'écran de démarrage) : préréglages Bas/Moyen/Haut/Ultra/
Personnalisé, mode d'affichage, résolution, échelle d'interface, VSync, limite FPS,
MSAA 2D, compteur FPS et effets (météo, éclairage, vent, braises, vignettage) ;
« Appliquer » revient automatiquement en arrière après 10 s sans confirmation.
Le HUD affiche la tendance des ressources (▲/▼ sur ~3 h), un bandeau PAUSE, la
vitesse courante et une pastille du mode en cours (Clic droit / Échap : annuler).

## Systèmes de jeu

- **Génération procédurale** : lacs, rivière, montagnes minables (pierre, acier),
  forêts, buissons à baies, guimauve médicinale, terrain riche, ruines anciennes,
  complexes anciens multi-tuiles verrouillés, faune selon le biome (15 espèces).
- **Colons autonomes** : faim, sommeil, joie, humeur (pensées, dont beauté de salle),
  crises mentales, 9 compétences avec expérience (Construction, Minage, Plantes,
  Cuisine, Mêlée, Tir, Médecine, Intellect, Animaux).
- **Personnalité** : chaque colon a une histoire (10 backstories), 1-4 traits de
  caractère (sanguin, paresseux, brave, pyromane, oiseau de nuit…), des
  passions (flammes dans l'onglet Travail : XP ×1.5, double flamme ×2.25) et un
  âge qui avance. Les traits modifient vitesse de travail, humeur, seuil de
  panique et interactions sociales.
- **Crises mentales multiples** : sous le seuil personnel d'humeur, un colon
  craque — errance triste, repli, beuverie près du feu, ou (humeur brisée)
  furie meurtrière, rage sadique et pyromanie (réservée aux pyromanes : vrais
  incendies qui se propagent et consument la végétation).
- **Relations sociales** : les colons proches discutent, complimentent,
  s'insultent ou flirtent ; les opinions évoluent vers amitiés, rivalités,
  amours, mariages — et ruptures. Le deuil d'un proche pèse sur les survivants.
- **Loisir & planning** : le besoin de Joie s'entretient aux bâtiments de
  loisir (table de billard, échiquier, télévision) ; l'onglet Planning
  programme chaque heure (Libre/Travail/Sommeil/Loisir) — coucher et lever à
  heure fixe.
- **Vêtements & armure** : les colons arrivent habillés (tunique, pantalon,
  parfois cuir) ; les vêtements absorbent une part des dégâts sur la partie
  couverte et s'usent jusqu'à la destruction.
- **Corps détaillé** : 8 parties du corps, coups localisés (le torse encaisse),
  blessures qui saignent, infections si elles ne sont pas soignées, cicatrices,
  douleur ; jambes abîmées = déplacement ralenti, bras abîmés = travail ralenti.
- **14 métiers** avec priorités réglables : Défense, Médecine, Lutte anti-incendie,
  Manutention (qui ravitaille aussi générateurs et tourelles), Construction,
  Agriculture, Coupe, Minage, **Forage profond**, Cuisine, Chasse, Recherche,
  Fabrication, Animaux — avec
  réservations de cibles, restrictions de zones et refus des chantiers inaccessibles.
- **Combat & raids** : des vagues de pillards arrivent à partir du ~6ᵉ jour (taille
  croissante). Ils pourchassent les colons, percent les murs si le chemin est bloqué,
  et fuient quand ils sont trop blessés — ou se rendent (butin d'acier et parfois
  une arme sur les cadavres). Les colons ripostent automatiquement, s'engagent
  via le métier Défense, fuient gravement blessés. Dégâts flottants, barres de
  vie, flash de coups.
- **Armes à distance** : arc, arbalète, pistolet, fusil, fusil de précision,
  lance-grenades. Un colon ramasse et équipe automatiquement une meilleure arme
  au sol ; il tire alors à distance (compétence Tir) selon la portée, la ligne
  de vue (Bresenham), la couverture de la cible et la qualité de l'arme. Les
  armes à feu consomment des munitions (rechargées depuis les stocks).
- **Mobilisation (draft)** : R suspend le cerveau automatique d'un colon — il
  attend les ordres du joueur (clic droit : déplacer, attaquer, soigner un
  allié). Les besoins vitaux (faim, épuisement) passent toujours en premier.
  Barre de mobilisation sous la barre des colons.
- **Prisonniers** : un pillard rendu (drapeau blanc) est capturé par un manœuvre
  dès qu'un **lit de prison** existe, nourri automatiquement, puis recruté
  (chance selon les repas reçus — il rejoint alors la colonie) ou libéré.
  Un prisonnier affamé s'évade ou meurt.
- **Médecine** : les colons blessés sont soignés par leurs camarades (métier Médecine),
  deux fois plus efficacement avec de la médecine herbale ; on guérit aussi en dormant.
- **Recherche** : un arbre de 30 technologies en 9 branches (Cuisine,
  Agriculture, Médecine, Armes, Loisir, Construction, Commerce, Électricité,
  Minage). Un colon
  affecté au métier Recherche bosse au banc (compétence Intellect) et fait
  avancer le projet sélectionné ; les nœuds déverrouillent recettes,
  bâtiments et cultures. La branche Électricité (vague 5) ouvre câbles,
  générateurs, éoliennes, accumulateurs, puis chauffage, réfrigération,
  tourelles et hydroponie.
- **Fabrication & bills** : chaque poste de travail (feu de camp, table)
  prend des commandes — repas, bandages, médecine propre, munitions, armes de
  l'arc au fusil de précision. Les colons apportent les ingrédients au poste,
  travaillent, et le produit sort avec une qualité (Médiocre→Légendaire)
  selon la compétence du fabricant ; les commandes tournent indéfiniment ou
  s'arrêtent à un quota.
- **Économie & commerce** : l'argent s'accumule en piles (trésorerie de
  départ 250). Des caravanes de la tribu ou des colporteurs arrivent tous
  les 8-12 jours pour échanger ~2 jours (le marchand vend plus cher qu'il
  n'achète ; bon goodwill et recherche « Négociation » améliorent les
  prix). La recherche « Balise orbitale » permet d'appeler un marchand
  orbital (100 argent, pod de largage le lendemain).
- **Factions** : Pirates des Terres Rouges (hostiles — c'est d'eux que
  viennent les raids), Tribu de la Rivière, Ligue des Colporteurs, Ancien
  Empire. Le goodwill évolue (cadeaux à 50 argent, quêtes remplies, raids
  repoussés) ; 200 argent achètent deux renforts alliés qui traquent les
  pillards quelques jours.
- **Quêtes** : toutes les 2-4 jours — livrer des marchandises (contre
  argent et réputation), accueillir des visiteurs à nourrir (comme des
  prisonniers), soigner un réfugié. Récompenses versées au camp, échec si
  délai dépassé ou visiteurs affamés.
- **Construction** : murs bois/pierre (drag périmètre), porte, lit, feu de camp,
  table, tabouret, table de billard, échiquier, télévision. Les plans
  nécessitent la livraison des matériaux avant le chantier ; les démolitions
  remboursent la moitié des ressources.
- **Agriculture** : zones de culture (riz, pomme de terre et maïs via
  recherche), croissance selon la fertilité du sol, récolte automatique,
  remplacement de l'herbe.
- **Cuisine** : 3 riz (ou viande) → 1 repas au feu de camp (meilleure humeur) ;
  la recherche ajoute les repas fins (+12) et somptueux (+20), et la
  conservation (repas de survie 15 j).
- **Péremption** : les aliments vieillissent (riz 30 j, viande 6 j, baies 10 j,
  repas 5 j) puis se transforment en nourriture avariée — teinte verdâtre quand
  la fraîcheur touche à sa fin, mangeable en dernier recours (mauvaise humeur,
  30 % de risque d'intoxication alimentaire).
- **Chasse** : désignation d'un animal, poursuite au corps à corps, fuite du gibier.
- **Saisons & météo (vague 4)** : 4 saisons de 15 jours (année de 60 jours) affichées
  dans la barre de temps ; la météo tire selon biome et saison — ciel dégagé, pluie,
  neige, brouillard (vision réduite à 12 tuiles), orage (foudre qui allume des
  incendies), canicule et vague de froid. La pluie éteint les feux, la neige et la
  pluie ralentissent la marche ; particules et teintes en temps réel.
- **Température & climat (vague 4)** : chaque biome a ses moyennes par saison, modulées
  par l'heure et la météo. Sous 4 °C ressentis, un colon attrape l'hypothermie ;
  au-dessus de 36 °C en canicule, un coup de chaleur. Les murs proches (+5 °C), les
  feux de camp (+12 °C) et les vêtements (isolation de la veste de cuir, de la
  casquette) protègent du froid ; pensées associées.
- **Lutte anti-incendie (vague 4)** : les incendies (pyromanie, foudre, sécheresse)
  se propagent ; le métier Lutte anti-incendie (priorité 1) envoie les colons
  éteindre les feux proches de la colonie — alerte « Incendie ! » cliquable.
- **Biomes (vague 4)** : à la création d'une carte (Menu → Partie & Options),
  choisissez la Forêt tempérée, le Désert brûlant (sable dominant, torride), la
  Brousse aride, la Jungle humide (forêt dense, sols fertiles), la Toundra gelée
  (hiver polaire, neige), la Forêt boréale (épicéas, pins), le Marécage (saules,
  cyprès chauves), la Savane (acacias, herbes dorées) ou le Glacier (neige
  permanente, froid extrême) — chacun module terrains, palette du sol, flore
  propre (pins, palmiers, bambous, cactus, arbres morts, fougères, champignons…),
  roches, faune, météo et températures ; la neige recouvre le sol en hiver.
- **Apparence des personnages** : corpulences, teintes de peau, 13 coiffures,
  barbes, traits du visage et cheveux gris selon l'âge ; l'équipement porté
  (gilet, plastron, casque, grèves) se voit sur le sprite ; les pillards (6 têtes
  × 4 tenues) et les visiteurs (cape, sac) ont leurs propres looks.
- **Ruines anciennes (vague 4)** : 3-6 ruines parsèment la carte — murs de pierre
  ébréchés (démontables) et sarcophages à fouiller (ordre Fouiller) : argent, acier,
  médecine… mais 18 % de risque de piège explosif ancien.
- **Carte du monde (vague 4)** : villages alliés, camps de bandits et ruines
  entourent la colonie. Envoyez une caravane (jusqu'à 3 colons) : mission commerciale
  au village, fouille de ruine, ou assaut du camp de bandits (quête dédiée) — les
  colons voyagent, agissent, reviennent avec le butin. Un site épuisé peut devenir
  un avant-poste (rente d'argent quotidienne).
- **Électricité (vague 5)** : câblez un **générateur à bois** (ou une **éolienne**,
  plus productive sous la tempête) vers vos appareils : **lampes** (éclairées la
  nuit), **chauffage** (+9 °C ressentis) et **climatiseur** (−9 °C) pour dompter
  les saisons, **réfrigérateur** (péremption ralentie ×10 dans un rayon 3×3),
  **porte automatique** (passage fluide), **tourelle** (tire seule sur les
  pillards à portée, munitions apportées par les colons) et **bassin
  hydroponique** (culture hors-sol ×1.5, ignorer la fertilité du sol en peignant
  une zone de culture dessus). Les **accumulateurs** tamponnent le surplus ;
  quand la consommation dépasse production + réserve : **panne de courant**
  (alerte cliquable). La pluie sur un câble exposé peut provoquer un
  **court-circuit** incendiaire — couvrez vos réseaux. Touche **P** : aperçu
  coloré du réseau (bilan par composante). Les colons ravitaillent
  automatiquement générateurs (bois) et tourelles (munitions).
- **Cycle jour/nuit** : éclairage chaud à l'aube/crépuscule, lumières des feux
  de camp et des lampes branchées la nuit.
- **Animaux avancés (vague 6)** : 15 espèces par biome (cerf, lapin, renard,
  sanglier, poule, vache, mouton, cochon, cheval, labrador, chat, loup, ours,
  bœuf musqué, dromadaire). Les herbivores broutent ; les carnivores affamés
  chassent gibier et bétail ; en mid-game, des meutes enragées attaquent le camp.
  Apprivoisez la faune ou achetez du bétail aux caravanes (métier Animaux),
  dressez à l'obéissance et à la garde, récoltez lait/laine/œufs/cuir, élevez
  en **enclos** (clôtures et portes de clôture) et gérez les portées.
- **Restrictions de zones (vague 6)** : l'onglet **Accès** permet de confiner
  les chantiers d'un colon à des zones autorisées (manger/dormir/défendre restent libres).
- **Menaces avancées (vague 7)** : 5 profils de raids (**assaut, tireurs
  d'élite, sapeurs aux explosifs, sièges au mortier, pods de largage**),
  **vaisseaux mécanoïdes** (**Faucheurs** & **Lanciers**), **infestations
  d'insectes** (ruche + mégascarabées/spélopèdes/mégaraignées), **anciens
  dangers** en ruines, et gestion complète des **prisonniers** (recrutement
  social, rançon +75, vente à caravane, exécution, évasion si affamé).
- **Interface avancée (vague 8)** : onglets **Historique** (H, journal 500 entrées
  filtrable par type), **Stats** (courbes d'évolution toutes les 6 h) et **Tenues / Assign**
  (matrice colons × tenues configurables), **filtres de recherche** (Architecte,
  Animaux, Commerce, bills), **arborescence détaillée** dépliable par colon dans
  l'onglet Travail et **Options** système (plein écran, volume audio, vitesse par défaut).
- **Sols, salles & propreté (vague 11)** : posez des **sols** (plancher bois,
  dalles de pierre, tôle, moquette — chantiers avec livraison de matériaux,
  déplacement accéléré, cultures bloquées, démolition remboursée) dans la
  catégorie **Sols** de l'Architecte ; chaque pièce fermée devient une **salle**
  avec rôle assignable au clic (chambre, dortoir, salle à manger, cuisine,
  hôpital, laboratoire…) et statistiques (propreté, richesse, beauté,
  impression) ; la **saleté** (sang, vomi, débris, cendres, bouse) s'accumule
  et se nettoie avec le **14ᵉ métier Nettoyage** ; quatre nouveaux **besoins**
  (Confort, Beauté, Extérieur, Espace) pèsent sur l'humeur (bon lit, pièce
  spacieuse, air extérieur, repas à table…).
- **Minage profond, minerais & géothermie (vague 12)** : les montagnes cachent des
  **filons profonds** (acier, composant, or, jade, plasteel, uranium) qu'un
  **scanner géologique** révèle dans son rayon ; une **foreuse profonde** alimentée
  les exploite (métier Forage profond), un minerai par cycle. Le **scanner longue
  portée** localise des **gisements miniers** sur la carte du monde. Les montagnes
  abritent aussi des **geysers de vapeur** : la **turbine géothermique** posée
  dessus produit de l'électricité sans carburant ; le **moulin à eau** en produit
  au bord d'une eau courante. La **pompe à humidité** assèche eau et marais, les
  **ponts** franchissent l'eau, et la culture de **coton** fournit le **tissu** de
  la couture.
- **Défense active (vague 13)** : l'onglet **Défense** de l'Architecte propose des
  **pièges IED** (incendiaire, EMP, mousse, antigrain, fumigène) — posés au sol,
  armés à la construction, non adjacents, invisibles pour l'IA ennemie et à usage
  unique : un pillard qui marche dessus déclenche l'effet (explosion et incendie,
  coupure EMP du réseau, extinction, nuage de fumée qui réduit la vision à 6
  tuiles). Le **mortier** tire en indirect (portée 15–80, **sans ligne de vue**) des
  **obusiers HE / incendiaires / fumigènes** stockés sur place et ravitaillés par
  les colons ; l'**éteigneur à mousse** électrique éteint automatiquement un feu de
  sa salle ; la **console de comms** appelée depuis le réseau demande des
  **renforts** (200 argent), un **marchand orbital** (100) ou une **quête**, avec
  une réponse sous quelques heures.
- **Drogues & maladies (vague 14)** : un laboratoire de fortune (table + recherche
  **Pharmacologie**) produit **bière**, **herbe à fumer**, **go-juice**, **wake-up**,
  **flake**, **thé de psychite** et, avec **Chimie avancée**, le **luciferium**.
  Chaque dose applique un effet temporaire (humeur, douleur soulagée, vitesse ou
  travail modifiés) mais fait monter la **tolérance** vers l'**overdose** ; les
  produits durs créent une **dépendance** avec **manque** douloureux (le luciferium
  peut tuer). La **peste** est contagieuse entre colons proches, le **paludisme**
  frappe la jungle et la **maladie du sommeil** les climats chauds ; guérir confère
  une **immunité** temporaire. Un **vagabond** peut rejoindre la colonie, un pod
  s'écraser, etc.
- **Conteurs, scénarios & événements (vague 14)** : choisissez à la création un
  **conteur** (**Équilibré**, **Paisible**, **Aléatoire**) qui module la **courbe de
  menace** (taille et fréquence des raids) et les **événements aléatoires**
  (aurores, éclipse, **éruption solaire** qui coupe le réseau, retombées toxiques,
  hiver volcanique, bourdonnements psychiques, grappe mécanoïde, troupeau,
  bétail égaré, épidémie…) ; quatre **scénarios de départ** (Rescapés du crash,
  Tribu perdue, Explorateur fortuné, Nudité brutale). Un **learning helper**
  affiche en haut-droite les leçons contextuelles (premier raid, premier
  prisonnier, première maladie, drogues…).
- **Armure fine & dégâts typés (vague 15)** : chaque arme porte un **type de dégât**
  (tranchant, contondant) et une **pénétration d'armure** (AP % — les balles
  percent les plaques, les masses les écrasent) ; la chaleur **brûle**. Le
  **plastron**, le **casque** et les **grèves d'acier** protègent par type et par
  partie du corps, s'usent sous les coups et se fabriquent après la recherche
  **Armure en plaques**. Trois **ceintures utilitaires** à déclenchement
  automatique : **ceinture bouclier** (amortit un coup puis recharge), **jump
  pack** (bond à l'opposé de l'agresseur sous 35 % de vie) et **ceinture
  fumigène** (nuage de fumée sous 40 %) — après la recherche **Ceintures
  utilitaires**. L'inspecteur permet de **retirer** chaque pièce portée.
- **Allow/Forbid, étagères & meubles démontables (vague 15)** : **interdisez** les
  objets d'une tuile ou le **passage d'une porte** depuis l'inspecteur (piles
  rouges) — les colons les ignorent. Les meubles qualifiables (lits, tables,
  loisirs, lampe, sculpture, étagère) se **démontent** en items transportables et
  se **réinstallent** à qualité conservée (travail ÷ 4). L'**étagère** accepte
  3 piles distinctes par tuile ; le **lit médical** et le **moniteur de vitaux**
  (nœud **Salle d'hôpital**) portent les soins à ×1.5, puis ×2 en salle propre ;
  la **ventilation** alimentée relaie chauffages et climatiseurs à travers les
  murs (×0.75).
- **Caravane avancée (vague 15)** : les caravanes embarquent des **provisions**
  (1 repas/membre/jour, la faim ralentit et blesse en cas de pénurie), des
  **animaux de bât** (cheval, dromadaire, bœuf musqué : +40 à +60 de portage,
  légère lenteur) et pratiquent le **foraging** (bonus près des **landmarks** :
  lac, col, bosquet). Chaque journée peut apporter une **embuscade** (résolue
  par la force de frappe du groupe — butin ou blessés) ; au 3ᵉ jour la caravane
  **campe** 8 h (repos soignant). Plusieurs caravanes simultanées, **routes**
  dessinées entre sites proches, et un butin limité par la capacité (le surplus
  reste sur place).
- **Écran de démarrage & tutoriel guidé (vague 16)** : au lancement, un écran
  titre propose **Continuer** (sauvegarde rapide F5, bouton grillé sans
  sauvegarde), **Charger une partie** (liste des emplacements), **Tutoriel
  guidé**, **Nouvelle partie libre**, **Options** (plein écran, volume, vitesse,
  biome/scénario/conteur/graine par défaut) et **Quitter** ; les options sont
  persistées dans `user://options.cfg`, indépendamment des sauvegardes. Le
  **tutoriel guidé** enchaîne **14 étapes bloquantes** (jeu en pause, entrées
  filtrées : seuls les clics et les touches de l'étape passent) : principe et
  interface, caméra, sélection, temps, zone de stock, abattage, culture, lits,
  feu de camp, priorités de travail, nourriture, santé, recherche,
  mobilisation & sauvegarde — panneau avec progression, cadre clignotant sur
  l'élément d'interface à utiliser, anneau doré sur la tuile cible ; chaque
  étape est passable, le tutoriel rejouable depuis l'Aide, sa progression
  sauvegardée avec la partie.
- **Sauvegarde** binaire complète (`user://colonie.save`), version 19 — les
  sauvegardes plus anciennes (v2 à v18) sont chargées et migrées à la volée.

## Rendu

Tous les visuels sont produits par code (`texture_gen.gd` + shaders) : textures
haute définition anti-aliasées (ombrées, détourées façon RimWorld), terrain fondu
par shader GPU (transitions douces entre terrains, eau animée, rivages), murs et
roches auto-raccordés à leurs voisins, arbres et cultures animés par le vent,
braises au-dessus des feux de camp, barres de vie, textes de dégâts flottants,
vignettage, HUD ardoise/laiton avec icônes vectorielles générées.

## Tests automatisés

```
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/smoke.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_gameplay.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_raid.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_items.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_health.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_save_migration.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_menu_saves.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_ranged.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_draft.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_prisoner.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_social.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_traits.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_schedule.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_ui.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_economy.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_research.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_bills.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_hud_v2.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_graphics_options.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_factions.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_panels.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_weather.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_temperature.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_biomes.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_worldmap.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_power.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_fridge.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_turret.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_animals.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_raid_types.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_infestation.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_prisoner_full.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_deepmining.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_defense.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_wave14.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_armor.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_qol.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_caravan2.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_audit_fixes.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_save_roundtrip.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_minor_ai.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_minor_systems.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_order_hotkeys.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_hud_v3_alerts.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/test_bottom_bar.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/bench_sim.tscn
Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/bench_big.tscn
```

- `test_gameplay.tscn` : ~9 jours in-game — stock, construction, agriculture, récolte,
  cuisine, chasse, raid naturel, sauvegarde/chargement.
- `test_raid.tscn` : raid forcé de 4 pillards — la colonie doit survivre et soigner
  ses blessés.
- `test_order_hotkeys.tscn` : lettres du panneau Ordres (A M R D C T B F X) actives uniquement panneau ouvert.
- `test_hud_v3_alerts.tscn` : colonne droite (résumé, ressources secondaires), alertes triées, barre des colons,
  libération de l'escouade, journal d'événements (dédoublonnage toast / historique, fondu) et flèches hors écran.
- `test_bottom_bar.tscn` : barre du bas (Architecte, onglets groupés, raccourcis), Architecte à droite de
  l'inspecteur, bandeau MODE.
- `test_items.tscn` : piles d'objets (qualité, péremption, sérialisation).
- `test_health.tscn` : corps détaillé (dégâts localisés, saignement, soins, mort).
- `test_save_migration.tscn` : migrations des anciennes sauvegardes (v2 → v7)
  puis aller-retour v6 complet (personnalité, relations, incendies, bills).
- `test_menu_saves.tscn` : menu système — sauvegardes nommées multi-emplacements,
  onglets, pause automatique à l'ouverture.
- `test_ranged.tscn` : combat à distance — ligne de vue, couverture, précision,
  munitions, tir sans se rapprocher.
- `test_draft.tscn` : mobilisation — ordres manuels, cerveau suspendu, besoins
  vitaux, reprise après démobilisation.
- `test_prisoner.tscn` : reddition, capture, nourrissage, recrutement, libération,
  sauvegarde de l'état de captivité.
- `test_social.tscn` : interactions sociales, opinions, amitié/rivalité/amour/
  mariage/rupture, deuil, sérialisation des relations.
- `test_traits.tscn` : passions (XP ×1.5/×2.25), effets de traits, seuils de
  crise, pyromanie avec incendie, vêtements qui s'usent, furie meurtrière.
- `test_schedule.tscn` : planning 24 h — sommeil forcé/réveil programmé, heures
  de loisir avec remontée de Joie.
- `test_ui.tscn` : onglet Planning, flammes de passion, sections
  Histoire/Social de l'inspection, loisir de bout en bout.
- `test_economy.tscn` : trésorerie, caravane (achat/vente, marge du
  marchand), quête de livraison, cadeau diplomatique, marchand orbital,
  aller-retour de la save v6.
- `test_research.tscn` : banc de recherche, progression du projet par un
  colon, déverrouillage des recettes/bâtiments/cultures, fertilisation,
  persistance.
- `test_bills.tscn` : bill « jusqu'à 3 repas » (arrêt au quota), bill en
  pause, recette verrouillée sans recherche, arc fabriqué avec qualité.
- `test_factions.tscn` : goodwill de départ, cadeaux, prix selon les
  relations, raid attribué aux pirates, renforts alliés au combat.
- `test_panels.tscn` : robustesse UI — chaque onglet et panneau (Recherche,
  Factions, Quêtes, Commerce, bills, inspection) s'ouvre sans erreur de
  script ; boutons actionnés ; quêtes/renforts persistés par la save v6.
- `test_weather.tscn` : saisons dérivées du jour, pluie (vitesse, température),
  brouillard (vision), pluie qui éteint un feu, foudre qui en allume un, transitions
  pondérées, aller-retour save v7 (biome + météo).
- `test_temperature.tscn` : courbe jour/nuit, hypothermie hivernale, feu de camp
  réchauffant, abri derrière les murs, isolation des vêtements, coup de chaleur en canicule,
  résorption au frais.
- `test_biomes.tscn` : désert (sable dominant, torride), toundra (glaciale, arbres
  rares), jungle (dense et fertile), tempéré équilibré, déterminisme par graine.
- `test_worldmap.tscn` : sites générés, caravane (départ, fouille de ruine, retour
  avec butin), quête de camp de bandits accomplie par l'assaut, avant-poste à
  rente, aller-retour save v7 avec colons embarqués.
- `test_power.tscn` : réseau électrique — composante productrice, lampe alimentée,
  blackout au câble coupé, accumulateur tampon puis vidé, éolienne selon la météo,
  porte automatique fluide ou lourde, court-circuit d'un câble exposé sous la
  pluie, aller-retour save v8 (charges/combustible restaurés tels quels).
- `test_fridge.tscn` : viande réfrigérée (péremption ×10 plus lente), viande à
  l'air libre avariée, zone réfrigérée effacée à la panne.
- `test_turret.tscn` : tourelle alimentée qui engage seule un pillard à portée,
  silence sans munitions ou hors de portée, tir dès le retour en portée.
- `test_animals.tscn` : apprivoisement, lait/laine/œufs, reproduction, prédation,
  chien de garde, enclos/clôtures, restrictions de zones, achat caravane, save v9.
- `test_raid_types.tscn` : sapeurs, tireurs d'élite, siège au mortier, pods de
  largage, vaisseau mécanoïde (faucheur/lancier), save v10.
- `test_infestation.tscn` : ruche, 3 espèces d'insectes, pillage, renforts,
  ancien danger, destruction de ruche.
- `test_prisoner_full.tscn` : rançon, vente caravane, exécution, recrutement, évasion.
- `test_wave9.tscn` : grippe, prothèse bionique, couture & tenues, sculpture & beauté,
  meubles qualifiables, serrures de portes, serres chauffées, save v12.
- `test_wave10.tscn` : complexe ancien multi-tuiles (verrouillé + coffre),
  sélection/draft multiple d'escouade (`Maj+Clic`), save v13.
- `test_wave11.tscn` : sol posé/bâti/démoli (+ coût de déplacement, cultures
  bloquées), saleté nettoyée par le métier Nettoyage, salles détectées
  (rôles, cloisonnement), besoins Confort/Extérieur/Espace & pensées
  (sans table, à l'étroit), save v14 + migration v13.
- `test_deepmining.tscn` : filons cachés & geysers générés, scanner qui révèle,
  foreuse qui extrait un minerai (job Forage profond), turbine productive
  seulement sur un geyser, moulin près de l'eau, pompe à humidité qui assèche,
  pont franchissable, coton récolté en tissu, save v15 + migration v14.
- `test_defense.tscn` : piège IED armé/déclenché/détruit (usage unique), pose
  adjacente refusée, fumée (zone, vision, expiration), mortier (portée 15–80,
  obus consommé, impact sans ligne de vue), ravitaillement des mortiers,
  éteigneur qui éteint un feu alimenté, console de comms (renforts avec délai,
  coût), save v16 (armé/obusiers/charges restaurés).
- `test_wave14.tscn` : conteurs (points de menace), 4 scénarios, drogues
  (tolérance, overdose, dépendance), peste contagieuse, immunité, 15
  événements, leçons, save v17 + migration v16.
- `test_armor.tscn` : canonisation des types de dégâts, plastron (tranchant vs
  contondant), pénétration d'armure, usure, ceinture bouclier (absorption +
  recharge + casse), jump pack (bond), smokepop (fumée), équipement
  automatique, dépose, recettes verrouillées par la recherche.
- `test_qol.tscn` : pile interdite (jobs haul/repas filtrés), porte interdite
  (pathfinding), démontage/réinstallation d'un meuble (qualité conservée),
  étagère (3 piles), salle d'hôpital (×1.5/×2), ventilation (relais thermique),
  save v18 aller-retour.
- `test_caravan2.tscn` : routes & landmarks, provisions (déduction, consommation
  journalière), embuscades (victoire/blessés), campement du 3ᵉ jour, cheval de
  bât (portage, lenteur, retour), deux caravanes simultanées, save v18.
- `test_audit_fixes.tscn` : non-régression des correctifs de la session 23 —
  répit de soin 12 h, faim sans nourriture, sommeil au lit, mobilisation qui
  interrompt, défense collective et reddition, piège EMP, objet porté
  sauvegardé, sélection purgée, `list_saves`, caches thermiques.
- `test_minor_ai.tscn` / `test_minor_systems.tscn` : non-régression des bugs
  mineurs (nettoyage, mobilisé qui tient son poste, jump pack, médicament
  réservé ; raids sans entrée, déterminisme de `new_game`, suppressions
  pendant le tick, quêtes orphelines, récupération du `.bak`).
- `bench_sim.tscn` / `bench_big.tscn` : bancs de performance (ms/tick) avec
  empreinte déterministe de l'état final, pour vérifier qu'une optimisation ne
  change rien (`bench_big` : 18 colons, ~2 500 bâtiments, raid). Le banc de
  rendu se lance fenêtré : `Godot_v4.7.2-stable_win64.exe --path . -- --bench-render`
  (ms/frame moyen et p95, draw calls ; options `--bench-pause`, `--bench-seconds=N`).
- `test_save_roundtrip.tscn` : aller-retour save → load → save identique,
  fichiers tronqués/vides/invalides refusés sans toucher la partie en cours,
  écriture atomique (échec d'écriture sans perte de l'ancienne sauvegarde).

## Architecture (GDScript, ~27 000 lignes)

```
scripts/
  autoload/   defs.gd (définitions : traits, backstories, crises, pensées, recettes, recherche, factions) · game.gd (état de partie, boucle de simulation, signaux, historique ; délègue aux sous-systèmes ci-dessous)
  world/      world.gd (état de la carte, sols/saleté/salles, filons profonds, geysers, ponts, incendies) · room.gd (salle : rôle + stats) · worldgen.gd (génération) · pathfinding.gd (A*)
  things/     plant.gd · building.gd (bills) · item_stack.gd (piles qualité/péremption)
  entities/   pawn.gd (colons : état, cerveau, déplacement, dispatch des jobs) + pawn/ (besoins, travail, construction, fabrication, crises mentales, équipement, combat, soins, identité) · health.gd (corps par membre) · hediff.gd (blessures/maladies)
              animal.gd · raider.gd (pillards : reddition, captivité, renforts alliés) · caravan.gd (caravanes marchandes) · visitor.gd (visiteurs/hospitalité)
              float_text.gd · tracer.gd (tracés de tir) · explosion.gd (flashes d'explosion)
  systems/    combat.gd (ligne de vue Bresenham, couverture, tirs typés sharp/blunt + AP, explosions) · social.gd (relations, interactions, mariages)
              research.gd (arbre, progression, déverrouillages) · factions.gd (goodwill, cadeaux, renforts) · quests.gd (générateur de quêtes)
              weather.gd (météo saisonnière, foudre, pluie) · world_map.gd (sites, caravanes du joueur, avant-postes, provisions, animaux de bât, embuscades, routes & landmarks)
              power.gd (réseau électrique : composantes, batteries, blackout, tourelles, court-circuit, turbine géothermique, moulin à eau)
              defense.gd (vague 13 : pièges IED, mortier/obusiers, éteigneur à mousse, console de comms, fumée)
              game_system.gd (contrat commun reset/tick) · climate.gd (températures, caches chaleur, maladies) · trade.gd (argent, caravanes, orbital)
              raid_director.gd (menace, raids, mécanoïdes, alliés) · squad.gd (mobilisation, prisonniers, bioniques) · ecology.gd (faune, plantes, feux, forage)
              selection.gd (sélection et escouade)
  jobs/       job_board.gd (façade : répartition par métier, lits/loisirs/piles/nourriture) + jobs_*.gd (noyau, requêtes, soins/prisonniers, combat/armes, plantes, animaux, fabrication/cuisine/recherche, construction/minage/forage, manutention)
  render/     texture_gen.gd (textures HD procédurales) · world_view.gd (shaders terrain/eau, vent, braises, lumières, aperçu élec) · camera_rig.gd
  ui/         hud.gd (coordinateur : état partagé, menus, signaux) + hud/ (style, barres, overlay, architecte, panneaux Travail/Planning/Animaux/Tenues/Recherche/Factions/Quêtes/Historique/Stats, commerce, inspecteurs, outils) · system_menu.gd (menu Sauvegardes/Commandes/Aide/Options) · world_map_panel.gd (carte du monde plein écran)
  util/       save_load.gd (v19, migrations v2→v18, emplacements nommés, écriture atomique, chargement validé)
  main.gd     (point d'entrée : entrées joueur, raccourcis, ordres de mobilisation, cycle jour/nuit)
```

Boucle de simulation : 60 ticks/s × multiplicateur de vitesse (x1/x2/x3),
1 jour in-game = 60 000 ticks (~16,7 min à x1, comme RimWorld).

## Pistes d'extension

### Vagues 0 à 16 terminées (save v19)

Écarts face au RimWorld Wiki pour le jeu de base (hors DLC), documentés
en décembre 2026, tous comblés. La **vague 16** a ajouté l'écran de démarrage
et le tutoriel guidé ; la **vague 15** l'armure fine (tranchant/contondant/AP,
ceintures bouclier/jump pack/fumigène), allow/forbid sur objets et portes,
meubles minifiables, étagères, salle d'hôpital (lit médical + moniteur),
ventilation et caravane avancée (provisions, embuscades, animaux de bât,
campement, routes & landmarks).

### Audit, correctifs, performance et architecture (sessions 23–26)

Un audit complet du code a corrigé une vingtaine de bugs (IA, combat,
sauvegarde, interface). La sauvegarde est désormais atomique et le chargement
transactionnel, couverts par `test_save_roundtrip` ; les correctifs sont
protégés par `test_audit_fixes`. La session 25 a corrigé les bugs de jeu
mineurs (`test_minor_ai`, `test_minor_systems`), indexé les bâtiments par
catégorie, allégé le rendu et découpé `hud.gd` et `game.gd` en modules
(`scripts/ui/hud/`, sous-systèmes `GameSystem`). La session 26 a doublé la
vitesse de la simulation sur une grosse colonie et celle du rendu, et découpé
`pawn.gd` et `job_board.gd` en modules. Ce qui reste est listé dans
[SUIVI.md](SUIVI.md#dette-technique-connue-issue-de-laudit-session-23).

### Au-delà

Fog de guerre temps réel, génération multi-cartes simultanées et contenu DLC
(idéologies, royauté, génétique, anomalies).
L'architecture (désignations, réservations, machine à états des pions,
recherche/bills, combat tactique d'escouade, réseau électrique, complexes anciens)
est prête pour les accueillir.
