# Modélisation paramétrique de l’appartement dans SketchUp

Ce dépôt contient les premières expérimentations pour reconstruire en 3D un appartement en duplex à partir de dimensions codées.

Le projet a suivi deux approches :

1. générer le bâtiment en Python au format COLLADA (`.dae`), puis l’importer dans SketchUp 2017 ;
2. construire directement la géométrie dans SketchUp avec son API Ruby.

La seconde approche est désormais la direction privilégiée : elle évite l’étape d’import et permet de créer directement des groupes, des matières et des tags SketchUp. Le portage Ruby reste toutefois partiel ; `main.py` est encore la description la plus complète du modèle.

## Générer le modèle dans Sketchup avec Ruby

Télécharger SketchUp Make 2017 FR 64 bits ici : https://archive.org/download/sketchupmake2017/sketchupmake-2017-2-2555-90783-fr-x64.exe

Ouvre un nouveau document SketchUp.

Ouvre Fenêtre → Console Ruby.

Dans la console, charge le script avec son chemin absolu.:

load "//wsl.localhost/Ubuntu-22.04/home/benjamin/dev/sketchup/duplex.rb"

## État du modèle

Les dimensions sont exprimées en mètres dans les sources :

- emprise extérieure : `8,20 × 6,20 m` ;
- dalle : `27 cm` ;
- cloisons et murs modélisés : `7 cm` ;
- deux niveaux, rez-de-jardin et étage ;
- escalier droit de `1 × 4 m`, composé de 16 marches ;
- salle de bains, couloir et séparation des chambres à l’étage ;
- ouvertures, garde-corps et mur sous escalier dans la version Python complète.

Ce modèle est un outil de conception personnel, pas un plan d’exécution. Les dimensions doivent être vérifiées sur place avant tout usage lié à des travaux.

## Contenu du dépôt

| Fichier | Rôle |
| --- | --- |
| `duplex.rb` | Portage actuel vers l’API Ruby de SketchUp. Construit le modèle directement dans le document actif. |
| `main.py` | Générateur Python le plus complet. Produit un fichier COLLADA horodaté. |
| `main_simple.py` | Variante/snapshot simplifié dans lequel plusieurs ouvertures et cloisons sont désactivées. |
| `duplex_ruby.txt` | Version antérieure du portage Ruby, conservée comme archive de travail. |
| `duplex_20250827_124553.dae` | Exemple de fichier généré et importable dans SketchUp. |
| `warehouse/` | Composants SketchUp récupérés pour l’aménagement : ventilateurs, écran de projection, buffet, etc. |

## Approche Ruby — direction actuelle

Le script Ruby utilise l’API embarquée dans SketchUp. Il ne peut donc pas être exécuté avec la commande `ruby` dans un terminal.

### Exécution dans SketchUp

1. Ouvrir un document vide, ou une copie du modèle de travail.
2. Ouvrir **Fenêtre → Console Ruby**.
3. Charger le script avec un chemin absolu :

   ```ruby
   load "C:/chemin/vers/sketchup/duplex.rb"
   ```

   Sur macOS :

   ```ruby
   load "/chemin/vers/sketchup/duplex.rb"
   ```

4. Enregistrer ensuite le document au format `.skp`.

Le script crée un groupe racine nommé `Duplex_Port`. Chaque élément est placé dans un sous-groupe nommé, avec une matière et un tag correspondant à sa catégorie (`SLAB`, `WALL_EXT`, `STAIR`, `SDB_WALL` ou `WALL_DIV`).

Une nouvelle exécution supprime puis reconstruit uniquement l’ancien groupe `Duplex_Port`. Éviter de placer des modifications manuelles à l’intérieur de ce groupe : elles seraient perdues au prochain chargement du script.

### Compatibilité SketchUp 2017

SketchUp 2017 embarque Ruby 2.2.4. Le script évite notamment l’opérateur de navigation sûre `&.`, arrivé avec Ruby 2.3, afin de rester compatible avec cette version.

Références : [notes de version de l’API SketchUp](https://ruby.sketchup.com/file.ReleaseNotes.html) et [présentation de la console Ruby](https://help.sketchup.com/en/sketchup/developing-tools-sketchup-ruby-api-and-console).

### Limites actuelles du portage

`duplex.rb` construit actuellement :

- les deux dalles, avec une trémie unique dans la dalle haute ;
- les murs périphériques des deux niveaux ;
- les 16 marches de l’escalier ;
- deux murs de la salle de bains, dont un avec ouverture de porte ;
- la cloison entre les chambres.

Il ne reprend pas encore toute la géométrie de `main.py`, notamment les baies et fenêtres, les portes des chambres et de l’entrée, le mur et le garde-corps de l’escalier, ainsi que la fermeture sous escalier.

## Approche Python — génération COLLADA

Cette approche reste utile pour reconstruire la version la plus complète du modèle ou comparer le résultat du portage Ruby.

### Prérequis

- Python 3.6 ou plus récent ;
- aucune dépendance externe : seule la bibliothèque standard est utilisée.

### Génération

Depuis la racine du dépôt :

```bash
python3 main.py
```

Le script écrit dans le dossier courant un fichier du type :

```text
duplex_YYYYMMDD_HHMMSS.dae
```

Le fichier déclare le mètre comme unité et l’axe vertical `Z_UP`. Il peut ensuite être ouvert dans SketchUp 2017 avec **Fichier → Importer**, en choisissant le format COLLADA (`.dae`). Après contrôle des dimensions, enregistrer le document au format SketchUp.

Le générateur a été vérifié avec Python 3 : il produit actuellement 64 éléments géométriques et six matières.

## Modifier les dimensions

Les paramètres principaux se trouvent au début de `main.py` et de `duplex.rb` :

```text
W, D, SLAB       largeur, profondeur et épaisseur des dalles
H                hauteur de référence entre niveaux
EXT              épaisseur des murs
stairs_*         position et dimensions de l’escalier
corridor_*       limites du couloir
bath_*           emprise de la salle de bains
x_ch_div         position de la séparation des chambres
door_*           dimensions et positions des portes
```

Les coordonnées suivent la convention `(x, y, z)`, avec `z` vertical. Le code Python travaille directement en mètres. Le code Ruby conserve les paramètres en mètres puis les convertit en pouces, unité interne de SketchUp, grâce à la fonction `m`.

## Suite envisagée

- tester l’ensemble de `duplex.rb` dans SketchUp 2017 ;
- terminer la parité fonctionnelle avec `main.py` ;
- regrouper toutes les dimensions dans une configuration plus lisible ;
- ajouter les composants de `warehouse/` sans les intégrer à la reconstruction paramétrique ;
- ajouter une vue de référence et quelques contrôles automatiques de dimensions ;
- supprimer ou archiver les snapshots devenus inutiles une fois le portage stabilisé.

## Licence

Aucune licence n’est définie pour le moment.
