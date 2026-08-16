# Modélisation paramétrique de l’appartement dans SketchUp

Ce dépôt reconstruit un appartement en duplex directement dans SketchUp avec son API Ruby.

Le modèle est généré sous forme de groupes SketchUp natifs : les murs restent éditables, les portes et fenêtres sont de vraies ouvertures et les familles d’éléments peuvent être affichées ou masquées grâce aux tags. L’ancienne chaîne Python → COLLADA a été retirée au profit de ce fichier Ruby unique.

## Démarrage rapide avec SketchUp 2017

1. Installer [SketchUp Make 2017 FR 64 bits](https://archive.org/download/sketchupmake2017/sketchupmake-2017-2-2555-90783-fr-x64.exe).
2. Ouvrir un nouveau document SketchUp.
3. Ouvrir **Fenêtre → Console Ruby**.
4. Charger le script.

Depuis ce dépôt placé dans WSL :

```ruby
load "//wsl.localhost/Ubuntu-22.04/home/benjamin/dev/sketchup/duplex.rb"
```

Depuis un dossier Windows :

```ruby
load "C:/chemin/vers/sketchup/duplex.rb"
```

Le script crée un groupe racine nommé `Duplex_Port`. Pour appliquer une modification du code, relancer simplement la même commande `load` : l’ancien groupe est remplacé par le nouveau modèle.

Ne pas placer de modifications manuelles à l’intérieur de `Duplex_Port` avant une régénération, car elles seraient supprimées avec l’ancienne version du groupe. Enregistrer le document en `.skp` lorsque le résultat doit être conservé.

## État du modèle

Le script construit actuellement :

- les dalles du rez-de-jardin et de l’étage, avec une vraie trémie ;
- le parquet bois clair du rez-de-jardin ;
- le parquet bois clair de l’étage, avec la même orientation ;
- le carrelage gris foncé effet pierre de la zone cuisine ;
- le carrelage de la salle de bain et de la pièce sous l’escalier ;
- les peintures intérieures blanches et le mur bleu Madura ;
- les murs périphériques des deux niveaux ;
- les trois baies du rez-de-jardin ;
- la colonne technique du rez-de-jardin ;
- la cuisine linéaire et son élément pleine hauteur ;
- le meuble haut au-dessus du plan de travail ;
- le placard à trois panneaux coulissants ;
- l’îlot central du rez-de-jardin ;
- les deux baies des chambres ;
- la porte d’entrée, la fenêtre de la salle de bains et la fenêtre centrale ;
- la salle de bains et sa porte ;
- la buanderie accessible depuis l’entrée ;
- le couloir et les deux portes des chambres ;
- la cloison séparative entre les chambres ;
- l’escalier de 16 marches ;
- le mur incliné, le garde-corps, le muret de trémie et la fermeture sous escalier avec porte.

La toiture est volontairement absente.

Ce modèle est un outil de conception personnel, pas un plan d’exécution. Les dimensions doivent être vérifiées sur place avant tout usage lié à des travaux.

## Dimensions principales

Toutes les dimensions sont écrites en mètres dans `duplex.rb`, puis converties en pouces, unité interne de SketchUp.

- emprise extérieure : `8,20 × 6,20 m` ;
- dalle : `27 cm` ;
- parquet : lattes de `9 × 70 cm`, orientées parallèlement au linéaire de cuisine ;
- carrelage cuisine : dalles de `60 × 60 cm`, gris foncé effet pierre ;
- peinture d’accent : Ripolin Bleu Madura `CH2 0655`, RVB `85, 116, 132` (`#557484`) ;
- murs et cloisons : `7 cm` ;
- hauteur libre sous dalle aux deux niveaux : `2,50 m` ;
- escalier : emprise nominale de `1 × 4 m`, 16 marches de `92,9 cm` de large avec un retrait de `1 mm` devant `W_UNDERSTAIR` ;
- portes des chambres : `0,80 × 2,15 m` ;
- porte d’entrée : `0,90 × 2,10 m` ;
- distance entre la marche haute et la porte d’entrée : `68 cm` ;
- ouverture sous escalier : `0,80 × 2,09 m`, à `147 cm` du mur est ;
- baies du mur nord au rez-de-jardin, depuis l’est : mur `50 cm`, baie `252 cm`, mur `65 cm`, baie `131 cm`, mur `94 cm`, baie `131 cm` ;
- colonne technique : largeur `50 cm`, profondeur `66 cm`, à `274 cm` du mur nord ;
- cuisine linéaire : plan de travail de `62 cm` de profondeur et `90 cm` de hauteur, terminé côté nord par un élément pleine hauteur de `68 cm` de large ;
- meuble haut : profondeur `37 cm`, bas à `160 cm` du sol, jusqu’au plafond ;
- placard sud : trois panneaux coulissants de `100 cm` sur deux rails, alignés avec la colonne technique ;
- îlot central : `295 × 96 × 89 cm`, à `79 cm` du mur nord et `89 cm` de la colonne technique ;
- intérieur de la buanderie : largeur `77,3 cm`, profondeur `116 cm` ;
- porte de la buanderie : `0,73 × 2,10 m`.

Les coordonnées suivent la convention `(x, y, z)`, avec `z` vertical.

## Tags et retours sur le modèle

Chaque élément est placé dans un groupe nommé et reçoit un tag correspondant à sa catégorie. Pour communiquer un retour précis, indiquer idéalement le nom du groupe et son tag, par exemple :

```text
W_EXT_S_UP / WALL_EXT : déplacer la fenêtre centrale de 10 cm vers l’est
W_CORRIDOR / WALL_INT : élargir la porte de la chambre 1
W_PONY_RAIL / WALL_INT : réduire la hauteur à 90 cm
```

| Tag | Contenu |
| --- | --- |
| `SLAB` | Dalles et trémie |
| `WALL_EXT` | Murs extérieurs et leurs ouvertures |
| `WALL_INT` | Couloir et éléments autour de l’escalier |
| `STAIR` | Marches de l’escalier |
| `SDB_WALL` | Murs de la salle de bains |
| `LAUNDRY_WALL` | Cloisons de la buanderie |
| `TECHNICAL` | Colonne technique du rez-de-jardin |
| `KITCHEN` | Cuisine linéaire, meubles hauts et îlot central |
| `CLOSET` | Panneaux coulissants du placard sud |
| `WALL_DIV` | Séparation entre les chambres |

Les principaux groupes sont visibles dans la Structure de SketchUp :

```text
Duplex_Port
├── SLAB_RDJ, SLAB_UP
├── W_EXT_*_RDJ, W_EXT_*_UP
├── STAIR_STEP_01 … STAIR_STEP_16
├── W_GUARDRAIL, W_PONY_RAIL
├── W_UNDERSTAIR, W_CORRIDOR
├── W_SDB_E, W_SDB_N
├── W_LAUNDRY_S, W_LAUNDRY_W
├── TECH_COLUMN_RDJ
├── KITCHEN_COUNTER_RDJ, KITCHEN_TALL_UNIT_RDJ, KITCHEN_WALL_UNIT_RDJ
├── KITCHEN_ISLAND_RDJ
├── CLOSET_PANEL_1_RDJ … CLOSET_PANEL_3_RDJ
└── W_DIV_CH
```

## Organisation du script

Le code est isolé dans le module `ApartmentDuplex` pour ne pas ajouter de méthodes globales à SketchUp.

Les cloisons de l’étage sont raccordées face contre face : leurs volumes ne se superposent pas dans les angles et les jonctions en T.

La texture `textures/light-oak-parquet.png` est appliquée directement à la face supérieure de `SLAB_RDJ`. Elle est calibrée sur une tuile physique de `252 × 280 cm`, composée d’un motif assemblé en miroir sur deux colonnes et deux rangées. Cela correspond à vingt-huit largeurs de latte et quatre longueurs, tout en conservant des lattes de `9 × 70 cm`. Son axe long est aligné avec la cuisine et le mur ouest.

La zone cuisine est découpée dans cette même face, sans ajouter de surépaisseur, puis reçoit la texture `textures/dark-gray-granite-tile.png`. Son aspect pierre gris chaud, nuagé et légèrement brossé s’inspire de la photo de référence `IMG_6586.jpeg`. Elle s’étend de la face intérieure du mur ouest au bord est de l’îlot, et du bord sud du plan de travail à la face intérieure du mur nord. Le matériau est calibré sur des dalles de `60 × 60 cm` ; les dalles incomplètes sont naturellement coupées aux limites de la zone.

Le même parquet couvre l’étage, dans la même orientation. La salle de bain et la pièce sous l’escalier, prolongée jusqu’au mur est, utilisent le même carrelage effet pierre de `60 × 60 cm`. Toutes ces zones sont découpées directement dans les faces supérieures des dalles.

Les faces des murs tournées vers l’intérieur sont peintes en blanc cassé. La face intérieure de `W_EXT_E_RDJ` fait exception avec le Ripolin Bleu Madura `CH2 0655`, représenté par sa valeur écran officielle `#557484`. Les murs extérieurs utilisent un matériau recto-verso : ils sont opaques lorsqu’ils sont regardés depuis le logement et transparents depuis l’extérieur. Les arêtes SketchUp peuvent rester visibles malgré la transparence des faces.

Pour voir les revêtements dans SketchUp, utiliser le style de face **Ombré avec textures**. Les ombres, une vue en perspective et une lumière douce améliorent nettement la lecture du volume. SketchUp 2017 utilise ici des textures couleur classiques ; un rendu avec relief et réflexion nécessiterait un moteur de rendu externe.

Les primitives principales sont :

- `add_box` pour les volumes rectangulaires ;
- `add_wall_with_openings` pour créer un mur complet avec plusieurs portes ou fenêtres ;
- `add_slab_with_rect_hole` pour la dalle haute et sa trémie ;
- `add_profile_prism_x` pour les éléments inclinés de l’escalier.

`add_wall_with_openings` dessine les contours des ouvertures avant d’extruder le mur. Une façade reste donc un groupe unique, au lieu d’être décomposée en linteaux, allèges et segments latéraux.

La génération est exécutée dans une opération SketchUp unique. Si une erreur survient, l’opération est annulée afin de ne pas laisser un modèle partiellement reconstruit.

## Modifier le modèle

Les dimensions générales sont regroupées au début du module :

```ruby
W = 8.2
D = 6.2
SLAB = 0.27
H = 2.5 + 2 * SLAB
EXT = 0.07
```

Les dimensions propres aux pièces, ouvertures et escaliers se trouvent au début de la méthode `ApartmentDuplex.build`. Les tableaux `south_openings`, `north_openings`, `ground_bays` et `corridor_openings` décrivent les percements des murs.

Après chaque modification, enregistrer le fichier puis relancer `load` dans la console Ruby.

## Compatibilité

Le script cible SketchUp 2017, qui embarque Ruby 2.2.4. Il évite les syntaxes Ruby plus récentes et n’utilise aucune dépendance externe.

Une vérification syntaxique peut être lancée hors de SketchUp avec :

```bash
ruby -c duplex.rb
```

La géométrie doit néanmoins être testée dans SketchUp, car son API Ruby n’est disponible que dans l’application.

## Mobilier

Le dossier `warehouse/` contient quelques composants SketchUp destinés à l’aménagement : ventilateurs, écran de projection et buffet. Ils ne sont pas insérés automatiquement dans la reconstruction paramétrique.

## Licence

Aucune licence n’est définie pour le moment.
