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
  PARQUET_TEXTURE_WIDTH = 2.52
  PARQUET_TEXTURE_LENGTH = 2.80
  GRANITE_TILE_SIZE = 0.60
  PAINT_WHITE = [245, 245, 242, 255]
  RIPOLIN_BLEU_MADURA = [85, 116, 132, 255]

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

  def self.paint_material(name, rgba)
    material = model.materials[name] || model.materials.add(name)
    material.color = Sketchup::Color.new(*rgba)
    material
  end

  def self.transparent_wall_material
    material = model.materials["WALL_EXT_TRANSPARENT"] ||
      model.materials.add("WALL_EXT_TRANSPARENT")
    material.color = Sketchup::Color.new(230, 220, 200)
    # La transparence d'un matériau dépend de Material#alpha, et non de
    # l'alpha éventuellement fourni à Sketchup::Color.
    material.alpha = 0.0
    material
  end

  def self.parquet_material
    texture_path = File.join(File.dirname(__FILE__), "textures", "light-oak-parquet.png")
    raise "Texture de parquet introuvable : #{texture_path}" unless File.file?(texture_path)

    name = "FLOOR_LIGHT_OAK_9X70"
    material = model.materials[name] || model.materials.add(name)
    material.texture = texture_path
    raise "Impossible de charger la texture de parquet" unless material.texture

    # La tuile 2 x 2 représente 28 lattes de 9 cm sur quatre longueurs de 70 cm.
    material.texture.size = [m(PARQUET_TEXTURE_WIDTH), m(PARQUET_TEXTURE_LENGTH)]
    material
  end

  def self.apply_parquet_to_top_face(group, element_id, z)
    top_face = group.entities.grep(Sketchup::Face).find { |face|
      face.normal.z > 0.99
    }
    raise "Face supérieure de #{element_id} introuvable" unless top_face

    material = parquet_material
    top_face.material = material
    mapping = [
      pt(0, 0, z),
      Geom::Point3d.new(0, 0, 0),
      pt(PARQUET_TEXTURE_WIDTH, 0, z),
      Geom::Point3d.new(1, 0, 0),
      pt(0, PARQUET_TEXTURE_LENGTH, z),
      Geom::Point3d.new(0, 1, 0)
    ]
    positioned = top_face.position_material(material, mapping, true)
    raise "Impossible d'orienter la texture de parquet" unless positioned
  end

  def self.granite_tile_material
    texture_path = File.join(File.dirname(__FILE__), "textures", "dark-gray-granite-tile.png")
    raise "Texture de carrelage introuvable : #{texture_path}" unless File.file?(texture_path)

    # Le suffixe V2 force SketchUp à abandonner l'ancienne texture granitée
    # éventuellement conservée en cache dans le modèle.
    name = "FLOOR_DARK_GRAY_STONE_EFFECT_60X60_V2"
    material = model.materials[name] || model.materials.add(name)
    material.texture = texture_path
    raise "Impossible de charger la texture de carrelage" unless material.texture

    material.texture.size = [m(GRANITE_TILE_SIZE), m(GRANITE_TILE_SIZE)]
    material
  end

  def self.apply_granite_tiles_to_top_face(group, element_id, x0, y0, x1, y1, z)
    points = [
      pt(x0, y0, z),
      pt(x1, y0, z),
      pt(x1, y1, z),
      pt(x0, y1, z)
    ]

    # Entities#add_face fusionne et découpe la géométrie coplanaire comme
    # l'outil Rectangle de SketchUp. SketchUp 2017 est plus fiable ainsi
    # qu'en ajoutant les quatre arêtes séparément, notamment sur une face qui
    # porte déjà une texture positionnée.
    group.entities.add_face(points)
    tolerance = m(0.005)
    find_tile_face = lambda {
      matching_faces = group.entities.grep(Sketchup::Face).select { |face|
        bounds = face.bounds
        face.valid? && face.normal.z.abs > 0.99 &&
          (bounds.min.x - m(x0)).abs < tolerance &&
          (bounds.min.y - m(y0)).abs < tolerance &&
          (bounds.max.x - m(x1)).abs < tolerance &&
          (bounds.max.y - m(y1)).abs < tolerance &&
          (bounds.min.z - m(z)).abs < tolerance
      }
      matching_faces.min_by { |face| face.area }
    }

    tile_face = find_tile_face.call
    unless tile_face
      points.each_with_index do |point, index|
        group.entities.add_line(point, points[(index + 1) % points.length])
      end
      tile_face = find_tile_face.call
    end
    raise "Zone de carrelage #{element_id} introuvable" unless tile_face

    tile_face.reverse! if tile_face.normal.z < 0

    material = granite_tile_material
    tile_face.material = material
    tile_face.set_attribute("meta", "id", element_id)
    tile_face.set_attribute("meta", "cat", "FLOOR_FINISH")
    mapping = [
      pt(x0, y0, z),
      Geom::Point3d.new(0, 0, 0),
      pt(x0 + GRANITE_TILE_SIZE, y0, z),
      Geom::Point3d.new(1, 0, 0),
      pt(x0, y0 + GRANITE_TILE_SIZE, z),
      Geom::Point3d.new(0, 1, 0)
    ]
    positioned = tile_face.position_material(material, mapping, true)
    raise "Impossible d'orienter la texture de carrelage #{element_id}" unless positioned
  end

  def self.paint_face(face, material)
    face.material = material
    face.back_material = material
  end

  def self.paint_one_way_face(face, opaque_material, transparent_material, opaque_direction)
    if face.normal.dot(opaque_direction) > 0
      face.material = opaque_material
      face.back_material = transparent_material
    else
      face.material = transparent_material
      face.back_material = opaque_material
    end
  end

  def self.paint_wall_interiors(elements)
    white = paint_material("PAINT_WHITE_INTERIOR", PAINT_WHITE)
    madura = paint_material("PAINT_RIPOLIN_BLEU_MADURA_CH2_0655", RIPOLIN_BLEU_MADURA)
    transparent = transparent_wall_material
    tolerance = m(0.001)

    elements.each do |group|
      category = group.get_attribute("meta", "cat")
      next unless category && category.include?("WALL")

      element_id = group.get_attribute("meta", "id")
      faces = group.entities.grep(Sketchup::Face)

      if element_id =~ /^W_EXT_([SNWE])_/
        side = $1
        axis, coordinate, inward = case side
        when "S" then [:y, EXT, Geom::Vector3d.new(0, 1, 0)]
        when "N" then [:y, D - EXT, Geom::Vector3d.new(0, -1, 0)]
        when "W" then [:x, EXT, Geom::Vector3d.new(1, 0, 0)]
        when "E" then [:x, W - EXT, Geom::Vector3d.new(-1, 0, 0)]
        end

        interior_faces = faces.select { |face|
          bounds = face.bounds
          minimum = axis == :x ? bounds.min.x : bounds.min.y
          maximum = axis == :x ? bounds.max.x : bounds.max.y
          (minimum - m(coordinate)).abs < tolerance &&
            (maximum - m(coordinate)).abs < tolerance
        }
        raise "Face intérieure de #{element_id} introuvable" if interior_faces.empty?

        material = element_id == "W_EXT_E_RDJ" ? madura : white
        interior_faces.each { |face|
          paint_one_way_face(face, material, transparent, inward)
        }

        # Toutes les autres faces du volume (façade, chants et tableaux des
        # ouvertures) doivent laisser passer la vue depuis l'extérieur. La
        # face intérieure opaque masque ce volume lorsque l'on est dedans.
        (faces - interior_faces).each { |face| paint_face(face, transparent) }
      else
        faces.each { |face| paint_face(face, white) }
      end
    end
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

      # Le style actif doit autoriser l'affichage des matériaux transparents.
      # ModelTransparency reste désactivé : seul le matériau dédié aux
      # murs extérieurs est concerné, pas l'ensemble du modèle en mode Rayon X.
      sketchup_model.rendering_options["MaterialTransparency"] = true

      COLORS.each_key { |category| ensure_tag(category) }
      elements = []

      # Configuration dérivée.
      stairs_width = 1.0
      stairs_length = 4.0
      stair_wall_clearance = 0.001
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

      # Zone carrelée de la cuisine : de la face intérieure du mur ouest au
      # bord est de l'îlot, et du bord sud du plan de travail au mur nord.
      kitchen_tile_x0 = EXT
      kitchen_tile_x1 = EXT + technical_column_depth + kitchen_island_distance_from_technical_column + kitchen_island_width
      kitchen_tile_y0 = (D - EXT) - technical_column_distance_from_north_wall
      kitchen_tile_y1 = D - EXT

      # La pièce sous l'escalier s'étend sous la volée et son prolongement vers
      # le mur est, jusqu'à la face sud de W_UNDERSTAIR.
      understair_tile_x0 = stairs_x
      understair_tile_x1 = W - EXT
      understair_tile_y0 = stairs_y
      understair_tile_y1 = stairs_y + stairs_width - EXT

      # Limites intérieures de la salle de bain à l'étage.
      bathroom_tile_x0 = bath_x0
      bathroom_tile_x1 = bath_x1
      bathroom_tile_y0 = EXT
      bathroom_tile_y1 = bath_y1 - EXT

      ground_z = SLAB
      upper_slab_z = H - SLAB
      upper_z = H
      ground_clear_height = upper_slab_z - ground_z
      upper_clear_height = H - 2 * SLAB

      # Dalles : le parquet est appliqué directement à la face supérieure du
      # rez-de-jardin. La dalle haute reste un seul solide avec une vraie trémie.
      ground_slab = add_box(root, "SLAB_RDJ", "SLAB", 0, 0, 0, W, D, SLAB)
      apply_parquet_to_top_face(ground_slab, "SLAB_RDJ", SLAB)
      apply_granite_tiles_to_top_face(
        ground_slab, "FLOOR_TILE_KITCHEN_RDJ",
        kitchen_tile_x0, kitchen_tile_y0,
        kitchen_tile_x1, kitchen_tile_y1,
        SLAB
      )
      apply_granite_tiles_to_top_face(
        ground_slab, "FLOOR_TILE_UNDERSTAIR_RDJ",
        understair_tile_x0, understair_tile_y0,
        understair_tile_x1, understair_tile_y1,
        SLAB
      )
      elements << ground_slab
      upper_slab = add_slab_with_rect_hole(
        root, "SLAB_UP", "SLAB",
        0, 0, upper_slab_z, W, D,
        stairs_x, stairs_y, stairs_length, stairs_width, SLAB
      )
      apply_parquet_to_top_face(upper_slab, "SLAB_UP", upper_z)
      apply_granite_tiles_to_top_face(
        upper_slab, "FLOOR_TILE_BATHROOM_UP",
        bathroom_tile_x0, bathroom_tile_y0,
        bathroom_tile_x1, bathroom_tile_y1,
        upper_z
      )
      elements << upper_slab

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
      # La largeur nominale inclut W_UNDERSTAIR. Les marches s'arrêtent 1 mm
      # avant sa face sud pour éviter tout chevauchement ou z-fighting.
      stair_step_width = stairs_width - EXT - stair_wall_clearance
      (0...step_count).each do |index|
        elements << add_box(
          root,
          "STAIR_STEP_%02d" % (index + 1),
          "STAIR",
          stairs_x + index * step_depth,
          stairs_y,
          ground_z + index * step_height,
          step_depth,
          stair_step_width,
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
          [understair_east_x, upper_slab_z],
          [stairs_x + stairs_length, upper_slab_z],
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
      # Elle démarre contre la face est de W_SDB_E, sans pénétrer la cloison.
      corridor_wall_x = bath_x1 + EXT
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
      laundry_south_wall_x = laundry_west_x + EXT
      laundry_south_wall_length = (W - EXT) - laundry_south_wall_x
      laundry_west_wall_length = corridor_wall_y - laundry_south_y
      laundry_door_offset = EXT + (laundry_interior_depth - laundry_door_width) / 2.0

      elements << add_box(
        root, "W_LAUNDRY_S", "LAUNDRY_WALL",
        laundry_south_wall_x, laundry_south_y, upper_z,
        laundry_south_wall_length, EXT, upper_clear_height
      )
      elements << add_wall_with_openings(
        root, "W_LAUNDRY_W", "LAUNDRY_WALL",
        laundry_west_x, laundry_south_y, upper_z,
        laundry_west_wall_length, upper_clear_height, EXT, :y,
        [opening(laundry_door_offset, laundry_door_width, 0.0, laundry_door_height)]
      )

      # Salle de bains : un mur complet avec une vraie ouverture de porte.
      bathroom_wall_y0 = bath_y0 + EXT
      bathroom_wall_y1 = bath_y1 - EXT
      bathroom_door_offset = corridor_center_y - bathroom_door_width / 2.0 - bathroom_wall_y0
      elements << add_wall_with_openings(
        root, "W_SDB_E", "SDB_WALL",
        bath_x1, bathroom_wall_y0, upper_z,
        bathroom_wall_y1 - bathroom_wall_y0, upper_clear_height, EXT, :y,
        [opening(bathroom_door_offset, bathroom_door_width, 0.0, bathroom_door_height)]
      )
      elements << add_box(
        root, "W_SDB_N", "SDB_WALL",
        bath_x0, bath_y1 - EXT, upper_z,
        bath_x1 - bath_x0, EXT, upper_clear_height
      )

      # Cloison séparative entre les deux chambres.
      bedroom_divider_y = corridor_wall_y + EXT
      bedroom_depth = (D - EXT) - bedroom_divider_y
      elements << add_box(
        root, "W_DIV_CH", "WALL_DIV",
        bedroom_divider_x, bedroom_divider_y, upper_z,
        EXT, bedroom_depth, upper_clear_height
      )

      paint_wall_interiors(elements)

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
