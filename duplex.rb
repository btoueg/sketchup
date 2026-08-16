# Charge ce fichier depuis la console Ruby de SketchUp :
# load "//wsl.localhost/Ubuntu-22.04/home/benjamin/dev/sketchup/duplex.rb"

# Tout le code est isolé dans un module pour ne pas polluer l'espace global de
# SketchUp et pour permettre de recharger le fichier pendant les itérations.
module ApartmentDuplex
  INCHES_PER_METER = 39.37007874015748

  # Dimensions principales, en mètres.
  W = 8.2
  D = 6.2
  SLAB = 0.27
  H = 2.5 + 2 * SLAB
  EXT = 0.07

  COLORS = {
    "SLAB"     => [200, 200, 200, 255],
    "WALL_EXT" => [230, 220, 200, 255],
    "WALL_INT" => [210, 210, 210, 255],
    "STAIR"    => [160, 160, 160, 255],
    "SDB_WALL" => [210, 210, 240, 255],
    "LAUNDRY_WALL" => [220, 235, 210, 255],
    "TECHNICAL" => [235, 205, 175, 255],
    "KITCHEN" => [205, 185, 155, 255],
    "CLOSET" => [190, 175, 160, 255],
    "WALL_DIV" => [200, 220, 250, 255]
  }

  def self.model
    Sketchup.active_model
  end

  def self.m(value)
    value * INCHES_PER_METER
  end

  def self.pt(x, y, z)
    Geom::Point3d.new(m(x), m(y), m(z))
  end

  def self.ensure_tag(name)
    model.layers[name] || model.layers.add(name)
  end

  def self.material_for(category)
    rgba = COLORS[category] || [255, 255, 255, 255]
    name = "#{category}_#{rgba.join('_')}"
    material = model.materials[name] || model.materials.add(name)
    material.color = Sketchup::Color.new(*rgba)
    material
  end

  # Tous les éléments suivent la même convention :
  # - un groupe nommé pour faciliter les retours dans l'Outliner ;
  # - un tag par catégorie pour masquer/afficher des familles d'éléments ;
  # - des attributs persistants pour pouvoir les retrouver par script.
  def self.create_element_group(parent, element_id, category)
    group = parent.entities.add_group
    group.name = element_id
    group.set_attribute("meta", "id", element_id)
    group.set_attribute("meta", "cat", category)
    group.layer = ensure_tag(category)
    group.material = material_for(category)
    group
  end

  def self.add_box(parent, element_id, category, x, y, z, dx, dy, dz)
    group = create_element_group(parent, element_id, category)
    entities = group.entities
    face = entities.add_face(
      pt(x,      y,      z),
      pt(x + dx, y,      z),
      pt(x + dx, y + dy, z),
      pt(x,      y + dy, z)
    )
    raise "Impossible de créer #{element_id}" unless face

    face.reverse! if face.normal.z < 0
    face.pushpull(m(dz))
    group
  end

  def self.opening(offset, width, sill, height)
    {
      "offset" => offset,
      "width"  => width,
      "sill"   => sill,
      "height" => height
    }
  end

  def self.validate_opening!(element_id, wall_length, wall_height, data)
    offset = data["offset"]
    width = data["width"]
    sill = data["sill"]
    height = data["height"]

    valid = offset >= 0 && width > 0 && sill >= 0 && height > 0 &&
      offset + width <= wall_length && sill + height <= wall_height
    return if valid

    raise ArgumentError, "Ouverture invalide dans #{element_id}: #{data.inspect}"
  end

  # Construit un mur complet et perce toutes ses portes/fenêtres avant de
  # l'extruder. Une ouverture est définie par sa distance depuis l'origine du
  # mur, sa largeur, la hauteur de son allège et sa hauteur libre.
  #
  # direction == :x : longueur sur X, extrusion vers +Y
  # direction == :y : longueur sur Y, extrusion vers +X
  def self.add_wall_with_openings(parent, element_id, category,
      x, y, z, length, height, thickness, direction, openings)
    unless direction == :x || direction == :y
      raise ArgumentError, "Direction invalide pour #{element_id}: #{direction}"
    end

    group = create_element_group(parent, element_id, category)
    entities = group.entities

    if direction == :x
      outer_points = [
        pt(x,          y, z),
        pt(x + length, y, z),
        pt(x + length, y, z + height),
        pt(x,          y, z + height)
      ]
    else
      outer_points = [
        pt(x, y,          z),
        pt(x, y + length, z),
        pt(x, y + length, z + height),
        pt(x, y,          z + height)
      ]
    end

    outer = entities.add_face(outer_points)
    raise "Impossible de créer le mur #{element_id}" unless outer

    openings.each do |data|
      validate_opening!(element_id, length, height, data)
      offset = data["offset"]
      width = data["width"]
      sill = data["sill"]
      opening_height = data["height"]

      if direction == :x
        opening_points = [
          pt(x + offset,         y, z + sill),
          pt(x + offset + width, y, z + sill),
          pt(x + offset + width, y, z + sill + opening_height),
          pt(x + offset,         y, z + sill + opening_height)
        ]
      else
        opening_points = [
          pt(x, y + offset,         z + sill),
          pt(x, y + offset + width, z + sill),
          pt(x, y + offset + width, z + sill + opening_height),
          pt(x, y + offset,         z + sill + opening_height)
        ]
      end

      cutout = entities.add_face(opening_points)
      raise "Impossible de percer #{element_id}" unless cutout
      cutout.erase!
    end

    # L'ajout des boucles d'ouverture peut recréer la face extérieure. On
    # retrouve donc la plus grande face coplanaire avant le pushpull.
    wall_face = entities.grep(Sketchup::Face).select { |face|
      if direction == :x
        face.normal.y.abs > 0.99
      else
        face.normal.x.abs > 0.99
      end
    }.max_by { |face| face.area }

    raise "Face principale introuvable pour #{element_id}" unless wall_face && wall_face.valid?

    if direction == :x
      wall_face.reverse! if wall_face.normal.y < 0
    else
      wall_face.reverse! if wall_face.normal.x < 0
    end
    wall_face.pushpull(m(thickness))
    group
  end

  def self.add_slab_with_rect_hole(parent, element_id, category,
      x, y, z, width, depth,
      hole_x, hole_y, hole_width, hole_depth, thickness)
    group = create_element_group(parent, element_id, category)
    entities = group.entities

    outer = entities.add_face(
      pt(x,         y,         z),
      pt(x + width, y,         z),
      pt(x + width, y + depth, z),
      pt(x,         y + depth, z)
    )
    raise "Impossible de créer #{element_id}" unless outer

    inner = entities.add_face(
      pt(hole_x,              hole_y,              z),
      pt(hole_x + hole_width, hole_y,              z),
      pt(hole_x + hole_width, hole_y + hole_depth, z),
      pt(hole_x,              hole_y + hole_depth, z)
    )
    raise "Impossible de créer la trémie de #{element_id}" unless inner
    inner.erase!

    slab_face = entities.grep(Sketchup::Face).select { |face|
      face.normal.z.abs > 0.99
    }.max_by { |face| face.area }
    raise "Face principale introuvable pour #{element_id}" unless slab_face && slab_face.valid?

    slab_face.reverse! if slab_face.normal.z < 0
    slab_face.pushpull(m(thickness))
    group
  end

  # Extrude un profil X/Z dans la direction +Y. Sert aux éléments inclinés de
  # l'escalier, qui ne peuvent pas être représentés par une simple boîte. Des
  # ouvertures rectangulaires peuvent être percées dans le profil.
  def self.add_profile_prism_x(parent, element_id, category, y, thickness, profile, openings = [])
    group = create_element_group(parent, element_id, category)
    entities = group.entities
    points = profile.map { |coordinates| pt(coordinates[0], y, coordinates[1]) }
    outer = entities.add_face(points)
    raise "Impossible de créer le profil #{element_id}" unless outer

    profile_x0 = profile.map { |coordinates| coordinates[0] }.min
    profile_x1 = profile.map { |coordinates| coordinates[0] }.max
    profile_z0 = profile.map { |coordinates| coordinates[1] }.min
    profile_z1 = profile.map { |coordinates| coordinates[1] }.max

    openings.each do |data|
      validate_opening!(element_id, profile_x1 - profile_x0, profile_z1 - profile_z0, data)
      opening_x0 = profile_x0 + data["offset"]
      opening_x1 = opening_x0 + data["width"]
      opening_z0 = profile_z0 + data["sill"]
      opening_z1 = opening_z0 + data["height"]
      cutout = entities.add_face(
        pt(opening_x0, y, opening_z0),
        pt(opening_x1, y, opening_z0),
        pt(opening_x1, y, opening_z1),
        pt(opening_x0, y, opening_z1)
      )
      raise "Impossible de percer #{element_id}" unless cutout
      cutout.erase!
    end

    profile_face = entities.grep(Sketchup::Face).select { |face|
      face.normal.y.abs > 0.99
    }.max_by { |face| face.area }
    raise "Face principale introuvable pour #{element_id}" unless profile_face && profile_face.valid?

    profile_face.reverse! if profile_face.normal.y < 0
    profile_face.pushpull(m(thickness))
    group
  end

  def self.build
    sketchup_model = model
    sketchup_model.start_operation("Build Apartment Duplex", true)

    begin
      root_entities = sketchup_model.entities
      old_root = root_entities.grep(Sketchup::Group).find { |group|
        group.name == "Duplex_Port"
      }
      old_root.erase! if old_root

      root = root_entities.add_group
      root.name = "Duplex_Port"
      root.set_attribute("meta", "generator", "duplex.rb")
      root.set_attribute("meta", "units", "meters")

      COLORS.each_key { |category| ensure_tag(category) }
      elements = []

      # Configuration dérivée.
      stairs_width = 1.0
      stairs_length = 4.0
      step_count = 16
      stairs_y = EXT
      stairs_x = EXT + 2.0
      step_height = (H - SLAB) / step_count
      step_depth = stairs_length / step_count

      corridor_y_bottom = stairs_y + stairs_width
      corridor_y_top = 2.1
      corridor_center_y = (corridor_y_bottom + corridor_y_top) / 2.0

      bath_x0 = EXT
      bath_x1 = stairs_x
      bath_y0 = 0.0
      bath_y1 = 4.0
      bedroom_divider_x = 4.22 + EXT

      bedroom_door_width = 0.80
      bedroom_door_height = 2.15
      bedroom_2_door_center_x = bedroom_divider_x - 0.01 - bedroom_door_width / 2.0
      bedroom_1_door_center_x = bedroom_divider_x + 0.08 + bedroom_door_width / 2.0

      bathroom_door_width = 0.80
      bathroom_door_height = 2.10
      understair_door_width = 0.80
      understair_door_height = 2.09
      understair_door_distance_from_east_wall = 1.47
      entrance_door_width = 0.90
      entrance_door_height = 2.10
      entrance_door_distance_from_top_step = 0.68

      laundry_interior_width = 0.773
      laundry_interior_depth = 1.16
      laundry_door_width = 0.73
      laundry_door_height = 2.10

      technical_column_width = 0.50
      technical_column_depth = 0.66
      technical_column_distance_from_north_wall = 2.74

      kitchen_island_length = 2.95
      kitchen_island_width = 0.96
      kitchen_island_height = 0.89
      kitchen_island_distance_from_north_wall = 0.79
      kitchen_island_distance_from_technical_column = 0.89

      kitchen_counter_depth = 0.62
      kitchen_counter_height = 0.90
      kitchen_tall_unit_width = 0.68
      kitchen_wall_unit_depth = 0.37
      kitchen_wall_unit_clearance = 0.70

      closet_panel_width = 1.00
      closet_panel_thickness = 0.02
      closet_track_offset = 0.03

      ground_z = SLAB
      ground_clear_height = H - SLAB
      upper_slab_z = H - SLAB
      upper_z = H
      upper_clear_height = H - 2 * SLAB

      # Dalles : la dalle haute est un seul solide avec une vraie trémie.
      elements << add_box(root, "SLAB_RDJ", "SLAB", 0, 0, 0, W, D, SLAB)
      elements << add_slab_with_rect_hole(
        root, "SLAB_UP", "SLAB",
        0, 0, upper_slab_z, W, D,
        stairs_x, stairs_y, stairs_length, stairs_width, SLAB
      )

      # Murs extérieurs du rez-de-jardin.
      ground_bay_height = 2.10
      ground_east_jamb = 0.50
      ground_east_bay_width = 2.52
      ground_east_center_wall = 0.65
      ground_center_bay_width = 1.31
      ground_center_west_wall = 0.94
      ground_west_bay_width = 1.31

      # Implantation mesurée depuis la face intérieure du mur extérieur est.
      ground_east_bay_x = (W - EXT) - ground_east_jamb - ground_east_bay_width
      ground_center_bay_x = ground_east_bay_x - ground_east_center_wall - ground_center_bay_width
      ground_west_bay_x = ground_center_bay_x - ground_center_west_wall - ground_west_bay_width
      ground_bays = [
        opening(ground_west_bay_x, ground_west_bay_width, 0.0, ground_bay_height),
        opening(ground_center_bay_x, ground_center_bay_width, 0.0, ground_bay_height),
        opening(ground_east_bay_x, ground_east_bay_width, 0.0, ground_bay_height)
      ]

      elements << add_box(root, "W_EXT_S_RDJ", "WALL_EXT", 0, 0, ground_z, W, EXT, ground_clear_height)
      elements << add_wall_with_openings(
        root, "W_EXT_N_RDJ", "WALL_EXT",
        0, D - EXT, ground_z, W, ground_clear_height, EXT, :x, ground_bays
      )
      elements << add_box(root, "W_EXT_W_RDJ", "WALL_EXT", 0, 0, ground_z, EXT, D, ground_clear_height)
      elements << add_box(root, "W_EXT_E_RDJ", "WALL_EXT", W - EXT, 0, ground_z, EXT, D, ground_clear_height)

      # Colonne technique contre la face intérieure du mur ouest. La distance
      # au mur nord est mesurée jusqu'au bord nord de la colonne.
      technical_column_north_y = (D - EXT) - technical_column_distance_from_north_wall
      technical_column_y = technical_column_north_y - technical_column_width
      elements << add_box(
        root, "TECH_COLUMN_RDJ", "TECHNICAL",
        EXT, technical_column_y, ground_z,
        technical_column_depth, technical_column_width, ground_clear_height
      )

      # Cuisine linéaire contre le mur ouest, entre la colonne technique et le
      # mur nord. L'élément de 68 cm termine le linéaire côté nord.
      kitchen_tall_unit_y = (D - EXT) - kitchen_tall_unit_width
      kitchen_counter_y = technical_column_north_y
      kitchen_counter_length = kitchen_tall_unit_y - kitchen_counter_y
      elements << add_box(
        root, "KITCHEN_COUNTER_RDJ", "KITCHEN",
        EXT, kitchen_counter_y, ground_z,
        kitchen_counter_depth, kitchen_counter_length, kitchen_counter_height
      )
      elements << add_box(
        root, "KITCHEN_TALL_UNIT_RDJ", "KITCHEN",
        EXT, kitchen_tall_unit_y, ground_z,
        kitchen_counter_depth, kitchen_tall_unit_width, ground_clear_height
      )
      kitchen_wall_unit_bottom = ground_z + kitchen_counter_height + kitchen_wall_unit_clearance
      kitchen_wall_unit_height = ground_clear_height - kitchen_counter_height - kitchen_wall_unit_clearance
      elements << add_box(
        root, "KITCHEN_WALL_UNIT_RDJ", "KITCHEN",
        EXT, kitchen_counter_y, kitchen_wall_unit_bottom,
        kitchen_wall_unit_depth, kitchen_counter_length, kitchen_wall_unit_height
      )

      # Placard au sud de la colonne technique. Les panneaux de 1 m alternent
      # sur deux rails et se chevauchent pour couvrir les 2,82 m disponibles.
      closet_y = EXT
      closet_length = technical_column_y - closet_y
      closet_panel_step = (closet_length - closet_panel_width) / 2.0
      closet_front_x = EXT + technical_column_depth
      closet_front_track_x = closet_front_x - closet_panel_thickness
      closet_rear_track_x = closet_front_track_x - closet_track_offset

      closet_panel_1 = add_box(
        root, "CLOSET_PANEL_1_RDJ", "CLOSET",
        closet_front_track_x, closet_y, ground_z,
        closet_panel_thickness, closet_panel_width, ground_clear_height
      )
      closet_panel_1.set_attribute("meta", "track", 1)
      elements << closet_panel_1

      closet_panel_2 = add_box(
        root, "CLOSET_PANEL_2_RDJ", "CLOSET",
        closet_rear_track_x, closet_y + closet_panel_step, ground_z,
        closet_panel_thickness, closet_panel_width, ground_clear_height
      )
      closet_panel_2.set_attribute("meta", "track", 2)
      elements << closet_panel_2

      closet_panel_3 = add_box(
        root, "CLOSET_PANEL_3_RDJ", "CLOSET",
        closet_front_track_x, closet_y + 2 * closet_panel_step, ground_z,
        closet_panel_thickness, closet_panel_width, ground_clear_height
      )
      closet_panel_3.set_attribute("meta", "track", 1)
      elements << closet_panel_3

      # Îlot central : longueur parallèle au mur ouest et largeur parallèle au
      # mur nord. Les retraits sont mesurés entre les faces les plus proches.
      kitchen_island_x = EXT + technical_column_depth + kitchen_island_distance_from_technical_column
      kitchen_island_north_y = (D - EXT) - kitchen_island_distance_from_north_wall
      kitchen_island_y = kitchen_island_north_y - kitchen_island_length
      elements << add_box(
        root, "KITCHEN_ISLAND_RDJ", "KITCHEN",
        kitchen_island_x, kitchen_island_y, ground_z,
        kitchen_island_width, kitchen_island_length, kitchen_island_height
      )

      # Escalier.
      (0...step_count).each do |index|
        elements << add_box(
          root,
          "STAIR_STEP_%02d" % (index + 1),
          "STAIR",
          stairs_x + index * step_depth,
          stairs_y,
          ground_z + index * step_height,
          step_depth,
          stairs_width,
          step_height
        )
      end

      stair_end_z = ground_z + step_count * step_height
      guardrail_height = 1.0
      guardrail_band_height = 0.05
      understair_y = stairs_y + stairs_width

      # Le mur sous escalier et son prolongement vers le mur extérieur est
      # forment un seul profil. L'ouverture empiète légèrement sous la volée :
      # la fusion évite qu'un second groupe ne bouche cette partie de la porte.
      understair_east_x = W - EXT
      understair_door_east_x = understair_east_x - understair_door_distance_from_east_wall
      understair_door_west_x = understair_door_east_x - understair_door_width
      understair_door_offset = understair_door_west_x - stairs_x
      elements << add_profile_prism_x(
        root, "W_UNDERSTAIR", "WALL_INT", understair_y - EXT, EXT,
        [
          [stairs_x, ground_z],
          [understair_east_x, ground_z],
          [understair_east_x, upper_z],
          [stairs_x + stairs_length, upper_z],
          [stairs_x + stairs_length, stair_end_z + guardrail_height],
          [stairs_x, ground_z + guardrail_height]
        ],
        [opening(understair_door_offset, understair_door_width, 0.0, understair_door_height)]
      )

      guardrail_start_bottom = ground_z + guardrail_height - guardrail_band_height
      guardrail_end_bottom = stair_end_z + guardrail_height - guardrail_band_height
      elements << add_profile_prism_x(
        root, "W_GUARDRAIL", "WALL_INT", EXT, EXT,
        [
          [stairs_x, guardrail_start_bottom],
          [stairs_x + stairs_length, guardrail_end_bottom],
          [stairs_x + stairs_length, guardrail_end_bottom + guardrail_band_height],
          [stairs_x, guardrail_start_bottom + guardrail_band_height]
        ]
      )

      # Muret de protection autour de la trémie, côté palier.
      elements << add_box(
        root, "W_PONY_RAIL", "WALL_INT",
        stairs_x, understair_y, upper_z,
        stairs_length, EXT, guardrail_height
      )

      # Murs extérieurs de l'étage.
      # Mesure sur site : 68 cm entre le bord de la première marche côté
      # étage et le tableau de la porte d'entrée le plus proche.
      top_step_x = stairs_x + (step_count - 1) * step_depth
      entrance_door_x = top_step_x + entrance_door_distance_from_top_step

      bathroom_window_width = 0.97
      bathroom_window_height = 1.30
      bathroom_window_sill = 0.81
      bathroom_window_x = (bath_x0 + bath_x1) / 2.0 - bathroom_window_width / 2.0

      center_window_width = 2.17
      center_window_height = 1.50
      center_window_sill = 0.77
      center_window_x = W / 2.0 - center_window_width / 2.0

      south_openings = [
        opening(bathroom_window_x, bathroom_window_width, bathroom_window_sill, bathroom_window_height),
        opening(center_window_x, center_window_width, center_window_sill, center_window_height),
        opening(entrance_door_x, entrance_door_width, 0.0, entrance_door_height)
      ]

      bedroom_2_bay_center_x = EXT + (bedroom_divider_x - EXT) / 2.0
      bedroom_1_bay_center_x = bedroom_divider_x + (W - bedroom_divider_x) / 2.0
      bedroom_bay_width = 2.0
      bedroom_bay_height = 2.10
      north_openings = [
        opening(bedroom_2_bay_center_x - bedroom_bay_width / 2.0, bedroom_bay_width, 0.0, bedroom_bay_height),
        opening(bedroom_1_bay_center_x - bedroom_bay_width / 2.0, bedroom_bay_width, 0.0, bedroom_bay_height)
      ]

      elements << add_wall_with_openings(
        root, "W_EXT_S_UP", "WALL_EXT",
        0, 0, upper_z, W, upper_clear_height, EXT, :x, south_openings
      )
      elements << add_wall_with_openings(
        root, "W_EXT_N_UP", "WALL_EXT",
        0, D - EXT, upper_z, W, upper_clear_height, EXT, :x, north_openings
      )
      elements << add_box(root, "W_EXT_W_UP", "WALL_EXT", 0, 0, upper_z, EXT, D, upper_clear_height)
      elements << add_box(root, "W_EXT_E_UP", "WALL_EXT", W - EXT, 0, upper_z, EXT, D, upper_clear_height)

      # Cloison du couloir avec les deux portes de chambre.
      corridor_wall_x = bath_x1
      corridor_wall_y = corridor_y_top - EXT / 2.0
      corridor_wall_length = (W - EXT) - corridor_wall_x
      corridor_openings = [
        opening(
          bedroom_2_door_center_x - bedroom_door_width / 2.0 - corridor_wall_x,
          bedroom_door_width,
          0.0,
          bedroom_door_height
        ),
        opening(
          bedroom_1_door_center_x - bedroom_door_width / 2.0 - corridor_wall_x,
          bedroom_door_width,
          0.0,
          bedroom_door_height
        )
      ]
      elements << add_wall_with_openings(
        root, "W_CORRIDOR", "WALL_INT",
        corridor_wall_x, corridor_wall_y, upper_z,
        corridor_wall_length, upper_clear_height, EXT, :x, corridor_openings
      )

      # Buanderie dans l'angle sud-est formé par le couloir et le mur
      # extérieur est. Les coordonnées sont calculées depuis les faces
      # intérieures afin de garantir les dimensions utiles mesurées.
      laundry_west_x = (W - EXT) - laundry_interior_width - EXT
      laundry_south_y = corridor_wall_y - laundry_interior_depth - EXT
      laundry_south_wall_length = (W - EXT) - laundry_west_x
      laundry_west_wall_length = corridor_wall_y - laundry_south_y
      laundry_door_offset = EXT + (laundry_interior_depth - laundry_door_width) / 2.0

      elements << add_box(
        root, "W_LAUNDRY_S", "LAUNDRY_WALL",
        laundry_west_x, laundry_south_y, upper_z,
        laundry_south_wall_length, EXT, upper_clear_height
      )
      elements << add_wall_with_openings(
        root, "W_LAUNDRY_W", "LAUNDRY_WALL",
        laundry_west_x, laundry_south_y, upper_z,
        laundry_west_wall_length, upper_clear_height, EXT, :y,
        [opening(laundry_door_offset, laundry_door_width, 0.0, laundry_door_height)]
      )

      # Salle de bains : un mur complet avec une vraie ouverture de porte.
      bathroom_door_offset = corridor_center_y - bathroom_door_width / 2.0 - bath_y0
      elements << add_wall_with_openings(
        root, "W_SDB_E", "SDB_WALL",
        bath_x1, bath_y0, upper_z,
        bath_y1 - bath_y0, upper_clear_height, EXT, :y,
        [opening(bathroom_door_offset, bathroom_door_width, 0.0, bathroom_door_height)]
      )
      elements << add_box(
        root, "W_SDB_N", "SDB_WALL",
        bath_x0, bath_y1 - EXT, upper_z,
        bath_x1 - bath_x0, EXT, upper_clear_height
      )

      # Cloison séparative entre les deux chambres.
      bedroom_depth = (D - EXT) - corridor_y_top
      elements << add_box(
        root, "W_DIV_CH", "WALL_DIV",
        bedroom_divider_x, corridor_y_top, upper_z,
        EXT, bedroom_depth, upper_clear_height
      )

      sketchup_model.commit_operation
    rescue => error
      sketchup_model.abort_operation
      UI.messagebox("La construction du duplex a échoué : #{error.message}")
      raise
    end

    UI.messagebox(
      "Duplex construit : #{elements.size} éléments dans le groupe Duplex_Port."
    )
  end
end

ApartmentDuplex.build
