# --- Generate Duplex V25 as strict COLLADA and also save this generator as a .py for auditing ---
from pathlib import Path

def generate_duplex_v25(dae_path):
    W = 8.0           # overall X (m)
    D = 6.0           # overall Y (m)
    H = 2.5           # story height to underside of slab above (m)
    SLAB = 0.20       # slab thickness (m)

    EXT = 0.15        # exterior & most interior walls (m)
    INT_CH_DIV = 0.07 # CH1/CH2 partition thickness (m)

    # Stair + corridor
    stairs_w = 1.0
    stairs_L = 4.2
    steps = 16
    stairs_y = EXT              # 0.15
    stairs_x = EXT + 2.0        # 2.15
    step_h = (H - SLAB) / steps
    step_d = stairs_L / steps

    # Corridor (degagement)
    corridor_y_bottom = stairs_y + stairs_w          # 1.15
    corridor_y_top    = 2.295                        # moved +0.145 m north
    corridor_center_y = (corridor_y_bottom + corridor_y_top) / 2.0

    # Bathroom (south-west)
    bath_x0, bath_x1 = EXT, stairs_x                 # [0.15 .. 2.15]
    bath_y0, bath_y1 = 0.0, 3.65                     # south..north

    # Divider between CH2 and CH1
    x_ch_div = 4.85

    # Bedroom doors (on corridor wall at Y=corridor_y_top), 80 cm width
    door_w = 0.80
    door_h = 2.10
    door_ch2_center_x = x_ch_div - 0.05 - door_w/2.0
    door_ch1_center_x = x_ch_div + 0.05 + door_w/2.0

    # Bathroom door (on X=2.15), centered on corridor
    sdb_door_center_y = corridor_center_y
    sdb_door_w = 0.80
    sdb_door_h = 2.10

    # Under-stair closing wall (RDJ)
    understair_y = stairs_y + stairs_w               # 1.15

    positions = []
    triangles = []

    def add_vertex(v):
        positions.append(v)
        return len(positions) - 1

    def add_quad(a,b,c,d):
        triangles.extend([(a,b,c),(a,c,d)])

    def add_box(x,y,z,dx,dy,dz):
        v0 = add_vertex((x,     y,     z))
        v1 = add_vertex((x+dx,  y,     z))
        v2 = add_vertex((x+dx,  y+dy,  z))
        v3 = add_vertex((x,     y+dy,  z))
        v4 = add_vertex((x,     y,     z+dz))
        v5 = add_vertex((x+dx,  y,     z+dz))
        v6 = add_vertex((x+dx,  y+dy,  z+dz))
        v7 = add_vertex((x,     y+dy,  z+dz))
        add_quad(v0,v1,v2,v3)  # bottom
        add_quad(v4,v5,v6,v7)  # top
        add_quad(v0,v1,v5,v4)  # south
        add_quad(v1,v2,v6,v5)  # east
        add_quad(v2,v3,v7,v6)  # north
        add_quad(v3,v0,v4,v7)  # west

    # --- Slabs ---
    add_box(0.0,0.0,0.0, W,D,SLAB)  # RDJ slab

    z_dalle = H - SLAB
    tre_x0, tre_y0 = stairs_x, stairs_y
    tre_dx, tre_dy = stairs_L, stairs_w

    if tre_y0 > 0:                  # south band
        add_box(0.0, 0.0, z_dalle, W, tre_y0, SLAB)
    if tre_y0 + tre_dy < D:         # north band
        add_box(0.0, tre_y0 + tre_dy, z_dalle, W, D - (tre_y0 + tre_dy), SLAB)
    if tre_x0 > 0:                  # west band
        add_box(0.0, tre_y0, z_dalle, tre_x0, tre_dy, SLAB)
    if tre_x0 + tre_dx < W:         # east band
        add_box(tre_x0 + tre_dx, tre_y0, z_dalle, W - (tre_x0 + tre_dx), tre_dy, SLAB)

    # --- RDJ perimeter ---
    z0 = SLAB
    add_box(0,    0,    z0, W, EXT, H - SLAB)   # south
    add_box(0, D-EXT,   z0, W, EXT, H - SLAB)   # north
    add_box(0,    0,    z0, EXT, D, H - SLAB)   # west
    add_box(W-EXT,0,    z0, EXT, D, H - SLAB)   # east

    # RDJ bays: jambs + lintel only (no sill)
    bay_width = 2.4
    gap = (W - 3*bay_width)/4.0
    bay_clear_h = 2.10
    for i in range(3):
        x0 = gap + i*(bay_width + gap)
        add_box(x0,                D-EXT, z0, EXT, EXT, H - SLAB)            # left jamb
        add_box(x0 + bay_width-EXT, D-EXT, z0, EXT, EXT, H - SLAB)           # right jamb
        add_box(x0, D-EXT, z0 + bay_clear_h, bay_width, EXT, (H - SLAB) - bay_clear_h)  # lintel

    # RDJ stair
    step_h = (H - SLAB)/16.0
    step_d = stairs_L/16.0
    for i in range(16):
        add_box(stairs_x + i*step_d, stairs_y, z0 + i*step_h, step_d, stairs_w, step_h)

    # Under-stair closing wall
    add_box(stairs_x, understair_y - EXT/2, z0, stairs_L, EXT, H - SLAB)

    # --- Upper perimeter ---
    z1 = H
    # Entrance door at 50 cm from east
    door_w_ext = 0.90; door_h_ext = 2.10; offset_from_east = 0.50
    door_end_x = W - EXT - offset_from_east
    door_x0 = door_end_x - door_w_ext
    if door_x0 > 0:
        add_box(0, 0, z1, door_x0, EXT, H - SLAB)
    add_box(door_x0, 0, z1 + door_h_ext, door_w_ext, EXT, (H - SLAB) - door_h_ext)
    if door_end_x < W:
        add_box(door_end_x, 0, z1, W - door_end_x, EXT, H - SLAB)
    # North/West/East
    add_box(0, D-EXT, z1, W, EXT, H - SLAB)
    add_box(0, 0, z1, EXT, D, H - SLAB)
    add_box(W-EXT, 0, z1, EXT, D, H - SLAB)

    # Corridor north wall (with openings), starts at X=2.15 (doesn't cross the bathroom)
    def corridor_wall_with_openings(open_centers_x):
        opens = [(max(bath_x1, cx - 0.40), min(W-EXT, cx + 0.40)) for cx in open_centers_x]  # 0.80 wide
        opens.sort()
        x_cur = bath_x1
        for ox0, ox1 in opens:
            if ox0 > x_cur:
                add_box(x_cur, corridor_y_top - EXT/2, z1, ox0 - x_cur, EXT, H - SLAB)
            x_cur = ox1
        if x_cur < W - EXT:
            add_box(x_cur, corridor_y_top - EXT/2, z1, (W - EXT) - x_cur, EXT, H - SLAB)
        # lintels
        for ox0, ox1 in opens:
            add_box(ox0, corridor_y_top - EXT/2, z1 + 2.10, ox1 - ox0, EXT, (H - SLAB) - 2.10)

    corridor_wall_with_openings([door_ch2_center_x, door_ch1_center_x])

    # Bathroom east wall (X=2.15) with door centered on corridor
    y0 = sdb_door_center_y - 0.40
    y1 = sdb_door_center_y + 0.40
    if y0 - bath_y0 > 0:
        add_box(bath_x1, bath_y0, z1, EXT, y0 - bath_y0, H - SLAB)
    if corridor_y_top - y1 > 0:
        add_box(bath_x1, y1, z1, EXT, corridor_y_top - y1, H - SLAB)
    if bath_y1 - corridor_y_top > 0:
        add_box(bath_x1, corridor_y_top, z1, EXT, bath_y1 - corridor_y_top, H - SLAB)
    add_box(bath_x1, y0, z1 + 2.10, EXT, 0.80, (H - SLAB) - 2.10)  # lintel

    # Bathroom west wall (X=0.15)
    add_box(bath_x0, bath_y0, z1, EXT, bath_y1 - bath_y0, H - SLAB)

    # Bathroom north wall (Y=3.65), reinstated & aligned
    add_box(bath_x0, bath_y1 - EXT, z1, bath_x1 - bath_x0, EXT, H - SLAB)

    # CH divider 7 cm
    room_depth_north = (D - EXT) - corridor_y_top
    add_box(x_ch_div, corridor_y_top, z1, INT_CH_DIV, room_depth_north, H - SLAB)

    # --- Write strict DAE ---
    floats = []
    for (x,y,z) in positions:
        floats.extend([x,y,z])
    idx = [i for tri in triangles for i in tri]

    xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1">
  <asset>
    <contributor><authoring_tool>generate_duplex_v25.py</authoring_tool></contributor>
    <unit name="meter" meter="1"/>
    <up_axis>Z_UP</up_axis>
  </asset>
  <library_geometries>
    <geometry id="geom0" name="DuplexV25">
      <mesh>
        <source id="geom0-positions">
          <float_array id="geom0-positions-array" count="{len(floats)}">{' '.join(f'{v:.6f}' for v in floats)}</float_array>
          <technique_common>
            <accessor source="#geom0-positions-array" count="{len(positions)}" stride="3">
              <param name="X" type="float"/>
              <param name="Y" type="float"/>
              <param name="Z" type="float"/>
            </accessor>
          </technique_common>
        </source>
        <vertices id="geom0-vertices">
          <input semantic="POSITION" source="#geom0-positions"/>
        </vertices>
        <triangles count="{len(triangles)}">
          <input semantic="VERTEX" source="#geom0-vertices" offset="0"/>
          <p>{' '.join(map(str, idx))}</p>
        </triangles>
      </mesh>
    </geometry>
  </library_geometries>
  <library_visual_scenes>
    <visual_scene id="Scene">
      <node id="node0">
        <instance_geometry url="#geom0"/>
      </node>
    </visual_scene>
  </library_visual_scenes>
  <scene>
    <instance_visual_scene url="#Scene"/>
  </scene>
</COLLADA>"""
    Path(dae_path).write_text(xml, encoding="utf-8")
    return dae_path

if __name__ == "__main__":
    out = generate_duplex_v25("./duplex_v25.dae")
    print(out)
