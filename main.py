#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# Usage:
#   python main.py
# Outputs:
#   - dae file

"""
Contexte :
Ce script génère un fichier DAE (COLLADA) représentant le plan d'un appartement.
L'objectif est de pouvoir importer ce modèle dans SketchUp pour travailler sur
la conception et l'aménagement.

Historique :
Ce fichier est une version simplifiée et consolidée après plusieurs itérations.
Les premières expérimentations (portant sur des méthodes plus complexes pour
générer les portes ou les murs) ont été écartées pour ne conserver que la version
optimisée et plus lisible.

But :
Faciliter l'import dans SketchUp, itérer rapidement sur le plan de l'appartement,
et permettre d'éventuelles évolutions (ajout de mobilier, textures, etc.).
"""

from pathlib import Path
import json
from typing import List, Tuple

# ---------------- Config ----------------
W, D, SLAB = 8.2, 6.2, 0.27       # meters (H raised by +0.30 m)
H = 2.5 + 2 * SLAB
EXT = 0.07                                # wall thickness

# Stairs / corridor
stairs_w, stairs_L, steps = 1.0, 4.0, 16
stairs_y = EXT
stairs_x = EXT + 2.0                      # 2.15
step_h = (H - SLAB) / steps
step_d = stairs_L / steps

# Corridor (after +14.5 cm north move)
corridor_y_bottom = stairs_y + stairs_w   # 1.15
corridor_y_top    = 2.1                 # new corridor north wall (where bedroom doors are)
corridor_center_y = (corridor_y_bottom + corridor_y_top) / 2.0

# Bathroom (south-west)
bath_x0, bath_x1 = EXT, stairs_x          # [0.15 .. 2.15]
bath_y0, bath_y1 = 0.0, 4.0

# Bedrooms divider (shifted ~3 cm west to avoid visual overlap at south junction)
x_ch_div = 4.22 + EXT

# Doors
door_w, door_h = 0.80, 2.15
door_ch2_center_x = x_ch_div - 0.01 - door_w/2.0  # 5 cm west of divider
door_ch1_center_x = x_ch_div + 0.08 + door_w/2.0  # 5 cm east of divider
sdb_door_center_y = corridor_center_y             # centered on corridor
sdb_door_w, sdb_door_h = 0.80, 2.10

# Entrance (south) door position: 50 cm from east wall
entrance_offset_from_east = 0.50
entrance_door_w, entrance_door_h = 0.90, 2.10

# RDJ under-stair closing wall
understair_y = stairs_y + stairs_w        # 1.15

# Label / material colors (r,g,b in 0..1)
COLORS = {
    "WALL_EXT": (0.75, 0.75, 0.75),
    "WALL_INT": (0.82, 0.82, 0.82),
    "WALL_DIV": (0.95, 0.85, 0.20),
    "SDB_WALL": (0.80, 0.50, 0.80),
    "SLAB":     (0.70, 0.70, 0.70),
    "STAIR":    (0.65, 0.65, 0.65),
}

# ---------------- Element helpers ----------------
class Element:
    def __init__(self, eid: str, cat: str, bbox: Tuple[float,float,float,float,float,float]):
        self.id = eid
        self.cat = cat
        self.bbox = bbox  # (x,y,z,dx,dy,dz)
        self.positions: List[Tuple[float,float,float]] = []
        self.triangles: List[Tuple[int,int,int]] = []

def add_box_geom(el: Element, x,y,z, dx,dy,dz):
    i = len(el.positions)
    verts = [
        (x,     y,     z),
        (x+dx,  y,     z),
        (x+dx,  y+dy,  z),
        (x,     y+dy,  z),
        (x,     y,     z+dz),
        (x+dx,  y,     z+dz),
        (x+dx,  y+dy,  z+dz),
        (x,     y+dy,  z+dz),
    ]
    el.positions.extend(verts)
    faces = [
        (0,1,2),(0,2,3),  # bottom
        (4,5,6),(4,6,7),  # top
        (0,1,5),(0,5,4),  # south
        (1,2,6),(1,6,5),  # east
        (2,3,7),(2,7,6),  # north
        (3,0,4),(3,4,7),  # west
    ]
    el.triangles.extend([(i+a, i+b, i+c) for (a,b,c) in faces])

def add_sloped_band_geom(el: Element, x, y, dx, dy, z_start_bottom, z_end_bottom, band_height):
    """Create a prism whose top and bottom faces are parallel and sloped along X.
    The bottom edge heights vary linearly from z_start_bottom to z_end_bottom.
    band_height defines the constant thickness between bottom and top faces.
    """
    i = len(el.positions)
    # Bottom edge heights vary linearly along x
    # Four bottom vertices (x side)
    verts = [
        (x,       y,        z_start_bottom),
        (x+dx,    y,        z_end_bottom),
        (x+dx,    y+dy,     z_end_bottom),
        (x,       y+dy,     z_start_bottom),
        # Top edge heights are bottom + band_height
        (x,       y,        z_start_bottom + band_height),
        (x+dx,    y,        z_end_bottom   + band_height),
        (x+dx,    y+dy,     z_end_bottom   + band_height),
        (x,       y+dy,     z_start_bottom + band_height),
    ]
    el.positions.extend(verts)
    faces = [
        # bottom face (as two triangles)
        (0,1,2),(0,2,3),
        # top face
        (4,5,6),(4,6,7),
        # south face
        (0,1,5),(0,5,4),
        # east face
        (1,2,6),(1,6,5),
        # north face
        (2,3,7),(2,7,6),
        # west face
        (3,0,4),(3,4,7),
    ]
    el.triangles.extend([(i+a, i+b, i+c) for (a,b,c) in faces])

def make_sloped_band(eid, cat, x, y, dx, dy, z_start_bottom, z_end_bottom, band_height, elements: List[Element]):
    """High-level helper for a sloped-thickness band (e.g., guardrail)."""
    el = Element(eid, cat, (x, y, z_start_bottom, dx, dy, band_height))
    add_sloped_band_geom(el, x, y, dx, dy, z_start_bottom, z_end_bottom, band_height)
    elements.append(el)

def add_sloped_top_wall_geom(el: Element, x, y, dx, dy, z_bottom, z_top_start, z_top_end):
    """Create a wall volume from a flat bottom (z_bottom) to a top face
    that slopes linearly along X from z_top_start to z_top_end."""
    i = len(el.positions)
    verts = [
        # bottom rectangle (flat at z_bottom)
        (x,       y,    z_bottom),
        (x+dx,    y,    z_bottom),
        (x+dx,    y+dy, z_bottom),
        (x,       y+dy, z_bottom),
        # top rectangle (sloped from z_top_start to z_top_end)
        (x,       y,    z_top_start),
        (x+dx,    y,    z_top_end),
        (x+dx,    y+dy, z_top_end),
        (x,       y+dy, z_top_start),
    ]
    el.positions.extend(verts)
    faces = [
        (0,1,2),(0,2,3),  # bottom
        (4,5,6),(4,6,7),  # top
        (0,1,5),(0,5,4),  # south
        (1,2,6),(1,6,5),  # east
        (2,3,7),(2,7,6),  # north
        (3,0,4),(3,4,7),  # west
    ]
    el.triangles.extend([(i+a, i+b, i+c) for (a,b,c) in faces])

def make_sloped_wall(eid, cat, x, y, dx, dy, z_bottom, z_top_start, z_top_end, elements: List[Element]):
    """High-level helper for a sloped-top wall rising from the floor."""
    el = Element(eid, cat, (x, y, z_bottom, dx, dy, max(z_top_start, z_top_end) - z_bottom))
    add_sloped_top_wall_geom(el, x, y, dx, dy, z_bottom, z_top_start, z_top_end)
    elements.append(el)

def make_box(eid, cat, x,y,z, dx,dy,dz, elements: List[Element]):
    el = Element(eid, cat, (x,y,z,dx,dy,dz))
    add_box_geom(el, x,y,z, dx,dy,dz)
    elements.append(el)

# ---------------- Model ----------------
def build_model():
    elements: List[Element] = []

    # --- Slabs ---
    make_box("SLAB_RDJ","SLAB", 0,0,0, W,D,SLAB, elements)
    z_dalle = H - SLAB
    tre_x0, tre_y0 = stairs_x, stairs_y
    tre_dx, tre_dy = stairs_L, stairs_w

    # Upper slab parts around the stair opening
    if tre_y0 > 0:
        make_box("SLAB_UP_S","SLAB", 0,0,z_dalle, W, tre_y0, SLAB, elements)
    if tre_y0 + tre_dy < D:
        make_box("SLAB_UP_N","SLAB", 0, tre_y0+tre_dy, z_dalle, W, D-(tre_y0+tre_dy), SLAB, elements)
    if tre_x0 > 0:
        make_box("SLAB_UP_W","SLAB", 0, tre_y0, z_dalle, tre_x0, tre_dy, SLAB, elements)
    if tre_x0 + tre_dx < W:
        make_box("SLAB_UP_E","SLAB", tre_x0+tre_dx, tre_y0, z_dalle, W-(tre_x0+tre_dx), tre_dy, SLAB, elements)

    # --- RDJ perimeter ---
    z0 = SLAB
    make_box("W_EXT_S_RDJ","WALL_EXT", 0,0,z0, W,EXT,H-SLAB, elements)
    # North wall will be created with openings in the bays section below
    make_box("W_EXT_W_RDJ","WALL_EXT", 0,0,z0, EXT,D,H-SLAB, elements)
    make_box("W_EXT_E_RDJ","WALL_EXT", W-EXT,0,z0, EXT,D,H-SLAB, elements)

    # --- RDJ bays (openings: jambs+lintels only) ---
    bay_width = 2.4
    gap = (W - 3*bay_width) / 4.0
    bay_h_clear = 2.10
    
    # Create openings in north wall using same logic as upstairs doors
    bay_centers_x = [gap + i*(bay_width + gap) + bay_width/2 for i in range(3)]
    
    # North wall segments and lintels
    seg_idx = 1
    lin_idx = 1
    opens = [(max(EXT, cx - bay_width/2), min(W-EXT, cx + bay_width/2)) for cx in bay_centers_x]
    opens.sort()
    x_cur = EXT
    for ox0, ox1 in opens:
        if ox0 > x_cur:
            make_box(f"W_EXT_N_RDJ_SEG_{seg_idx}","WALL_EXT", x_cur, D-EXT, z0, ox0-x_cur, EXT, H-SLAB, elements)
            seg_idx += 1
        x_cur = ox1
    if x_cur < W - EXT:
        make_box(f"W_EXT_N_RDJ_SEG_{seg_idx}","WALL_EXT", x_cur, D-EXT, z0, (W-EXT)-x_cur, EXT, H-SLAB, elements)
        seg_idx += 1
    
    # Lintels for each bay
    for ox0, ox1 in opens:
        make_box(f"W_EXT_N_RDJ_LIN_{lin_idx}","WALL_EXT", ox0, D-EXT, z0+bay_h_clear, ox1-ox0, EXT, (H-SLAB)-bay_h_clear, elements)
        lin_idx += 1

    # --- Stairs ---
    for i in range(steps):
        make_box(f"STAIR_STEP_{i+1}","STAIR",
                 stairs_x + i*step_d, stairs_y, z0 + i*step_h,
                 step_d, stairs_w, step_h, elements)

    # Under-stair: sloped-top wall from floor, top at +1.0 m above stair treads
    stair_z_start = z0
    stair_z_end = z0 + steps*step_h  # top tread height
    guard_rail_height = 1.0
    z_top_start = stair_z_start + guard_rail_height
    z_top_end = stair_z_end + guard_rail_height
    make_sloped_wall("W_SLOPED_WALL","WALL_INT", stairs_x, understair_y-EXT, stairs_L, EXT, z0, z_top_start, z_top_end, elements)
    # Guardrail: 5 cm sloped band, top at +1.0 m above treads
    rail_thickness = 0.05  # 5 cm
    # Bottom of band = 1.0 m - thickness (so the TOP aligns at +1.0 m)
    z_start_bottom = stair_z_start + (guard_rail_height - rail_thickness)
    z_end_bottom = stair_z_end + (guard_rail_height - rail_thickness)
    make_sloped_band("W_GUARDRAIL","WALL_INT", stairs_x, EXT, stairs_L, EXT, z_start_bottom, z_end_bottom, rail_thickness, elements)

    # Under-stair closing wall (RDJ) with centered standard door opening + lintel
    x_wall0 = stairs_x + stairs_L
    # Extend closing wall to the east exterior wall
    x_wall1 = W - EXT
    door_x0 = (x_wall0 + x_wall1)/2.0 - door_w/2.0
    door_x1 = door_x0 + door_w
    # Left segment
    if door_x0 > x_wall0:
        make_box("W_UNDERSTAIR_SEG_L","WALL_INT", x_wall0, understair_y-EXT, z0, door_x0 - x_wall0, EXT, H-SLAB, elements)
    # Right segment
    if x_wall1 > door_x1:
        make_box("W_UNDERSTAIR_SEG_R","WALL_INT", door_x1, understair_y-EXT, z0, x_wall1 - door_x1, EXT, H-SLAB, elements)
    # Lintel above the door (fills from top of door to ceiling)
    make_box("W_UNDERSTAIR_LIN","WALL_INT", door_x0, understair_y-EXT, z0+door_h, door_w, EXT, (H-SLAB) - door_h, elements)

    # --- Upper perimeter ---
    z1 = H
    upper_clear = H - 2*SLAB  # reduce upper clear height by slab thickness to match RDJ
    pony_rail_height = guard_rail_height
    make_box("W_PONY_RAIL","WALL_INT", stairs_x, understair_y, z1, stairs_L, EXT, pony_rail_height, elements)
    # Entrance door: left seg + lintel + right seg
    door_end_x = W - EXT - entrance_offset_from_east
    door_x0 = door_end_x - entrance_door_w
    # South wall will be created with bathroom window below
    # North wall will be created with bay opening in bedroom 1 below
    make_box("W_EXT_W_UP","WALL_EXT", 0,0,z1, EXT,D,upper_clear, elements)
    make_box("W_EXT_E_UP","WALL_EXT", W-EXT,0,z1, EXT,D,upper_clear, elements)

    # --- Corridor north wall with door openings (starts at X=2.15 to avoid crossing bathroom) ---
    seg_idx = 1
    lin_idx = 1
    def corridor_wall_with_openings(open_centers_x):
        nonlocal seg_idx, lin_idx
        opens = [(max(bath_x1, cx - door_w/2), min(W-EXT, cx + door_w/2)) for cx in open_centers_x]
        opens.sort()
        x_cur = bath_x1
        for ox0, ox1 in opens:
            if ox0 > x_cur:
                make_box(f"W_CORRIDOR_SEG_{seg_idx}","WALL_INT", x_cur, corridor_y_top-EXT/2, z1, ox0-x_cur, EXT, upper_clear, elements)
                seg_idx += 1
            x_cur = ox1
        if x_cur < W - EXT:
            make_box(f"W_CORRIDOR_SEG_{seg_idx}","WALL_INT", x_cur, corridor_y_top-EXT/2, z1, (W-EXT)-x_cur, EXT, upper_clear, elements)
            seg_idx += 1
        for ox0, ox1 in opens:
            make_box(f"W_CORRIDOR_LIN_{lin_idx}","WALL_INT", ox0, corridor_y_top-EXT/2, z1+door_h, ox1-ox0, EXT, (upper_clear)-door_h, elements)
            lin_idx += 1

    corridor_wall_with_openings([door_ch2_center_x, door_ch1_center_x])

    # --- Bathroom east wall with door (X = 2.15), centered on corridor
    y0 = sdb_door_center_y - sdb_door_w/2
    y1 = sdb_door_center_y + sdb_door_w/2
    if y0 - bath_y0 > 0:
        make_box("W_SDB_E_S","SDB_WALL", bath_x1, bath_y0, z1, EXT, y0-bath_y0, upper_clear, elements)
    if corridor_y_top - y1 > 0:
        make_box("W_SDB_E_M","SDB_WALL", bath_x1, y1, z1, EXT, corridor_y_top-y1, upper_clear, elements)
    if bath_y1 - corridor_y_top > 0:
        make_box("W_SDB_E_N","SDB_WALL", bath_x1, corridor_y_top, z1, EXT, bath_y1-corridor_y_top, upper_clear, elements)
    make_box("W_SDB_E_LIN","SDB_WALL", bath_x1, y0, z1+sdb_door_h, EXT, sdb_door_w, (upper_clear)-sdb_door_h, elements)

    # Bathroom north walls
    make_box("W_SDB_N","SDB_WALL", bath_x0, bath_y1-EXT, z1, bath_x1-bath_x0, EXT, upper_clear, elements)

    # --- CH divider (7 cm) — shifted west by 3 cm ---
    room_depth_north = (D - EXT) - corridor_y_top
    make_box("W_DIV_CH","WALL_DIV", x_ch_div, corridor_y_top, z1, EXT, room_depth_north, upper_clear, elements)

    # --- Upper north wall with bay openings in bedrooms ---
    # Bedroom 1 bay (east side of divider)
    bedroom1_bay_width = 2.0
    bedroom1_bay_h_clear = 2.10
    # Position bay in center of bedroom 1 (east side)
    bedroom1_center_x = x_ch_div + (W - x_ch_div) / 2.0
    bedroom1_bay_center_x = bedroom1_center_x
    
    # Bedroom 2 bay (west side of divider)
    bedroom2_bay_width = 2.0
    bedroom2_bay_h_clear = 2.10
    # Position bay in center of bedroom 2 (west side)
    bedroom2_center_x = EXT + (x_ch_div - EXT) / 2.0
    bedroom2_bay_center_x = bedroom2_center_x
    
    # Collect all bay openings and sort them
    bay_openings = [
        (bedroom2_bay_center_x - bedroom2_bay_width/2, bedroom2_bay_center_x + bedroom2_bay_width/2),
        (bedroom1_bay_center_x - bedroom1_bay_width/2, bedroom1_bay_center_x + bedroom1_bay_width/2)
    ]
    bay_openings.sort()
    
    # Create wall segments around all bays
    seg_idx = 1
    x_cur = EXT
    for bay_x0, bay_x1 in bay_openings:
        if bay_x0 > x_cur:
            make_box(f"W_EXT_N_UP_SEG_{seg_idx}","WALL_EXT", x_cur, D-EXT, z1, bay_x0-x_cur, EXT, upper_clear, elements)
            seg_idx += 1
        x_cur = bay_x1
    if x_cur < W-EXT:
        make_box(f"W_EXT_N_UP_SEG_{seg_idx}","WALL_EXT", x_cur, D-EXT, z1, (W-EXT)-x_cur, EXT, upper_clear, elements)
        seg_idx += 1
    
    # Lintels for each bay
    lin_idx = 1
    for bay_x0, bay_x1 in bay_openings:
        make_box(f"W_EXT_N_UP_LIN_{lin_idx}","WALL_EXT", bay_x0, D-EXT, z1+bedroom1_bay_h_clear, bay_x1-bay_x0, EXT, (upper_clear)-bedroom1_bay_h_clear, elements)
        lin_idx += 1

    # --- Upper south wall with bathroom window ---
    # Bathroom window (south wall)
    bathroom_window_width = 0.97
    bathroom_window_height = 1.3
    bathroom_window_start_height = 0.81  # 1 meter from floor
    # Position window in center of bathroom south wall
    bathroom_window_center_x = (bath_x0 + bath_x1) / 2.0
    bathroom_window_x0 = bathroom_window_center_x - bathroom_window_width/2
    bathroom_window_x1 = bathroom_window_center_x + bathroom_window_width/2
    
    # Center window (south wall)
    center_window_width = 2.17
    center_window_height = 1.5
    center_window_start_height = 0.77  # 1 meter from floor
    # Position window in center of south wall
    center_window_center_x = W / 2.0
    center_window_x0 = center_window_center_x - center_window_width/2
    center_window_x1 = center_window_center_x + center_window_width/2
    
    # Collect all south wall openings (entrance door + bathroom window + center window) and sort them
    south_openings = [
        (door_x0, door_end_x),  # entrance door
        (bathroom_window_x0, bathroom_window_x1),  # bathroom window
        (center_window_x0, center_window_x1)  # center window
    ]
    south_openings.sort()
    
    # Create south wall segments around all openings
    seg_idx = 1
    x_cur = 0
    for ox0, ox1 in south_openings:
        if ox0 > x_cur:
            make_box(f"W_EXT_S_UP_SEG_{seg_idx}","WALL_EXT", x_cur, 0, z1, ox0-x_cur, EXT, upper_clear, elements)
            seg_idx += 1
        x_cur = ox1
    if x_cur < W:
        make_box(f"W_EXT_S_UP_SEG_{seg_idx}","WALL_EXT", x_cur, 0, z1, W-x_cur, EXT, upper_clear, elements)
        seg_idx += 1
    
    # Lintels and sills for each opening
    # Entrance door lintel
    make_box("ENT_LINTEL","WALL_EXT", door_x0, 0, z1+entrance_door_h, entrance_door_w, EXT, (upper_clear)-entrance_door_h, elements)
    # Bathroom window sill (bottom part)
    make_box("W_EXT_S_UP_WIN_SILL","WALL_EXT", bathroom_window_x0, 0, z1, bathroom_window_width, EXT, bathroom_window_start_height, elements)
    # Bathroom window lintel (top part)
    make_box("W_EXT_S_UP_WIN_LIN","WALL_EXT", bathroom_window_x0, 0, z1+bathroom_window_start_height+bathroom_window_height, bathroom_window_width, EXT, (upper_clear)-(bathroom_window_start_height+bathroom_window_height), elements)
    # Center window sill (bottom part)
    make_box("W_EXT_S_UP_CENTER_WIN_SILL","WALL_EXT", center_window_x0, 0, z1, center_window_width, EXT, center_window_start_height, elements)
    # Center window lintel (top part)
    make_box("W_EXT_S_UP_CENTER_WIN_LIN","WALL_EXT", center_window_x0, 0, z1+center_window_start_height+center_window_height, center_window_width, EXT, (upper_clear)-(center_window_start_height+center_window_height), elements)

    # (Roof slab removed per request)

    return elements

# ---------------- Collada writer ----------------
def write_collada(dae_path: str, elements: List[Element]):
    effs = []
    mats = []
    for cat,(r,g,b) in COLORS.items():
        effs.append(f"""
    <effect id="fx_{cat}">
      <profile_COMMON>
        <technique sid="common">
          <lambert><diffuse><color>{r:.3f} {g:.3f} {b:.3f} 1</color></diffuse></lambert>
        </technique>
      </profile_COMMON>
    </effect>""")
        mats.append(f"""
    <material id="mat_{cat}" name="{cat}">
      <instance_effect url="#fx_{cat}"/>
    </material>""")

    geoms = []
    nodes = []
    for el in elements:
        floats = []
        for (x,y,z) in el.positions: floats += [x,y,z]
        idx = [i for tri in el.triangles for i in tri]
        gid = f"geo_{el.id}"
        geoms.append(f"""
    <geometry id="{gid}" name="{el.id}">
      <mesh>
        <source id="{gid}-pos">
          <float_array id="{gid}-pos-array" count="{len(floats)}">{' '.join(f'{v:.6f}' for v in floats)}</float_array>
          <technique_common>
            <accessor source="#{gid}-pos-array" count="{len(el.positions)}" stride="3">
              <param name="X" type="float"/><param name="Y" type="float"/><param name="Z" type="float"/>
            </accessor>
          </technique_common>
        </source>
        <vertices id="{gid}-vtx">
          <input semantic="POSITION" source="#{gid}-pos"/>
        </vertices>
        <triangles count="{len(el.triangles)}" material="mat">
          <input semantic="VERTEX" source="#{gid}-vtx" offset="0"/>
          <p>{' '.join(map(str, idx))}</p>
        </triangles>
      </mesh>
    </geometry>""")
        nodes.append(f"""
      <node id="{el.id}" name="{el.id}">
        <instance_geometry url="#{gid}">
          <bind_material>
            <technique_common>
              <instance_material symbol="mat" target="#mat_{el.cat}"/>
            </technique_common>
          </bind_material>
        </instance_geometry>
      </node>""")

    xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1">
  <asset>
    <contributor><authoring_tool>duplex_v26c_generator.py</authoring_tool></contributor>
    <unit name="meter" meter="1"/>
    <up_axis>Z_UP</up_axis>
  </asset>

  <library_effects>{''.join(effs)}
  </library_effects>

  <library_materials>{''.join(mats)}
  </library_materials>

  <library_geometries>{''.join(geoms)}
  </library_geometries>

  <library_visual_scenes>
    <visual_scene id="Scene">{''.join(nodes)}
    </visual_scene>
  </library_visual_scenes>

  <scene><instance_visual_scene url="#Scene"/></scene>
</COLLADA>"""
    Path(dae_path).write_text(xml, encoding="utf-8")

def main():
    elements = build_model()
    # DAE
    import datetime
    timestamp = datetime.datetime.now().strftime("%Y%m%d_%H%M%S")
    dae_filename = f"duplex_{timestamp}.dae"
    write_collada(dae_filename, elements)
    print(f"Wrote {dae_filename}")

if __name__ == "__main__":
    main()
