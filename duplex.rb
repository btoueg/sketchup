# load "/Users/ben/dev/sketchup/duplex.rb"

# --------- Helpers / Units ----------
MODEL = Sketchup.active_model
ENT   = MODEL.active_entities
LAYERS = MODEL.layers

# Meters -> Inches (SketchUp interne)
MI = 39.37007874015748
def m(v) v * MI end

# --- Helpers additionnels (à placer avec tes helpers existants) ---
def pt(x,y,z) Geom::Point3d.new(m(x), m(y), m(z)) end

# Crée un mur vertical situé sur le plan X = x_plane, allant de y0..y1 et z0..z0+height,
# avec une ouverture de porte centrée à door_y_center (largeur door_w, hauteur door_h),
# extrudé d'une épaisseur 'thickness' vers +X (un seul groupe).
def add_wall_with_rect_door(parent, eid, cat, x_plane, y0, y1, z0, height,
    door_y_center, door_w, door_h, thickness, colors)
g = parent.entities.add_group
g.name = eid
g.set_attribute("meta","id",  eid)
g.set_attribute("meta","cat", cat)

layer = ensure_tag(cat)
g.layer = layer
rgba = colors[cat] || [255,255,255,255]
mat = MODEL.materials["#{cat}_#{rgba.join('_')}"] || MODEL.materials.add("#{cat}_#{rgba.join('_')}")
mat.color = Sketchup::Color.new(*rgba)
g.material = mat

ents = g.entities

# 1) Grande face (plan YZ @ X = x_plane)
o0, o1, o2, o3 = pt(x_plane, y0, z0), pt(x_plane, y1, z0), pt(x_plane, y1, z0+height), pt(x_plane, y0, z0+height)
outer = ents.add_face(o0,o1,o2,o3)
outer.reverse! if outer && outer.normal.x < 0

# 2) Boucle intérieure = ouverture de porte
dy0 = door_y_center - door_w/2.0
dy1 = door_y_center + door_w/2.0
dz0 = z0
dz1 = z0 + door_h
# clamp de sécurité
dy0 = [[dy0, y0].max, y1].min
dy1 = [[dy1, y0].max, y1].min
dz1 = [dz1, z0+height].min

if (dy1 - dy0) > 0 && (dz1 - dz0) > 0
inner = ents.add_face(
pt(x_plane, dy0, dz0),
pt(x_plane, dy1, dz0),
pt(x_plane, dy1, dz1),
pt(x_plane, dy0, dz1)
)
inner.erase! if inner # laisse seulement la boucle interne (trou)
end

# 3) IMPORTANT : retrouver la "vraie" grande face (l’ancienne peut avoir été recréée/supprimée)
face = ents.grep(Sketchup::Face)
.select { |f| (f.normal.x.abs > 0.99) }          # plan ~YZ
.max_by { |f| f.area }                           # la plus grande
return g unless face && face.valid?

face.reverse! if face.normal.x < 0 # normal vers +X
face.pushpull(m(thickness))        # extrusion
g
end

def add_slab_with_rect_hole(parent, eid, cat, x,y,z, w,d, hole_x, hole_y, hole_w, hole_d, thickness, colors)
    g = parent.entities.add_group
    g.name = eid
    g.set_attribute("meta","id",  eid)
    g.set_attribute("meta","cat", cat)

    # Tag + matière
    layer = ensure_tag(cat)
    g.layer = layer
    rgba = colors[cat] || [255,255,255,255]
    mat = MODEL.materials["#{cat}_#{rgba.join('_')}"] || MODEL.materials.add("#{cat}_#{rgba.join('_')}")
    mat.color = Sketchup::Color.new(*rgba)
    g.material = mat

    ents = g.entities

    # Face extérieure (w x d) posée au niveau z
    o0, o1, o2, o3 = pt(x,y,z), pt(x+w,y,z), pt(x+w,y+d,z), pt(x,y+d,z)
    face = ents.add_face(o0,o1,o2,o3)
    face.reverse! if face && face.normal.z < 0

    # Face intérieure = contour de trémie (sera effacée pour créer la "inner loop")
    i0, i1 = pt(hole_x, hole_y, z), pt(hole_x + hole_w, hole_y, z)
    i2, i3 = pt(hole_x + hole_w, hole_y + hole_d, z), pt(hole_x, hole_y + hole_d, z)
    inner = ents.add_face(i0,i1,i2,i3)

    # Efface la face intérieure (on garde les arêtes => boucle interne)
    inner.erase! if inner

    # Extrusion de la dalle (unique solide avec trou)
    face.pushpull(m(thickness)) if face

    g
end
    

# Petit utilitaire: add rectangle @ (x,y,z) -> pushpull dz
def add_box(entities, x,y,z, dx,dy,dz)
  p0 = Geom::Point3d.new(m(x),       m(y),       m(z))
  p1 = Geom::Point3d.new(m(x+dx),    m(y),       m(z))
  p2 = Geom::Point3d.new(m(x+dx),    m(y+dy),    m(z))
  p3 = Geom::Point3d.new(m(x),       m(y+dy),    m(z))
  face = entities.add_face(p0, p1, p2, p3)
  face.reverse! if face.normal.z < 0
  face.pushpull(m(dz))  # vers +Z
  face.all_connected
end

def ensure_tag(name)
  LAYERS[name] || LAYERS.add(name)
end

def colorize!(group, rgba)
  mat = MODEL.materials[rgba.join(",")] || MODEL.materials.add(rgba.join(","))
  mat.color = Sketchup::Color.new(*rgba) # [r,g,b,a]
  group.material = mat
  group.layer = ensure_tag(group.get_attribute("meta","cat","UNTAGGED"))
end

# --------- Config (reprend la logique Python) ----------
W, D, SLAB = 8.2, 6.2, 0.27     # mètres (H relevé de +0.30 m dans ton commentaire)
H = 2.5 + 2 * SLAB
EXT = 0.07                      # épaisseur murs extérieurs

# Escalier / couloir
stairs_w, stairs_L, steps = 1.0, 4.0, 16
stairs_y = EXT
stairs_x = EXT + 2.0
step_h = (H - SLAB) / steps
step_d = stairs_L / steps

# Couloir (après +14.5 cm vers le nord)
corridor_y_bottom = stairs_y + stairs_w   # 1.15
corridor_y_top    = 2.1
corridor_center_y = (corridor_y_bottom + corridor_y_top) / 2.0
# --- Portes SDB (centrée sur le couloir)
sdb_door_w, sdb_door_h = 0.80, 2.10
sdb_door_center_y = corridor_center_y
# SDB (sud-ouest) — non utilisée dans ce portage, gardé pour cohérence
bath_x0, bath_x1 = EXT, stairs_x
bath_y0, bath_y1 = 0.0, 4.0

# Séparatif chambres — non utilisé ici
x_ch_div = 4.22 + EXT

# --------- Build model ----------
MODEL.start_operation("Build Duplex (portage)", true)

# Nettoyage ancien groupe si relance
old = ENT.grep(Sketchup::Group).find { |g| g.name == "Duplex_Port" }
old.erase! if old

root = ENT.add_group
root.name = "Duplex_Port"

# LAYERS/couleurs par catégorie
ensure_tag("SLAB")
ensure_tag("WALL_EXT")
ensure_tag("STAIR")
ensure_tag("SDB_WALL")
ensure_tag("WALL_DIV")

COLORS = {
  "SLAB"     => [200,200,200,255],
  "WALL_EXT" => [230,220,200,255],
  "STAIR"    => [160,160,160,255],
}
COLORS["SDB_WALL"] ||= [210, 210, 240, 255]
COLORS["WALL_DIV"] ||= [200, 220, 250, 255]

def make_box(parent, eid, cat, x,y,z, dx,dy,dz, colors)
  g = parent.entities.add_group
  g.entities # ensure
  add_box(g.entities, x,y,z, dx,dy,dz)
  g.set_attribute("meta","id",  eid)
  g.set_attribute("meta","cat", cat)
  g.name = eid
  rgba = colors[cat] || [255,255,255,255]
  # Applique tag & matière
  layer = ensure_tag(cat)
  g.layer = layer
  mat = MODEL.materials["#{cat}_#{rgba.join('_')}"] || MODEL.materials.add("#{cat}_#{rgba.join('_')}")
  mat.color = Sketchup::Color.new(*rgba)
  g.material = mat
  g
end

elements = []

# --- Dalles ---
# Dalle RdJ
elements << make_box(root, "SLAB_RDJ","SLAB", 0,0,0, W,D,SLAB, COLORS)

# --- Dalle Étage (UN SEUL GROUPE avec trémie) ---
z_dalle = H - SLAB
tre_x0, tre_y0 = stairs_x, stairs_y
tre_dx, tre_dy = stairs_L, stairs_w

elements << add_slab_with_rect_hole(
  root,
  "SLAB_UP", "SLAB",
  0, 0, z_dalle,          # origine de la dalle
  W, D,                   # dimensions totales de la dalle
  tre_x0, tre_y0,         # origine de la trémie
  tre_dx, tre_dy,         # dimensions de la trémie
  SLAB,                   # épaisseur de dalle
  COLORS
)


# --- Murs périmètre RdJ ---
z0 = SLAB
elements << make_box(root, "W_EXT_S_RDJ","WALL_EXT", 0,0,z0,      W,EXT, H-SLAB, COLORS)
elements << make_box(root, "W_EXT_N_RDJ","WALL_EXT", 0,D-EXT,z0,  W,EXT, H-SLAB, COLORS)
elements << make_box(root, "W_EXT_W_RDJ","WALL_EXT", 0,0,z0,      EXT,D, H-SLAB, COLORS)
elements << make_box(root, "W_EXT_E_RDJ","WALL_EXT", W-EXT,0,z0,  EXT,D, H-SLAB, COLORS)

# --- Escalier (16 marches) ---
(0...steps).each do |i|
  elements << make_box(
    root,
    "STAIR_STEP_%02d" % (i+1),
    "STAIR",
    stairs_x + i*step_d, stairs_y, z0 + i*step_h,
    step_d, stairs_w, step_h,
    COLORS
  )
end

# --- Murs périmètre Étage ---
z1 = H
upper_clear = H - 2*SLAB  # hauteur claire équivalente RdJ
elements << make_box(root, "W_EXT_S_UP","WALL_EXT", 0,0,z1,      W,EXT, upper_clear, COLORS)
elements << make_box(root, "W_EXT_N_UP","WALL_EXT", 0,D-EXT,z1,  W,EXT, upper_clear, COLORS)
elements << make_box(root, "W_EXT_W_UP","WALL_EXT", 0,0,z1,      EXT,D, upper_clear, COLORS)
elements << make_box(root, "W_EXT_E_UP","WALL_EXT", W-EXT,0,z1,  EXT,D, upper_clear, COLORS)

# --- SDB : Mur Est en un seul groupe avec ouverture de porte centrée ---
elements << add_wall_with_rect_door(
  root,
  "W_SDB_E", "SDB_WALL",
  bath_x1,           # X = plan du mur Est de la SDB
  bath_y0, bath_y1,  # extents en Y (bas/haut SDB)
  z1, upper_clear,   # base Z et hauteur utile
  sdb_door_center_y, sdb_door_w, sdb_door_h,  # porte
  EXT,               # épaisseur mur
  COLORS
)

# --- SDB : Mur Nord plein (boîte simple)
elements << make_box(
  root,
  "W_SDB_N", "SDB_WALL",
  bath_x0, bath_y1 - EXT, z1,
  (bath_x1 - bath_x0), EXT, upper_clear, COLORS
)

# --- Cloison séparative chambres (7 cm) depuis le couloir vers le nord
room_depth_north = (D - EXT) - corridor_y_top
if room_depth_north > 0
  elements << make_box(
    root,
    "W_DIV_CH","WALL_DIV",
    x_ch_div, corridor_y_top, z1,
    EXT, room_depth_north, upper_clear, COLORS
  )
end


# Optionnel: recule visuellement les edges internes (clean)
root.explode if false  # mets à true si tu préfères tout fusionner (attention, destructif)

MODEL.commit_operation

UI.messagebox("Duplex construit : #{elements.size} éléments (#{root.entities.grep(Sketchup::Group).size} groupes).")
