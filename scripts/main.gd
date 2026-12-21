extends Node3D

# CAROLINA COWBOYS — mobile-first Godot open-world prototype.
# Bundled low-poly fallbacks keep the game playable while cached CC0 high-detail GLBs load.

const GRAVITY := 22.0
const WALK_SPEED := 7.0
const RUN_SPEED := 11.0

var move_joystick: CarolinaVirtualJoystick
var movement_touch_id: int = -1
var movement_touch_origin: Vector2 = Vector2.ZERO
var touch_camera_controller: CarolinaTouchCamera
var player: CharacterBody3D
var camera_pivot: Node3D
var camera: Camera3D
var car: Node3D
var car_collision_body: StaticBody3D
var car_position := Vector3(7.0, 0.0, -5.0)
var car_yaw := 0.0
var car_speed := 0.0
var in_car := false
var running := false
var cash := 500
var bank_balance := 2500
var save_timer := 0.0
var save_interval := 20.0
var saved_player_position := Vector3(0, 1.0, 5.0)
var saved_car_position := Vector3(7.0, 0.0, -5.0)
var look_finger := -1
var previous_look := Vector2.ZERO
var fire_wait := 0.0
var status_label: Label
var message_label: Label
var message_timer := 0.0
var npcs: Array[Dictionary] = []
var job_sites: Array[Dictionary] = []
var job_cooldown := 0.0
var nearby_job := -1
var prompt_label: Label
var player_left_leg: MeshInstance3D
var player_right_leg: MeshInstance3D
var player_left_arm: MeshInstance3D
var player_right_arm: MeshInstance3D
var walk_cycle := 0.0
var sun: DirectionalLight3D
var world_environment: Environment
var game_time_hours := 8.0
var day_length_seconds := 1200.0
var streetlight_lights: Array[OmniLight3D] = []
var wanted_level := 0
var wanted_timer := 0.0
var police_officer: Node3D
var police_speed := 4.2
var arrest_immunity := 0.0
var player_health := 100.0
var hunger := 100.0
var thirst := 100.0
var business_owned := false
var business_income_timer := 0.0
var needs_tick := 0.0
var asphalt_material: StandardMaterial3D
var sidewalk_material: StandardMaterial3D
var ground_material: StandardMaterial3D
var remote_asset_scenes: Dictionary = {}
var remote_asset_requests: Dictionary = {}
var city_building_specs: Array[Dictionary] = []
var city_building_roots: Array[Node3D] = []
var remote_city_roots: Array[Node3D] = []
var player_animation_player: AnimationPlayer
var player_visual: Node3D
var selected_character_key: String = "pedestrian_male"
var game_started: bool = false
var start_menu_layer: CanvasLayer
var continue_button: Button
var start_game_button: Button
var load_progress_label: Label
var load_progress_bar: ProgressBar
var character_preview_root: Node3D
var character_preview_animation: AnimationPlayer
var remote_asset_loads_total: int = 0
var remote_asset_loads_completed: int = 0
var remote_asset_loads_failed: int = 0
var remote_asset_load_failures: Dictionary = {}
var remote_asset_loads_finished: Dictionary = {}
var city_asset_urls: Dictionary = {
    "city_building": "https://cdn.mint.gg/owned-artifacts/45dece1a5ddba598c2d931ff6c5715c9efe5457bd4642381aed5af4e02e15aed",
    "realistic_house": "https://cdn.mint.gg/owned-artifacts/b9e2049efd24e067cfa7aaedee54a0114889d118a834a927ffc0eca300619b9b",
    "red_brick_cottage": "https://cdn.mint.gg/owned-artifacts/aba7770e67f06ad3f5ab0d4338f9be82738056b8de7718921a7cd61654feb026",
    "pedestrian_male": "https://grab3d.com/dl/man-base-character-rigged/man-base-character-rigged.glb",
    "pedestrian_female": "https://grab3d.com/dl/woman-base-character-rigged/woman-base-character-rigged.glb"
}

func _ready() -> void:
    _load_game()
    _setup_input()
    _build_world()
    _build_player()
    _setup_touch_camera()
    _build_car()
    _build_hud()
    _start_remote_asset_pipeline()
    _build_start_menu()
    _status("Welcome back to the city")

func _process(delta: float) -> void:
    if not game_started:
        return
    fire_wait = maxf(0.0, fire_wait - delta)
    _update_day_night(delta)
    save_timer += delta
    if save_timer >= save_interval:
        save_timer = 0.0
        _save_game(false)
    job_cooldown = maxf(0.0, job_cooldown - delta)
    _update_pedestrians(delta)
    _update_police(delta)
    _update_needs(delta)
    if business_owned:
        business_income_timer += delta
        if business_income_timer >= 60.0:
            var payout := int(business_income_timer / 60.0) * 75
            business_income_timer = fposmod(business_income_timer, 60.0)
            cash += payout
            _status("Corner Store business profit +$%d" % payout)
            _save_game(false)
    _find_nearest_job()
    if status_label:
        status_label.text = "CASH $%d  •  BANK $%d  •  %02d:%02d\nHP %d  •  FOOD %d  •  WATER %d  •  WANTED %s" % [cash, bank_balance, int(game_time_hours), int(fposmod(game_time_hours * 60.0, 60.0)), int(player_health), int(hunger), int(thirst), "★".repeat(wanted_level)]
    if message_timer > 0.0:
        message_timer = maxf(0.0, message_timer - delta)
        if message_label:
            message_label.visible = message_timer > 0.0
    if prompt_label:
        prompt_label.text = "JOB: %s  •  tap WORK" % str(job_sites[nearby_job]["name"]) if nearby_job >= 0 else "Explore the city • find a marked workplace"

func _physics_process(delta: float) -> void:
    if not game_started:
        return
    if is_instance_valid(player):
        player.visible = not in_car
    if in_car:
        _drive(delta)
    else:
        _move_player(delta)

func _input(event: InputEvent) -> void:
    if not game_started or not is_instance_valid(move_joystick):
        return
    var viewport_size: Vector2 = get_viewport().get_visible_rect().size
    if event is InputEventScreenTouch:
        if event.pressed and movement_touch_id == -1 and event.position.x < viewport_size.x * 0.48:
            movement_touch_id = event.index
            movement_touch_origin = event.position
            _place_mobile_joystick(event.position)
            move_joystick.set_external_value(Vector2.ZERO)
        elif not event.pressed and event.index == movement_touch_id:
            movement_touch_id = -1
            move_joystick.set_external_value(Vector2.ZERO)
            _restore_mobile_joystick()
    elif event is InputEventScreenDrag and event.index == movement_touch_id:
        var movement: Vector2 = (event.position - movement_touch_origin) / 72.0
        if movement.length() > 1.0:
            movement = movement.normalized()
        move_joystick.set_external_value(movement)

func _place_mobile_joystick(touch_position: Vector2) -> void:
    var viewport_size: Vector2 = get_viewport().get_visible_rect().size
    var half_size: Vector2 = move_joystick.size * 0.5
    var center := Vector2(
        clampf(touch_position.x, half_size.x, viewport_size.x * 0.48 - half_size.x * 0.1),
        clampf(touch_position.y, half_size.y, viewport_size.y - half_size.y)
    )
    move_joystick.anchor_left = 0.0
    move_joystick.anchor_right = 0.0
    move_joystick.anchor_top = 0.0
    move_joystick.anchor_bottom = 0.0
    move_joystick.offset_left = center.x - half_size.x
    move_joystick.offset_right = center.x + half_size.x
    move_joystick.offset_top = center.y - half_size.y
    move_joystick.offset_bottom = center.y + half_size.y

func _restore_mobile_joystick() -> void:
    move_joystick.anchor_left = 0.0
    move_joystick.anchor_right = 0.0
    move_joystick.anchor_top = 1.0
    move_joystick.anchor_bottom = 1.0
    move_joystick.offset_left = 24.0
    move_joystick.offset_top = -184.0
    move_joystick.offset_right = 184.0
    move_joystick.offset_bottom = -24.0

func _setup_touch_camera() -> void:
    touch_camera_controller = CarolinaTouchCamera.new()
    touch_camera_controller.name = "TouchCameraController"
    touch_camera_controller.configure(camera_pivot)
    add_child(touch_camera_controller)

func _setup_input() -> void:
    for action in ["move_forward", "move_back", "move_left", "move_right"]:
        if not InputMap.has_action(action):
            InputMap.add_action(action)

func _build_world() -> void:
    var environment_node := WorldEnvironment.new()
    var environment := Environment.new()
    world_environment = environment
    environment.background_mode = Environment.BG_SKY
    var sky := Sky.new()
    sky.sky_material = ProceduralSkyMaterial.new()
    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    environment.ambient_light_energy = 0.88
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.tonemap_exposure = 1.18
    environment.tonemap_white = 5.0
    environment.fog_enabled = true
    environment.fog_light_color = Color(0.68, 0.74, 0.82)
    environment.fog_density = 0.0011
    environment.glow_enabled = true
    environment.glow_intensity = 0.35
    environment_node.environment = environment
    add_child(environment_node)

    sun = DirectionalLight3D.new()
    sun.name = "CarolinaSun"
    sun.rotation_degrees = Vector3(-42.0, -32.0, 0.0)
    sun.light_color = Color(1.0, 0.91, 0.78)
    sun.light_energy = 1.15
    sun.shadow_enabled = true
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
    sun.directional_shadow_max_distance = 110.0
    add_child(sun)
    _update_day_night(0.0)

    ground_material = _surface_material(Color(0.20, 0.25, 0.18), 0.96, 0.035, 0.9)
    asphalt_material = _surface_material(Color(0.075, 0.082, 0.09), 0.94, 0.018, 0.45)
    sidewalk_material = _surface_material(Color(0.39, 0.39, 0.37), 0.9, 0.025, 0.35)
    var road_texture := load("res://assets/textures/road001_preview.png") as Texture2D
    var concrete_texture := load("res://assets/textures/concrete012_preview.png") as Texture2D
    var grass_texture := load("res://assets/textures/grass004_preview.png") as Texture2D
    if road_texture:
        asphalt_material.albedo_texture = road_texture
        asphalt_material.albedo_color = Color(0.9, 0.9, 0.9)
        asphalt_material.uv1_scale = Vector3(55.0, 4.0, 1.0)
    if concrete_texture:
        sidewalk_material.albedo_texture = concrete_texture
        sidewalk_material.albedo_color = Color(0.9, 0.9, 0.9)
        sidewalk_material.uv1_scale = Vector3(55.0, 2.0, 1.0)
    if grass_texture:
        ground_material.albedo_texture = grass_texture
        ground_material.albedo_color = Color(0.9, 0.9, 0.9)
        ground_material.uv1_scale = Vector3(100.0, 100.0, 1.0)
    var ground_mesh := _make_box(self, Vector3(0, -0.6, 0), Vector3(320, 1, 320), Color.WHITE, true, "Ground")
    ground_mesh.material_override = ground_material
    var main_road := _make_box(self, Vector3(0, -0.02, 0), Vector3(320, 0.12, 18), Color.WHITE, false, "MainRoad")
    main_road.material_override = asphalt_material
    var cross_road := _make_box(self, Vector3(0, -0.02, 0), Vector3(18, 0.12, 320), Color.WHITE, false, "CrossRoad")
    cross_road.material_override = asphalt_material
    for sidewalk_spec in [
        [Vector3(0, 0.02, 10.2), Vector3(320, 0.18, 2.4)],
        [Vector3(0, 0.02, -10.2), Vector3(320, 0.18, 2.4)],
        [Vector3(10.2, 0.02, 0), Vector3(2.4, 0.18, 320)],
        [Vector3(-10.2, 0.02, 0), Vector3(2.4, 0.18, 320)]
    ]:
        var sidewalk := _make_box(self, sidewalk_spec[0], sidewalk_spec[1], Color.WHITE, false, "Sidewalk")
        sidewalk.material_override = sidewalk_material

    for x in range(-120, 121, 30):
        if x != 0:
            var side_road := _make_box(self, Vector3(x, -0.02, 0), Vector3(10, 0.12, 320), Color.WHITE, false, "Street")
            side_road.material_override = asphalt_material
    for z in range(-120, 121, 30):
        if z != 0:
            var cross_street := _make_box(self, Vector3(0, -0.02, z), Vector3(320, 0.12, 10), Color.WHITE, false, "Street")
            cross_street.material_override = asphalt_material

    for i in range(-140, 141, 12):
        _make_box(self, Vector3(i, 0.05, 0), Vector3(5, 0.025, 0.22), Color(0.9, 0.82, 0.58), false, "LaneMark")
        _make_box(self, Vector3(0, 0.05, i), Vector3(0.22, 0.025, 5), Color(0.9, 0.82, 0.58), false, "LaneMark")

    var colors: Array[Color] = [
        Color(0.36, 0.39, 0.43), Color(0.48, 0.43, 0.37),
        Color(0.29, 0.34, 0.39), Color(0.55, 0.53, 0.47),
        Color(0.34, 0.39, 0.36), Color(0.42, 0.37, 0.34)
    ]
    var rng := RandomNumberGenerator.new()
    rng.seed = 82731
    # Buildings belong in the middle of blocks between the 30 m street grid.
    # Avoid the central avenue and reserve the park, gas station and bank blocks.
    var lot_coordinates: Array[float] = [-105.0, -75.0, -45.0, 45.0, 75.0, 105.0]
    for x in lot_coordinates:
        for z in lot_coordinates:
            var lot_center := Vector3(x, 0.0, z)
            if lot_center == Vector3(-45.0, 0.0, 45.0) or lot_center == Vector3(45.0, 0.0, -45.0) or lot_center == Vector3(45.0, 0.0, 45.0):
                continue
            var height := rng.randf_range(9.0, 38.0)
            # Keep footprints inside the 20 m usable block width after road setbacks.
            var width := rng.randf_range(11.0, 14.0)
            var depth := rng.randf_range(11.0, 14.0)
            var lot_position: Vector3 = lot_center + Vector3(rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(-2.0, 2.0))
            var yaw: float = rng.randf_range(-0.12, 0.12)
            var building_root := Node3D.new()
            building_root.name = "CityBuilding_%d_%d" % [x, z]
            building_root.position = lot_position
            add_child(building_root)
            city_building_roots.append(building_root)
            # This is a temporary, correctly-sized blockout only. Imported
            # architecture replaces it after its real mesh bounds are measured.
            _make_box(building_root, Vector3(0, height * 0.5, 0), Vector3(width, height, depth), colors[rng.randi_range(0, colors.size() - 1)], true, "Building")
            for floor_index in range(1, int(height / 3.2)):
                _make_box(building_root, Vector3(0, -height * 0.5 + floor_index * 3.1, -depth * 0.5 - 0.02), Vector3(width * 0.72, 0.8, 0.04), Color(0.075, 0.15, 0.19), false, "Windows")
            var building_kind := "red_brick_cottage" if height < 17.0 else ("city_building" if height > 27.0 else "realistic_house")
            city_building_specs.append({
                "position": lot_position,
                "yaw": yaw,
                "kind": building_kind,
                "width": width,
                "depth": depth,
                "height": height
            })

    _spawn_asset(self, "res://assets/models/gas_station.glb", Vector3(48, 0, -48), Vector3(5.0, 5.0, 5.0))
    _spawn_asset(self, "res://assets/models/taxi.glb", Vector3(-8, 0, -5), Vector3(1.8, 1.8, 1.8), PI)
    _spawn_asset(self, "res://assets/models/fire_hydrant.glb", Vector3(12.5, 0, 11.5), Vector3(1.8, 1.8, 1.8))
    _spawn_asset(self, "res://assets/models/stop_sign.glb", Vector3(-11.5, 0, 11.5), Vector3(2.0, 2.0, 2.0))
    _build_storefronts()
    _build_crosswalks()
    _build_traffic_lights()
    _build_job_sites()
    _build_bank()
    _spawn_pedestrians()
    _build_police()
    _make_box(self, Vector3(-48, 0.03, 48), Vector3(24, 0.12, 24), Color(0.17, 0.42, 0.19), false, "Park")
    for index in range(12):
        var tree_x := -58.0 + float(index % 4) * 6.0
        var tree_z := 40.0 + float(index / 4) * 6.0
        var tree_position := Vector3(tree_x, 0, tree_z)
        var imported_tree := _spawn_asset(self, "res://assets/models/tree1.glb", tree_position, Vector3.ONE * 2.0, rng.randf_range(-PI, PI))
        if imported_tree == null:
            _make_tree(tree_position)
    for index in range(-120, 121, 30):
        _make_lamp(Vector3(10.5, 0, index))
        _make_lamp(Vector3(index, 0, -10.5))

    # Use bundled city architecture immediately. Network models may replace
    # these later, but the first playable scene must never be a city of boxes.
    var bundled_city_assets := {
        "city_building": "res://assets/models/b_large.glb",
        "realistic_house": "res://assets/models/b_medium.glb",
        "red_brick_cottage": "res://assets/models/b_small.glb"
    }
    for asset_key in bundled_city_assets:
        var local_scene := load(str(bundled_city_assets[asset_key])) as PackedScene
        if local_scene:
            remote_asset_scenes[asset_key] = local_scene
    _replace_city_buildings()

func _build_player() -> void:
    player = CharacterBody3D.new()
    player.name = "Player"
    player.position = saved_player_position
    player.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
    player.floor_snap_length = 0.28
    player.floor_max_angle = deg_to_rad(50.0)
    player.safe_margin = 0.04
    add_child(player)

    # Temporary fallback remains visible until the cached/downloaded rigged model is ready.
    _make_capsule_part(player, Vector3(0, 0.98, 0), 0.30, 0.86, Color(0.10, 0.16, 0.25), "Jacket")
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.19
    head_mesh.height = 0.38
    head.mesh = head_mesh
    head.position = Vector3(0, 1.54, 0)
    head.material_override = _mat(Color(0.40, 0.25, 0.18), 0.82)
    player.add_child(head)
    var hair := MeshInstance3D.new()
    var hair_mesh := SphereMesh.new()
    hair_mesh.radius = 0.20
    hair_mesh.height = 0.21
    hair.mesh = hair_mesh
    hair.position = Vector3(0, 1.68, 0.025)
    hair.material_override = _mat(Color(0.035, 0.027, 0.022), 0.95)
    player.add_child(hair)
    player_left_arm = _make_capsule_part(player, Vector3(-0.36, 0.98, 0), 0.095, 0.66, Color(0.40, 0.25, 0.18), "LeftArm")
    player_right_arm = _make_capsule_part(player, Vector3(0.36, 0.98, 0), 0.095, 0.66, Color(0.40, 0.25, 0.18), "RightArm")
    player_left_leg = _make_capsule_part(player, Vector3(-0.15, 0.39, 0), 0.12, 0.66, Color(0.09, 0.10, 0.13), "LeftLeg")
    player_right_leg = _make_capsule_part(player, Vector3(0.15, 0.39, 0), 0.12, 0.66, Color(0.09, 0.10, 0.13), "RightLeg")
    _make_character_part(player, Vector3(-0.15, 0.06, -0.07), Vector3(0.25, 0.12, 0.38), Color(0.025, 0.025, 0.03), "LeftShoe")
    _make_character_part(player, Vector3(0.15, 0.06, -0.07), Vector3(0.25, 0.12, 0.38), Color(0.025, 0.025, 0.03), "RightShoe")

    var collision := CollisionShape3D.new()
    var capsule_shape := CapsuleShape3D.new()
    capsule_shape.radius = 0.30
    capsule_shape.height = 1.62
    collision.shape = capsule_shape
    collision.position.y = 0.81
    player.add_child(collision)

    camera_pivot = Node3D.new()
    camera_pivot.position = Vector3(0, 1.22, 0)
    player.add_child(camera_pivot)
    var camera_arm := SpringArm3D.new()
    camera_arm.name = "CameraCollisionBoom"
    camera_arm.spring_length = 6.6
    camera_arm.margin = 0.18
    camera_arm.collision_mask = 1
    var camera_probe := SphereShape3D.new()
    camera_probe.radius = 0.28
    camera_arm.shape = camera_probe
    camera_pivot.add_child(camera_arm)
    camera = Camera3D.new()
    camera.position = Vector3.ZERO
    camera.fov = 68.0
    camera.near = 0.08
    camera.far = 320.0
    camera.current = true
    camera_arm.add_child(camera)


func _surface_material(base_color: Color, roughness_value: float, noise_frequency: float, bump_amount: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = base_color
    material.roughness = roughness_value
    material.metallic = 0.0
    var noise := FastNoiseLite.new()
    noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    noise.frequency = noise_frequency
    noise.fractal_octaves = 3
    noise.fractal_gain = 0.55
    var noise_texture := NoiseTexture2D.new()
    noise_texture.noise = noise
    noise_texture.width = 512
    noise_texture.height = 512
    noise_texture.seamless = true
    material.albedo_texture = noise_texture
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    if bump_amount > 0.0:
        material.heightmap_enabled = true
        material.heightmap_texture = noise_texture
        material.heightmap_scale = bump_amount
    return material

func _mat(color: Color, roughness_value: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness_value
    return material

func _make_capsule_part(parent: Node3D, position: Vector3, radius: float, height: float, color: Color, part_name: String) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = part_name
    var mesh := CapsuleMesh.new()
    mesh.radius = radius
    mesh.height = height
    part.mesh = mesh
    part.position = position
    part.material_override = _mat(color, 0.78)
    parent.add_child(part)
    return part

func _make_character_part(parent: Node3D, position: Vector3, size: Vector3, color: Color, part_name: String) -> void:
    var part := MeshInstance3D.new()
    part.name = part_name
    var mesh := BoxMesh.new()
    mesh.size = size
    part.mesh = mesh
    part.position = position
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.72
    part.material_override = material
    parent.add_child(part)

func _build_car() -> void:
    car = Node3D.new()
    car.name = "RedCar"
    car_position = saved_car_position
    car.position = car_position
    car.rotation.y = car_yaw
    add_child(car)
    var imported_car := _spawn_asset(car, "res://assets/models/car.glb", Vector3.ZERO, Vector3(1.8, 1.8, 1.8))
    if imported_car == null:
        _make_box(car, Vector3(0, 0.45, 0), Vector3(2.2, 0.8, 4.1), Color(0.62, 0.08, 0.07), false, "CarBody")
        _make_box(car, Vector3(0, 1.05, -0.15), Vector3(1.75, 0.75, 2.0), Color(0.12, 0.20, 0.25), false, "CarCab")
        _make_box(car, Vector3(0, 1.48, -0.15), Vector3(1.72, 0.08, 1.9), Color(0.08, 0.13, 0.16), false, "Windshield")
        _make_box(car, Vector3(-0.78, 1.04, -0.15), Vector3(0.06, 0.55, 1.7), Color(0.12, 0.22, 0.27), false, "LeftWindow")
        _make_box(car, Vector3(0.78, 1.04, -0.15), Vector3(0.06, 0.55, 1.7), Color(0.12, 0.22, 0.27), false, "RightWindow")
        for side in [-1.0, 1.0]:
            for front_back in [-1.0, 1.0]:
                _make_wheel(car, Vector3(side * 1.08, 0.30, front_back * 1.28))
            _make_box(car, Vector3(side * 0.72, 0.48, -2.06), Vector3(0.38, 0.20, 0.08), Color(0.96, 0.88, 0.65), false, "Headlight")
            _make_box(car, Vector3(side * 0.72, 0.50, 2.06), Vector3(0.38, 0.22, 0.08), Color(0.72, 0.035, 0.025), false, "TailLight")

    # A dedicated collision body makes the car queryable even when its GLB has no physics shapes.
    # This collider moves with the car every physics frame. AnimatableBody3D
    # keeps its transform synchronized with the physics server, unlike a
    # manually moved StaticBody3D, which can produce stale collision queries.
    car_collision_body = AnimatableBody3D.new()
    car_collision_body.name = "VehicleCollision"
    var vehicle_shape := CollisionShape3D.new()
    var vehicle_box := BoxShape3D.new()
    vehicle_box.size = Vector3(2.25, 1.35, 4.35)
    vehicle_shape.shape = vehicle_box
    vehicle_shape.position = Vector3(0.0, 0.78, 0.0)
    car_collision_body.add_child(vehicle_shape)
    car.add_child(car_collision_body)

func _spawn_asset(parent: Node3D, asset_path: String, asset_position: Vector3, asset_scale: Vector3, yaw: float = 0.0) -> Node3D:
    if not ResourceLoader.exists(asset_path):
        return null
    var packed := load(asset_path) as PackedScene
    if packed == null:
        return null
    var instance := packed.instantiate() as Node3D
    if instance == null:
        return null
    instance.position = asset_position
    instance.scale = asset_scale
    instance.rotation.y = yaw
    parent.add_child(instance)
    return instance


func _make_wheel(parent: Node3D, wheel_position: Vector3) -> void:
    var wheel := MeshInstance3D.new()
    wheel.name = "RubberTire"
    var cylinder := CylinderMesh.new()
    cylinder.top_radius = 0.36
    cylinder.bottom_radius = 0.36
    cylinder.height = 0.28
    wheel.mesh = cylinder
    wheel.position = wheel_position
    wheel.rotation.z = PI * 0.5
    var tire_material := StandardMaterial3D.new()
    tire_material.albedo_color = Color(0.018, 0.019, 0.021)
    tire_material.roughness = 0.94
    wheel.material_override = tire_material
    parent.add_child(wheel)
    var rim := MeshInstance3D.new()
    var rim_mesh := CylinderMesh.new()
    rim_mesh.top_radius = 0.18
    rim_mesh.bottom_radius = 0.18
    rim_mesh.height = 0.292
    rim.mesh = rim_mesh
    rim.position = wheel_position
    rim.rotation.z = PI * 0.5
    var rim_material := StandardMaterial3D.new()
    rim_material.albedo_color = Color(0.48, 0.49, 0.50)
    rim_material.metallic = 0.78
    rim_material.roughness = 0.32
    rim.material_override = rim_material
    parent.add_child(rim)

func _build_hud() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(root)

    status_label = Label.new()
    status_label.position = Vector2(16, 12)
    status_label.size = Vector2(520, 48)
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status_label.add_theme_font_size_override("font_size", 14)
    status_label.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
    status_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.03, 0.05, 0.9))
    status_label.add_theme_constant_override("shadow_offset_x", 1)
    status_label.add_theme_constant_override("shadow_offset_y", 1)
    root.add_child(status_label)

    move_joystick = CarolinaVirtualJoystick.new()
    move_joystick.name = "MoveJoystick"
    move_joystick.anchor_left = 0.0
    move_joystick.anchor_right = 0.0
    move_joystick.anchor_top = 1.0
    move_joystick.anchor_bottom = 1.0
    move_joystick.offset_left = 24.0
    move_joystick.offset_top = -184.0
    move_joystick.offset_right = 184.0
    move_joystick.offset_bottom = -24.0
    move_joystick.z_index = 20
    root.add_child(move_joystick)

    _add_action_button(root, "JUMP", Vector2(-96, -104), Callable(self, "_jump"))
    _add_action_button(root, "RUN", Vector2(-96, -164), Callable(self, "_toggle_run"))
    _add_action_button(root, "FIRE", Vector2(-96, -224), Callable(self, "_fire"))
    _add_action_button(root, "CAR", Vector2(-96, -44), Callable(self, "_toggle_car"))
    _add_action_button(root, "WORK", Vector2(-184, -44), Callable(self, "_do_job"))
    _add_action_button(root, "SHOP", Vector2(-184, -104), Callable(self, "_use_shop"))
    _add_action_button(root, "BIZ", Vector2(-184, -164), Callable(self, "_buy_business"))
    _add_action_button(root, "BANK", Vector2(-184, -224), Callable(self, "_use_bank"))
    prompt_label = Label.new()
    prompt_label.anchor_left = 0.5
    prompt_label.anchor_right = 0.5
    prompt_label.anchor_top = 1.0
    prompt_label.anchor_bottom = 1.0
    prompt_label.offset_left = -190
    prompt_label.offset_right = 190
    prompt_label.offset_top = -54
    prompt_label.offset_bottom = -22
    prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    prompt_label.add_theme_font_size_override("font_size", 15)
    prompt_label.add_theme_color_override("font_color", Color(1.0, 0.91, 0.65))
    root.add_child(prompt_label)

    message_label = Label.new()
    message_label.anchor_left = 0.5
    message_label.anchor_right = 0.5
    message_label.anchor_top = 1.0
    message_label.anchor_bottom = 1.0
    message_label.offset_left = -240
    message_label.offset_right = 240
    message_label.offset_top = -104
    message_label.offset_bottom = -66
    message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    message_label.add_theme_font_size_override("font_size", 16)
    message_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
    message_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.02, 0.03, 0.95))
    message_label.add_theme_constant_override("shadow_offset_x", 2)
    message_label.add_theme_constant_override("shadow_offset_y", 2)
    message_label.visible = false
    root.add_child(message_label)


func _build_start_menu() -> void:
    start_menu_layer = CanvasLayer.new()
    start_menu_layer.layer = 50
    add_child(start_menu_layer)
    var backdrop := ColorRect.new()
    backdrop.color = Color(0.025, 0.035, 0.055, 0.94)
    backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    start_menu_layer.add_child(backdrop)

    var panel := PanelContainer.new()
    panel.anchor_left = 0.5
    panel.anchor_right = 0.5
    panel.anchor_top = 0.5
    panel.anchor_bottom = 0.5
    var viewport_size: Vector2 = get_viewport().get_visible_rect().size
    var panel_width: float = minf(540.0, maxf(300.0, viewport_size.x - 24.0))
    var panel_height: float = minf(620.0, maxf(420.0, viewport_size.y - 24.0))
    panel.offset_left = -panel_width * 0.5
    panel.offset_right = panel_width * 0.5
    panel.offset_top = -panel_height * 0.5
    panel.offset_bottom = panel_height * 0.5
    var panel_style := StyleBoxFlat.new()
    panel_style.bg_color = Color(0.055, 0.075, 0.105, 0.98)
    panel_style.border_color = Color(0.72, 0.57, 0.31, 0.95)
    panel_style.set_border_width_all(2)
    panel_style.set_corner_radius_all(18)
    panel_style.content_margin_left = 30
    panel_style.content_margin_right = 30
    panel_style.content_margin_top = 26
    panel_style.content_margin_bottom = 26
    panel.add_theme_stylebox_override("panel", panel_style)
    start_menu_layer.add_child(panel)

    var stack := VBoxContainer.new()
    stack.add_theme_constant_override("separation", 10)
    panel.add_child(stack)

    var title := Label.new()
    title.text = "CAROLINA COWBOYS"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 34)
    title.add_theme_color_override("font_color", Color(0.91, 0.77, 0.49))
    stack.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "YOUR CITY. YOUR STORY. YOUR RULES."
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_font_size_override("font_size", 13)
    subtitle.add_theme_color_override("font_color", Color(0.72, 0.78, 0.86))
    stack.add_child(subtitle)

    stack.add_child(HSeparator.new())
    var choose_label := Label.new()
    choose_label.text = "CHOOSE YOUR CHARACTER"
    choose_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    choose_label.add_theme_font_size_override("font_size", 16)
    choose_label.add_theme_color_override("font_color", Color(0.95, 0.94, 0.9))
    stack.add_child(choose_label)

    var character_row := HBoxContainer.new()
    character_row.alignment = BoxContainer.ALIGNMENT_CENTER
    character_row.add_theme_constant_override("separation", 12)
    stack.add_child(character_row)
    _build_character_preview(character_row)
    var character_buttons := VBoxContainer.new()
    character_buttons.add_theme_constant_override("separation", 10)
    character_row.add_child(character_buttons)
    var male_button := Button.new()
    male_button.text = "MALE"
    var character_button_width: float = clampf((get_viewport().get_visible_rect().size.x - 88.0) * 0.42, 118.0, 142.0)
    male_button.custom_minimum_size = Vector2(character_button_width, 58)
    male_button.pressed.connect(_choose_character.bind("pedestrian_male"))
    character_buttons.add_child(male_button)
    var female_button := Button.new()
    female_button.text = "FEMALE"
    female_button.custom_minimum_size = Vector2(character_button_width, 58)
    female_button.pressed.connect(_choose_character.bind("pedestrian_female"))
    character_buttons.add_child(female_button)

    var selection_note := Label.new()
    selection_note.name = "SelectionNote"
    selection_note.text = "Selected: FEMALE" if selected_character_key == "pedestrian_female" else "Selected: MALE"
    selection_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    selection_note.add_theme_color_override("font_color", Color(0.83, 0.84, 0.87))
    stack.add_child(selection_note)

    load_progress_label = Label.new()
    load_progress_label.text = "LOADING CITY AND CHARACTERS..."
    load_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    load_progress_label.add_theme_font_size_override("font_size", 13)
    load_progress_label.add_theme_color_override("font_color", Color(0.83, 0.84, 0.87))
    stack.add_child(load_progress_label)
    load_progress_bar = ProgressBar.new()
    load_progress_bar.custom_minimum_size = Vector2(0, 12)
    load_progress_bar.show_percentage = false
    load_progress_bar.max_value = 5
    stack.add_child(load_progress_bar)

    start_game_button = Button.new()
    start_game_button.text = "START NEW GAME"
    start_game_button.custom_minimum_size = Vector2(0, 62)
    start_game_button.add_theme_font_size_override("font_size", 20)
    start_game_button.disabled = true
    start_game_button.pressed.connect(_start_new_game)
    stack.add_child(start_game_button)

    continue_button = Button.new()
    continue_button.text = "CONTINUE"
    continue_button.custom_minimum_size = Vector2(0, 54)
    continue_button.disabled = true
    continue_button.pressed.connect(_continue_game)
    stack.add_child(continue_button)

    var footer := Label.new()
    footer.text = "MOBILE OPEN-WORLD ROLEPLAY"
    footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    footer.add_theme_font_size_override("font_size", 11)
    footer.add_theme_color_override("font_color", Color(0.55, 0.61, 0.69))
    stack.add_child(footer)
    _update_loading_progress()


func _choose_character(character_key: String) -> void:
    selected_character_key = character_key
    var note := start_menu_layer.find_child("SelectionNote", true, false) as Label
    if note:
        note.text = "Selected: FEMALE" if character_key == "pedestrian_female" else "Selected: MALE"
    _refresh_player_character()
    _refresh_character_preview()


func _build_character_preview(parent: Control) -> void:
    var preview_container := SubViewportContainer.new()
    preview_container.name = "CharacterPreview"
    var available_width: float = maxf(240.0, get_viewport().get_visible_rect().size.x - 88.0)
    var preview_side: float = clampf(available_width * 0.40, 116.0, 156.0)
    preview_container.custom_minimum_size = Vector2(preview_side, preview_side)
    preview_container.stretch = true
    parent.add_child(preview_container)
    var preview_viewport := SubViewport.new()
    preview_viewport.name = "CharacterPreviewViewport"
    preview_viewport.size = Vector2i(312, 312)
    preview_viewport.transparent_bg = false
    preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    preview_container.add_child(preview_viewport)
    var preview_environment := WorldEnvironment.new()
    var preview_world := Environment.new()
    preview_world.background_mode = Environment.BG_COLOR
    preview_world.background_color = Color(0.075, 0.095, 0.13, 1.0)
    preview_world.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    preview_world.ambient_light_color = Color(0.72, 0.77, 0.88)
    preview_world.ambient_light_energy = 0.8
    preview_environment.environment = preview_world
    preview_viewport.add_child(preview_environment)
    character_preview_root = Node3D.new()
    character_preview_root.name = "PreviewStage"
    preview_viewport.add_child(character_preview_root)
    var preview_camera := Camera3D.new()
    preview_camera.position = Vector3(0, 1.12, 3.6)
    preview_camera.fov = 36.0
    preview_camera.current = true
    character_preview_root.add_child(preview_camera)
    preview_camera.look_at(Vector3(0, 0.98, 0), Vector3.UP)
    var key_light := DirectionalLight3D.new()
    key_light.rotation_degrees = Vector3(-28, -28, 0)
    key_light.light_energy = 1.35
    character_preview_root.add_child(key_light)
    var fill_light := OmniLight3D.new()
    fill_light.position = Vector3(1.6, 1.8, 1.4)
    fill_light.light_energy = 0.55
    fill_light.omni_range = 5.0
    character_preview_root.add_child(fill_light)
    _refresh_character_preview()


func _refresh_character_preview() -> void:
    if not is_instance_valid(character_preview_root):
        return
    for child in character_preview_root.get_children():
        if child is Node3D and not child is Camera3D and not child is Light3D:
            child.queue_free()
    character_preview_animation = null
    if not remote_asset_scenes.has(selected_character_key):
        return
    var preview_scene: PackedScene = remote_asset_scenes[selected_character_key]
    var preview_model := preview_scene.instantiate() as Node3D
    if preview_model == null:
        return
    preview_model.name = "SelectedCharacterPreview"
    preview_model.rotation.y = PI
    character_preview_root.add_child(preview_model)
    _fit_character_model(preview_model, 1.72)
    character_preview_animation = _find_animation_player(preview_model)
    _set_character_animation(character_preview_animation, "idle")


func _refresh_player_character() -> void:
    if not is_instance_valid(player) or not remote_asset_scenes.has(selected_character_key):
        return
    if is_instance_valid(player_visual):
        player_visual.queue_free()
        player_visual = null
    for child in player.get_children():
        if child is MeshInstance3D:
            child.queue_free()
    player_left_leg = null
    player_right_leg = null
    player_left_arm = null
    player_right_arm = null
    var character_scene: PackedScene = remote_asset_scenes[selected_character_key]
    player_visual = character_scene.instantiate() as Node3D
    if player_visual == null:
        return
    player_visual.name = "SelectedPlayerCharacter"
    player.add_child(player_visual)
    _fit_character_model(player_visual, 1.72)
    player_animation_player = _find_animation_player(player_visual)
    _set_character_animation(player_animation_player, "idle")
    _refresh_character_preview()


func _start_new_game() -> void:
    cash = 500
    bank_balance = 2500
    saved_player_position = Vector3(0, 1.0, 5.0)
    saved_car_position = Vector3(7.0, 0.0, -5.0)
    car_position = saved_car_position
    car_yaw = 0.0
    car_speed = 0.0
    in_car = false
    if is_instance_valid(car):
        car.position = car_position
        car.rotation.y = car_yaw
    if is_instance_valid(player):
        player.visible = true
    if is_instance_valid(camera_pivot):
        camera_pivot.position = Vector3(0.0, 1.22, 0.0)
    job_cooldown = 0.0
    game_time_hours = 8.0
    wanted_level = 0
    player_health = 100.0
    hunger = 100.0
    thirst = 100.0
    business_owned = false
    business_income_timer = 0.0
    if is_instance_valid(player):
        player.global_position = saved_player_position
        player.velocity = Vector3.ZERO
        player.rotation.y = 0.0
    if is_instance_valid(camera_pivot):
        camera_pivot.rotation = Vector3.ZERO
    _save_game(false)
    _begin_game()


func _continue_game() -> void:
    _load_game()
    car_position = saved_car_position
    if is_instance_valid(car):
        car.position = car_position
        car.rotation.y = car_yaw
    if is_instance_valid(player):
        player.global_position = saved_player_position
        player.velocity = Vector3.ZERO
    if is_instance_valid(camera_pivot):
        camera_pivot.rotation = Vector3.ZERO
    _begin_game()


func _begin_game() -> void:
    game_started = true
    if is_instance_valid(start_menu_layer):
        start_menu_layer.visible = false
    _refresh_player_character()
    _status("Welcome to Carolina. Make your name.")


func _add_hold_button(parent: Control, caption: String, offset: Vector2, action: String) -> void:
    var button := Button.new()
    button.text = caption
    button.size = Vector2(62, 62)
    button.position = offset
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.add_theme_font_size_override("font_size", 23)
    button.modulate = Color(1, 1, 1, 0.85)
    button.button_down.connect(func(): Input.action_press(action))
    button.button_up.connect(func(): Input.action_release(action))
    parent.add_child(button)

func _add_action_button(parent: Control, caption: String, offset: Vector2, callback: Callable) -> void:
    var button := Button.new()
    button.text = caption
    button.size = Vector2(78, 54)
    button.position = offset
    button.anchor_left = 1.0
    button.anchor_right = 1.0
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.add_theme_font_size_override("font_size", 15)
    button.modulate = Color(1, 1, 1, 0.9)
    button.pressed.connect(callback)
    parent.add_child(button)

func _move_player(delta: float) -> void:
    var input_vector: Vector2 = move_joystick.value if move_joystick != null and move_joystick.value.length() > 0.05 else Vector2(
        float(Input.is_action_pressed("move_right")) - float(Input.is_action_pressed("move_left")),
        float(Input.is_action_pressed("move_back")) - float(Input.is_action_pressed("move_forward"))
    )
    if input_vector.length() > 1.0:
        input_vector = input_vector.normalized()
    # Use camera yaw only: pitch must never tilt or skew ground movement.
    var camera_yaw: float = camera_pivot.global_rotation.y
    var direction := Basis(Vector3.UP, camera_yaw) * Vector3(input_vector.x, 0.0, input_vector.y)
    direction = direction.normalized()
    var speed := RUN_SPEED if running else WALK_SPEED
    player.velocity.x = direction.x * speed
    player.velocity.z = direction.z * speed
    if not player.is_on_floor():
        player.velocity.y -= GRAVITY * delta
    else:
        player.velocity.y = 0.0
    player.move_and_slide()
    if direction.length() > 0.08:
        player.rotation.y = lerp_angle(player.rotation.y, atan2(-direction.x, -direction.z), delta * 10.0)
        _set_character_animation(player_animation_player, "run" if running else "walk")
        walk_cycle += delta * (13.0 if running else 8.0)
        if player_left_leg:
            player_left_leg.position.z = sin(walk_cycle) * 0.16
            player_right_leg.position.z = sin(walk_cycle + PI) * 0.16
            player_left_arm.position.z = sin(walk_cycle + PI) * 0.12
            player_right_arm.position.z = sin(walk_cycle) * 0.12
    else:
        _set_character_animation(player_animation_player, "idle")
        walk_cycle = 0.0
        if player_left_leg:
            player_left_leg.position.z = 0.0
            player_right_leg.position.z = 0.0
            player_left_arm.position.z = 0.0
            player_right_arm.position.z = 0.0

func _car_blocked(candidate_position: Vector3, candidate_yaw: float) -> bool:
    var shape := BoxShape3D.new()
    shape.size = Vector3(2.25, 1.35, 4.35)
    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = shape
    query.transform = Transform3D(Basis(Vector3.UP, candidate_yaw), candidate_position + Vector3(0.0, 0.78, 0.0))
    query.collision_mask = 1
    query.collide_with_areas = false
    query.collide_with_bodies = true
    query.exclude = [player.get_rid(), car_collision_body.get_rid()]
    return not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _drive(delta: float) -> void:
    var drive_input: Vector2 = move_joystick.value if move_joystick != null and move_joystick.value.length() > 0.05 else Vector2(
        float(Input.is_action_pressed("move_right")) - float(Input.is_action_pressed("move_left")),
        float(Input.is_action_pressed("move_back")) - float(Input.is_action_pressed("move_forward"))
    )
    var throttle: float = -drive_input.y
    var steering: float = drive_input.x
    var next_speed := move_toward(car_speed, throttle * 22.0, 18.0 * delta)
    var turn_rate := steering * clampf(absf(next_speed) / 8.0, 0.0, 1.0)
    # Sweep the vehicle through short increments so a slow mobile frame cannot
    # move it completely through a thin collision body between physics checks.
    var travel_distance := absf(next_speed * delta)
    var step_count := clampi(int(ceil(travel_distance / 0.35)), 1, 128)
    var step_delta := delta / float(step_count)
    var blocked := false
    for step_index in range(step_count):
        var candidate_yaw := car_yaw - turn_rate * step_delta
        var candidate_position := car_position - Vector3(sin(candidate_yaw), 0.0, cos(candidate_yaw)) * next_speed * step_delta
        if _car_blocked(candidate_position, candidate_yaw):
            blocked = true
            break
        car_yaw = candidate_yaw
        car_position = candidate_position
    if blocked:
        car_speed = 0.0
    else:
        car_speed = next_speed
    car.position = car_position
    car.rotation.y = car_yaw
    player.global_position = car_position + Vector3(0.0, 1.0, 0.0)
    camera_pivot.position = Vector3(0.0, 0.55, 0.0)

func _jump() -> void:
    if not in_car and player.is_on_floor():
        player.velocity.y = 8.5

func _toggle_run() -> void:
    running = not running
    _status("Run " + ("on" if running else "off"))

func _toggle_car() -> void:
    if not in_car and player.global_position.distance_to(car_position) < 7.0:
        in_car = true
        car_speed = 0.0
        player.velocity = Vector3.ZERO
        player.visible = false
        player.global_position = car_position + Vector3(0.0, 1.0, 0.0)
        camera_pivot.position = Vector3(0.0, 0.55, 0.0)
        _status("Driving — steer and accelerate with the joystick")
    elif in_car:
        in_car = false
        player.global_position = car_position + car.global_transform.basis.x * 2.5 + Vector3(0, 0.2, 0)
        player.velocity = Vector3.ZERO
        player.visible = true
        camera_pivot.position = Vector3(0.0, 1.22, 0.0)
        _status("Exited vehicle")
    else:
        _status("Walk closer to the red car")

func _fire() -> void:
    if fire_wait > 0.0:
        return
    fire_wait = 0.35
    var ray_start := camera.global_position
    var ray_end := ray_start + (-camera.global_transform.basis.z * 70.0)
    var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
    query.exclude = [player.get_rid()]
    var hit := get_world_3d().direct_space_state.intersect_ray(query)
    var shot_direction: Vector3 = -camera.global_transform.basis.z
    var closest_npc := -1
    var closest_distance := 70.0 if hit.is_empty() else ray_start.distance_to(hit.position)
    for i in range(npcs.size()):
        var npc_node: Node3D = npcs[i]["node"]
        if not is_instance_valid(npc_node):
            continue
        var chest_position := npc_node.global_position + Vector3(0.0, 1.1, 0.0)
        var to_chest := chest_position - ray_start
        var along_ray := to_chest.dot(shot_direction)
        if along_ray < 0.0 or along_ray > 70.0:
            continue
        var nearest_point := ray_start + shot_direction * along_ray
        var miss_distance := chest_position.distance_to(nearest_point)
        if miss_distance < 0.9 and along_ray < closest_distance:
            closest_npc = i
            closest_distance = along_ray
    if closest_npc >= 0:
        var npc_data: Dictionary = npcs[closest_npc]
        var remaining_health: float = float(npc_data["health"]) - 34.0
        npc_data["health"] = remaining_health
        var npc_node: Node3D = npc_data["node"]
        var body_mesh: MeshInstance3D = npc_data["body"]
        if remaining_health <= 0.0:
            npc_node.queue_free()
            npcs.remove_at(closest_npc)
            _status("Pedestrian down — emergency services alerted")
        else:
            var body_material := body_mesh.material_override as StandardMaterial3D
            if body_material:
                body_material.albedo_color = Color(0.48, 0.075, 0.055)
            var escape_direction := (npc_node.global_position - player.global_position).normalized()
            npc_data["target"] = npc_node.position + escape_direction * 28.0
            npc_data["speed"] = 4.8
            npcs[closest_npc] = npc_data
            _status("Pedestrian hit — %d health remaining" % int(remaining_health))
    elif not hit.is_empty():
        _make_box(self, hit.position, Vector3(0.18, 0.18, 0.18), Color(1.0, 0.65, 0.12), false, "ImpactMarker")
        _status("Shot hit the environment")
    else:
        _status("Missed — aim closer to a target")
    wanted_level = mini(5, wanted_level + 1)
    wanted_timer = 75.0

func _do_job() -> void:
    if nearby_job < 0:
        _status("Get closer to a marked workplace first")
        return
    if job_cooldown > 0.0:
        _status("Shift in progress — %.0f sec" % job_cooldown)
        return
    var site: Dictionary = job_sites[nearby_job]
    var payout: int = int(site["pay"])
    cash += payout
    job_cooldown = 25.0
    _status("%s shift complete  +$%d" % [site["name"], payout])

func _update_needs(delta: float) -> void:
    if in_car:
        hunger = maxf(0.0, hunger - delta * 0.045)
        thirst = maxf(0.0, thirst - delta * 0.075)
    else:
        hunger = maxf(0.0, hunger - delta * 0.055)
        thirst = maxf(0.0, thirst - delta * 0.09)
    if hunger <= 0.0 or thirst <= 0.0:
        player_health = maxf(0.0, player_health - delta * 2.0)
    if player_health <= 0.0:
        player_health = 100.0
        hunger = 50.0
        thirst = 50.0
        cash = maxi(0, cash - 100)
        if in_car:
            in_car = false
            car_speed = 0.0
        player.visible = true
        camera_pivot.position = Vector3(0.0, 1.32, 0.0)
        player.global_position = Vector3(0, 1.0, 28)
        player.velocity = Vector3.ZERO
        _status("You passed out — hospital fee $100")

func _buy_business() -> void:
    if in_car or player.global_position.distance_to(Vector3(17, 0, 17)) > 12.0:
        _status("Go to the Corner Store to buy the business")
        return
    if business_owned:
        _status("You own the Corner Store — it earns $75 every minute")
        return
    if cash < 2000:
        _status("You need $2,000 cash to buy the Corner Store")
        return
    cash -= 2000
    business_owned = true
    business_income_timer = 0.0
    _save_game(false)
    _status("BUSINESS PURCHASED — Corner Store now earns $75/min")

func _use_shop() -> void:
    if in_car or player.global_position.distance_to(Vector3(17, 0, 17)) > 12.0:
        _status("Go to the Corner Store to buy supplies")
        return
    if cash < 35:
        _status("You need $35 for a meal and drink")
        return
    cash -= 35
    hunger = minf(100.0, hunger + 45.0)
    thirst = minf(100.0, thirst + 40.0)
    _save_game(false)
    _status("Corner Store: meal + drink purchased — $35")

func _status(message: String) -> void:
    if message_label:
        message_label.text = message
        message_label.visible = true
        message_timer = 3.0

func _make_box(parent: Node, position: Vector3, size: Vector3, color: Color, solid: bool, object_name: String) -> MeshInstance3D:
    var holder: Node3D
    if solid:
        holder = StaticBody3D.new()
    else:
        holder = Node3D.new()
    holder.name = object_name
    holder.position = position
    parent.add_child(holder)

    var mesh_instance := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh_instance.mesh = box
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.82
    mesh_instance.material_override = material
    holder.add_child(mesh_instance)

    if solid:
        var collision := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        collision.shape = shape
        holder.add_child(collision)
    return mesh_instance

func _make_tree(position: Vector3) -> void:
    _make_box(self, position + Vector3(0, 1.5, 0), Vector3(0.45, 3.0, 0.45), Color(0.28, 0.17, 0.09), false, "TreeTrunk")
    var crown_instance := MeshInstance3D.new()
    var crown := SphereMesh.new()
    crown.radius = 1.5
    crown.height = 3.0
    crown_instance.mesh = crown
    crown_instance.position = position + Vector3(0, 3.4, 0)
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.12, 0.31, 0.13)
    crown_instance.material_override = material
    add_child(crown_instance)


func _update_day_night(delta: float) -> void:
    if delta > 0.0:
        game_time_hours = fposmod(game_time_hours + delta * 24.0 / day_length_seconds, 24.0)
    var daylight := clampf(sin((game_time_hours - 6.0) * PI / 12.0), 0.0, 1.0)
    if sun:
        sun.rotation_degrees.x = -daylight * 72.0
        sun.light_energy = 0.12 + daylight * 1.05
        sun.light_color = Color(1.0, 0.62 + daylight * 0.30, 0.38 + daylight * 0.48)
    if world_environment:
        world_environment.ambient_light_energy = 0.18 + daylight * 0.58
        world_environment.fog_light_color = Color(0.055, 0.075, 0.13).lerp(Color(0.68, 0.74, 0.82), daylight)
    var lights_on := daylight < 0.22
    for streetlight in streetlight_lights:
        if is_instance_valid(streetlight):
            streetlight.light_energy = 1.35 if lights_on else 0.0

func _make_lamp(position: Vector3) -> void:
    _make_box(self, position + Vector3(0, 3.2, 0), Vector3(0.18, 6.4, 0.18), Color(0.12, 0.13, 0.14), false, "LampPost")
    _make_box(self, position + Vector3(0, 6.35, -0.6), Vector3(1.3, 0.18, 0.3), Color(0.95, 0.82, 0.53), false, "LampHead")
    var streetlight := OmniLight3D.new()
    streetlight.name = "StreetlightGlow"
    streetlight.position = position + Vector3(0, 6.0, -0.6)
    streetlight.light_color = Color(1.0, 0.78, 0.48)
    streetlight.light_energy = 0.0
    streetlight.omni_range = 13.0
    streetlight.shadow_enabled = false
    add_child(streetlight)
    streetlight_lights.append(streetlight)



func _build_job_sites() -> void:
    var sites := [
        {"name": "Corner Store Clerk", "pos": Vector3(17, 0, 11.5), "pay": 85, "color": Color(0.96, 0.72, 0.18)},
        {"name": "Barber Assistant", "pos": Vector3(-17, 0, 11.5), "pay": 110, "color": Color(0.20, 0.68, 0.95)},
        {"name": "Grill Cook", "pos": Vector3(17, 0, -22.5), "pay": 125, "color": Color(0.95, 0.38, 0.16)},
        {"name": "Record Shop", "pos": Vector3(-17, 0, -22.5), "pay": 100, "color": Color(0.72, 0.45, 0.95)}
    ]
    for site in sites:
        var marker := MeshInstance3D.new()
        var ring := CylinderMesh.new()
        ring.top_radius = 0.85
        ring.bottom_radius = 0.85
        ring.height = 0.08
        marker.mesh = ring
        marker.position = site["pos"] + Vector3(0, 0.12, 0)
        var mat := StandardMaterial3D.new()
        mat.albedo_color = site["color"]
        mat.emission_enabled = true
        mat.emission = site["color"]
        marker.material_override = mat
        add_child(marker)
        var sign := Label3D.new()
        sign.text = "WORK  $%d" % int(site["pay"])
        sign.position = site["pos"] + Vector3(0, 2.3, 0)
        sign.font_size = 36
        sign.pixel_size = 0.014
        sign.modulate = site["color"]
        add_child(sign)
        job_sites.append(site)

func _find_nearest_job() -> void:
    nearby_job = -1
    if in_car:
        return
    var best := 4.8
    for i in range(job_sites.size()):
        var distance := player.global_position.distance_to(job_sites[i]["pos"])
        if distance < best:
            best = distance
            nearby_job = i

func _spawn_pedestrians() -> void:
    var outfits := [Color(0.15, 0.24, 0.42), Color(0.45, 0.16, 0.12), Color(0.18, 0.34, 0.22), Color(0.34, 0.25, 0.40), Color(0.62, 0.42, 0.18)]
    var starts := [Vector3(4, 0, 13), Vector3(-5, 0, -13), Vector3(13, 0, 5), Vector3(-13, 0, -5), Vector3(5, 0, 25), Vector3(-25, 0, 5)]
    for i in range(starts.size()):
        var npc := CharacterBody3D.new()
        npc.name = "Pedestrian_%02d" % i
        npc.position = starts[i]
        npc.motion_mode = CharacterBody3D.MOTION_MODE_GROUNDED
        npc.floor_snap_length = 0.22
        npc.safe_margin = 0.035
        add_child(npc)
        var npc_collision := CollisionShape3D.new()
        var npc_capsule := CapsuleShape3D.new()
        npc_capsule.radius = 0.31
        npc_capsule.height = 1.78
        npc_collision.shape = npc_capsule
        npc_collision.position.y = 0.89
        npc.add_child(npc_collision)
        var body := MeshInstance3D.new()
        var body_mesh := CapsuleMesh.new()
        body_mesh.radius = 0.34
        body_mesh.height = 1.55
        body.mesh = body_mesh
        body.position.y = 1.02
        var body_mat := StandardMaterial3D.new()
        body_mat.albedo_color = outfits[i % outfits.size()]
        body_mat.roughness = 0.88
        body.material_override = body_mat
        npc.add_child(body)
        var head := MeshInstance3D.new()
        var head_mesh := SphereMesh.new()
        head_mesh.radius = 0.25
        head_mesh.height = 0.5
        head.mesh = head_mesh
        head.position.y = 1.98
        var skin := StandardMaterial3D.new()
        var skin_colors := [Color(0.32, 0.19, 0.13), Color(0.48, 0.30, 0.21), Color(0.67, 0.46, 0.32), Color(0.82, 0.65, 0.49)]
        skin.albedo_color = skin_colors[i % skin_colors.size()]
        head.material_override = skin
        npc.add_child(head)
        var target: Vector3 = starts[(i + 2) % starts.size()]
        npcs.append({"node": npc, "body": body, "head": head, "target": target, "speed": 1.0 + float(i % 3) * 0.25, "health": 100.0, "animation_player": null, "visual": null})

func _update_pedestrians(delta: float) -> void:
    for i in range(npcs.size()):
        var data: Dictionary = npcs[i]
        var npc: CharacterBody3D = data["node"] as CharacterBody3D
        if not is_instance_valid(npc):
            continue
        var target: Vector3 = data["target"]
        var direction: Vector3 = target - npc.global_position
        direction.y = 0.0
        if direction.length() < 1.2:
            data["target"] = Vector3(randf_range(-24, 24), 0, randf_range(-24, 24))
            data["speed"] = randf_range(1.15, 1.8)
            npcs[i] = data
            npc.velocity.x = 0.0
            npc.velocity.z = 0.0
        else:
            var step: Vector3 = direction.normalized()
            npc.velocity.x = step.x * float(data["speed"])
            npc.velocity.z = step.z * float(data["speed"])
            if npc.is_on_floor():
                npc.velocity.y = 0.0
            else:
                npc.velocity.y -= GRAVITY * delta
            npc.rotation.y = atan2(-step.x, -step.z)
            var npc_animation: AnimationPlayer = data.get("animation_player") as AnimationPlayer
            _set_character_animation(npc_animation, "walk")
        npc.move_and_slide()
        # If a building or another solid object blocks the route, choose a
        # nearby detour instead of leaving the pedestrian pushing into a wall.
        if npc.get_slide_collision_count() > 0:
            var collision := npc.get_last_slide_collision()
            if collision and absf(collision.get_normal().y) < 0.65:
                var normal := collision.get_normal()
                var side := Vector3(-normal.z, 0.0, normal.x)
                var detour := npc.global_position + normal * 5.0 + side * randf_range(-7.0, 7.0)
                detour.x = clampf(detour.x, -26.0, 26.0)
                detour.z = clampf(detour.z, -26.0, 26.0)
                data["target"] = detour
                npcs[i] = data


func _start_remote_asset_pipeline() -> void:
    var cache_directory := ProjectSettings.globalize_path("user://carolina_assets")
    DirAccess.make_dir_recursive_absolute(cache_directory)
    remote_asset_loads_total = city_asset_urls.size()
    remote_asset_loads_completed = 0
    remote_asset_loads_failed = 0
    remote_asset_load_failures.clear()
    remote_asset_loads_finished.clear()
    for asset_key in city_asset_urls.keys():
        _load_remote_asset(str(asset_key), str(city_asset_urls[asset_key]))
    _update_loading_progress()


func _mark_asset_load_complete(asset_key: String) -> void:
    if remote_asset_loads_finished.has(asset_key):
        return
    remote_asset_loads_finished[asset_key] = true
    remote_asset_loads_completed += 1
    _update_loading_progress()


func _mark_asset_load_failed(asset_key: String, reason: String) -> void:
    if remote_asset_loads_finished.has(asset_key):
        return
    remote_asset_loads_finished[asset_key] = true
    remote_asset_loads_failed += 1
    remote_asset_load_failures[asset_key] = reason
    push_warning("Asset %s failed: %s" % [asset_key, reason])
    _update_loading_progress()


func _update_loading_progress() -> void:
    var finished_count: int = remote_asset_loads_completed + remote_asset_loads_failed
    var all_finished: bool = remote_asset_loads_total > 0 and finished_count >= remote_asset_loads_total

    if is_instance_valid(load_progress_bar):
        load_progress_bar.max_value = maxf(1.0, float(remote_asset_loads_total))
        load_progress_bar.value = finished_count

    if is_instance_valid(load_progress_label):
        if all_finished:
            if remote_asset_loads_failed == 0:
                load_progress_label.text = "CITY READY  •  ALL MODELS LOADED"
            else:
                load_progress_label.text = "%d MODELS UNAVAILABLE  •  USING BUILT-IN FALLBACKS" % remote_asset_loads_failed
        else:
            load_progress_label.text = "CITY MODELS %d / %d  •  YOU CAN PLAY NOW" % [finished_count, remote_asset_loads_total]

    # Never hold the player at the title screen while optional network assets
    # download. The built-in collision-safe world and character are ready first;
    # downloaded models replace their fallbacks as each asset finishes.
    if is_instance_valid(start_game_button):
        start_game_button.disabled = false
        start_game_button.text = "START NEW GAME" if all_finished and remote_asset_loads_failed == 0 else "PLAY NOW"

    if is_instance_valid(continue_button):
        continue_button.disabled = not FileAccess.file_exists("user://carolina_cowboys_save.cfg")

func _load_remote_asset(asset_key: String, url: String) -> void:
    var cache_path := "user://carolina_assets/%s.glb" % asset_key
    if FileAccess.file_exists(cache_path):
        var cached_file := FileAccess.open(cache_path, FileAccess.READ)
        if cached_file:
            var cached_bytes: PackedByteArray = cached_file.get_buffer(cached_file.get_length())
            cached_file.close()
            if _register_remote_asset(asset_key, cached_bytes):
                _mark_asset_load_complete(asset_key)
                return
    var request_node := HTTPRequest.new()
    request_node.name = "AssetRequest_%s" % asset_key
    request_node.timeout = 30.0
    request_node.max_redirects = 8
    add_child(request_node)
    request_node.request_completed.connect(_on_remote_asset_downloaded.bind(asset_key, cache_path, request_node))
    remote_asset_requests[asset_key] = request_node
    var request_error: Error = request_node.request(url)
    if request_error != OK:
        push_warning("Could not start asset download for %s: %s" % [asset_key, request_error])
        remote_asset_requests.erase(asset_key)
        request_node.queue_free()
        _mark_asset_load_failed(asset_key, "request could not start (%s)" % request_error)

func _on_remote_asset_downloaded(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray, asset_key: String, cache_path: String, request_node: HTTPRequest) -> void:
    remote_asset_requests.erase(asset_key)
    if is_instance_valid(request_node):
        request_node.queue_free()
    if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or body.size() < 16:
        _mark_asset_load_failed(asset_key, "download failed (HTTP %d, result %d)" % [response_code, result])
        return
    if body.slice(0, 4).get_string_from_ascii() != "glTF":
        _mark_asset_load_failed(asset_key, "response was not a GLB file")
        return
    var cache_file := FileAccess.open(cache_path, FileAccess.WRITE)
    if cache_file:
        cache_file.store_buffer(body)
        cache_file.close()
    if _register_remote_asset(asset_key, body):
        _mark_asset_load_complete(asset_key)
    else:
        _mark_asset_load_failed(asset_key, "GLB parsing, scene generation, or packing failed")

func _register_remote_asset(asset_key: String, bytes: PackedByteArray) -> bool:
    if bytes.size() < 16 or bytes.slice(0, 4).get_string_from_ascii() != "glTF":
        return false
    var document := GLTFDocument.new()
    var state := GLTFState.new()
    var parse_error: Error = document.append_from_buffer(bytes, "", state)
    if parse_error != OK:
        push_warning("Could not import GLB %s: %s" % [asset_key, parse_error])
        return false
    var generated_scene := document.generate_scene(state)
    if generated_scene == null:
        push_warning("GLB %s did not generate a scene." % asset_key)
        return false
    var packed_scene := PackedScene.new()
    _assign_scene_owner(generated_scene, generated_scene)
    var pack_error: Error = packed_scene.pack(generated_scene)
    generated_scene.free()
    if pack_error != OK:
        push_warning("Could not pack GLB %s: %s" % [asset_key, pack_error])
        return false
    remote_asset_scenes[asset_key] = packed_scene
    if asset_key in ["city_building", "realistic_house", "red_brick_cottage"]:
        _replace_city_buildings()
    elif asset_key.begins_with("pedestrian_"):
        _apply_realistic_characters()
    return true

func _replace_city_buildings() -> void:
    if city_building_specs.is_empty():
        return

    # Build the replacement set first. This keeps the existing blockout visible
    # until each imported model has usable geometry and a correctly fitted collider.
    var replacement_roots: Array[Node3D] = []
    for spec in city_building_specs:
        var kind: String = str(spec["kind"])
        if not remote_asset_scenes.has(kind):
            if remote_asset_scenes.has("city_building"):
                kind = "city_building"
            elif remote_asset_scenes.has("realistic_house"):
                kind = "realistic_house"
            elif remote_asset_scenes.has("red_brick_cottage"):
                kind = "red_brick_cottage"
            else:
                continue

        var packed: PackedScene = remote_asset_scenes[kind]
        var model := packed.instantiate() as Node3D
        if model == null:
            continue

        var model_bounds: AABB = _get_model_local_bounds(model)
        if model_bounds.size.x <= 0.001 or model_bounds.size.y <= 0.001 or model_bounds.size.z <= 0.001:
            push_warning("Skipping city asset with invalid mesh bounds: %s" % kind)
            model.free()
            continue

        var target_width: float = float(spec["width"])
        var target_depth: float = float(spec["depth"])
        var target_height: float = float(spec["height"])
        # Preserve each asset's proportions. Fit its real mesh bounds inside
        # the lot envelope instead of guessing scale from the asset filename.
        var fit_scale: float = minf(
            target_height / model_bounds.size.y,
            minf(target_width / model_bounds.size.x, target_depth / model_bounds.size.z)
        )
        fit_scale = clampf(fit_scale, 0.001, 100.0)
        var fitted_size: Vector3 = model_bounds.size * fit_scale

        var root := StaticBody3D.new()
        root.name = "CityBuilding_" + kind
        root.position = spec["position"]
        root.rotation.y = float(spec["yaw"])
        model.scale = Vector3.ONE * fit_scale
        model.position = Vector3(
            -(model_bounds.position.x + model_bounds.size.x * 0.5) * fit_scale,
            -model_bounds.position.y * fit_scale,
            -(model_bounds.position.z + model_bounds.size.z * 0.5) * fit_scale
        )
        root.add_child(model)

        var collision := CollisionShape3D.new()
        var collision_shape := BoxShape3D.new()
        collision_shape.size = fitted_size
        collision.shape = collision_shape
        collision.position.y = fitted_size.y * 0.5
        root.add_child(collision)
        replacement_roots.append(root)

    if replacement_roots.is_empty():
        push_warning("No city building assets produced valid geometry; keeping current blockout.")
        return

    for old_root in city_building_roots:
        if is_instance_valid(old_root):
            old_root.queue_free()
    city_building_roots.clear()
    for old_root in remote_city_roots:
        if is_instance_valid(old_root):
            old_root.queue_free()
    remote_city_roots.clear()

    for replacement_root in replacement_roots:
        add_child(replacement_root)
        remote_city_roots.append(replacement_root)


func _get_model_local_bounds(model: Node3D) -> AABB:
    var combined_bounds := AABB()
    var has_bounds := false
    var inverse_root: Transform3D = model.global_transform.affine_inverse()
    var mesh_nodes: Array[MeshInstance3D] = []
    _collect_character_meshes(model, mesh_nodes)
    for mesh_node in mesh_nodes:
        if mesh_node.mesh == null:
            continue
        var relative_transform: Transform3D = inverse_root * mesh_node.global_transform
        var mesh_bounds: AABB = _transform_character_bounds(mesh_node.get_aabb(), relative_transform)
        if not has_bounds:
            combined_bounds = mesh_bounds
            has_bounds = true
        else:
            combined_bounds = combined_bounds.merge(mesh_bounds)
    return combined_bounds

func _apply_realistic_characters() -> void:
    _refresh_player_character()
    for index in range(npcs.size()):
        var data: Dictionary = npcs[index]
        var preferred_key := "pedestrian_female" if index % 2 == 1 else "pedestrian_male"
        var asset_key := preferred_key
        if not remote_asset_scenes.has(asset_key):
            asset_key = "pedestrian_male" if remote_asset_scenes.has("pedestrian_male") else "pedestrian_female"
        if not remote_asset_scenes.has(asset_key) or str(data.get("asset_key", "")) == asset_key:
            continue
        var npc_node: Node3D = data["node"]
        if not is_instance_valid(npc_node):
            continue
        var previous_visual: Node3D = data.get("visual") as Node3D
        if is_instance_valid(previous_visual):
            previous_visual.queue_free()
        var npc_scene: PackedScene = remote_asset_scenes[asset_key]
        var npc_visual := npc_scene.instantiate() as Node3D
        if npc_visual == null:
            continue
        npc_visual.name = "RealisticPedestrian"
        npc_node.add_child(npc_visual)
        _fit_character_model(npc_visual, 1.68)
        var body_mesh: MeshInstance3D = data["body"]
        var head_mesh: MeshInstance3D = data["head"]
        if is_instance_valid(body_mesh):
            body_mesh.visible = false
        if is_instance_valid(head_mesh):
            head_mesh.visible = false
        data["visual"] = npc_visual
        data["asset_key"] = asset_key
        data["animation_player"] = _find_animation_player(npc_visual)
        npcs[index] = data

func _assign_scene_owner(node: Node, scene_root: Node) -> void:
    for child in node.get_children():
        child.owner = scene_root
        _assign_scene_owner(child, scene_root)

func _fit_character_model(model: Node3D, target_height: float) -> void:
    if not is_instance_valid(model) or target_height <= 0.0:
        return
    var combined_bounds := AABB()
    var has_bounds := false
    var inverse_root := model.global_transform.affine_inverse()
    var mesh_nodes: Array[MeshInstance3D] = []
    _collect_character_meshes(model, mesh_nodes)
    for mesh_node in mesh_nodes:
        if mesh_node.mesh == null:
            continue
        var relative_transform: Transform3D = inverse_root * mesh_node.global_transform
        var mesh_bounds: AABB = _transform_character_bounds(mesh_node.get_aabb(), relative_transform)
        if not has_bounds:
            combined_bounds = mesh_bounds
            has_bounds = true
        else:
            combined_bounds = combined_bounds.merge(mesh_bounds)
    if not has_bounds or combined_bounds.size.y <= 0.001:
        push_warning("Character model has no usable mesh bounds: %s" % model.name)
        return
    var uniform_scale: float = target_height / combined_bounds.size.y
    uniform_scale = clampf(uniform_scale, 0.0001, 10.0)
    var bounds_center: Vector3 = combined_bounds.position + combined_bounds.size * 0.5
    model.scale = Vector3.ONE * uniform_scale
    model.position = Vector3(
        -bounds_center.x * uniform_scale,
        -combined_bounds.position.y * uniform_scale,
        -bounds_center.z * uniform_scale
    )


func _transform_character_bounds(source_bounds: AABB, transform: Transform3D) -> AABB:
    var first_corner := transform * source_bounds.position
    var transformed_bounds := AABB(first_corner, Vector3.ZERO)
    for x in range(2):
        for y in range(2):
            for z in range(2):
                var corner := source_bounds.position + Vector3(
                    source_bounds.size.x * float(x),
                    source_bounds.size.y * float(y),
                    source_bounds.size.z * float(z)
                )
                transformed_bounds = transformed_bounds.expand(transform * corner)
    return transformed_bounds


func _collect_character_meshes(node: Node, output: Array[MeshInstance3D]) -> void:
    for child in node.get_children():
        if child is MeshInstance3D:
            output.append(child as MeshInstance3D)
        _collect_character_meshes(child, output)


func _find_animation_player(root: Node) -> AnimationPlayer:
    for child in root.get_children():
        if child is AnimationPlayer:
            return child as AnimationPlayer
        var nested := _find_animation_player(child)
        if nested:
            return nested
    return null

func _set_character_animation(animation_player: AnimationPlayer, requested: String) -> void:
    if not is_instance_valid(animation_player):
        return
    for animation_name in animation_player.get_animation_list():
        var lowered: String = animation_name.to_lower()
        if requested == "idle" and lowered.contains("idle"):
            if animation_player.current_animation != animation_name:
                animation_player.play(animation_name)
            return
        if requested == "walk" and lowered.contains("walk"):
            if animation_player.current_animation != animation_name:
                animation_player.play(animation_name)
            return
        if requested == "run" and lowered.contains("run"):
            if animation_player.current_animation != animation_name:
                animation_player.play(animation_name)
            return
    if requested == "idle" and animation_player.is_playing():
        animation_player.stop()

func _build_police() -> void:
    police_officer = Node3D.new()
    police_officer.name = "PoliceOfficer"
    police_officer.position = Vector3(-34, 0, 0)
    add_child(police_officer)
    var uniform := _make_capsule_part(police_officer, Vector3(0, 1.05, 0), 0.34, 1.45, Color(0.035, 0.075, 0.16), "Uniform")
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.22
    head_mesh.height = 0.44
    head.mesh = head_mesh
    head.position.y = 1.98
    head.material_override = _mat(Color(0.42, 0.28, 0.20), 0.8)
    police_officer.add_child(head)
    _make_box(police_officer, Vector3(0, 1.76, 0), Vector3(0.52, 0.12, 0.40), Color(0.025, 0.045, 0.10), false, "PoliceCap")
    var badge := _make_box(police_officer, Vector3(0.20, 1.30, -0.31), Vector3(0.10, 0.14, 0.025), Color(0.88, 0.70, 0.24), false, "Badge")
    _make_box(self, Vector3(-34, 0.65, -4), Vector3(2.1, 1.2, 4.4), Color(0.035, 0.07, 0.15), false, "PoliceCruiser")
    _make_box(self, Vector3(-34, 1.32, -4), Vector3(1.65, 0.32, 1.9), Color(0.12, 0.17, 0.22), false, "PoliceCruiserGlass")
    _make_box(self, Vector3(-34, 1.55, -4), Vector3(0.9, 0.14, 0.25), Color(0.85, 0.08, 0.06), false, "PoliceLightRed")
    _make_box(self, Vector3(-34, 1.55, -3.72), Vector3(0.9, 0.14, 0.25), Color(0.08, 0.22, 0.95), false, "PoliceLightBlue")

func _update_police(delta: float) -> void:
    arrest_immunity = maxf(0.0, arrest_immunity - delta)
    if wanted_level <= 0 or not is_instance_valid(police_officer):
        return
    wanted_timer = maxf(0.0, wanted_timer - delta)
    var target_position: Vector3 = player.global_position
    if in_car:
        target_position = car_position
    var chase_direction: Vector3 = target_position - police_officer.global_position
    chase_direction.y = 0.0
    if chase_direction.length() > 1.6:
        var step := chase_direction.normalized()
        police_officer.position += step * (police_speed + float(wanted_level) * 0.45) * delta
        police_officer.rotation.y = atan2(-step.x, -step.z)
    elif arrest_immunity <= 0.0:
        var fine := mini(cash, 150 * wanted_level)
        cash -= fine
        wanted_level = 0
        wanted_timer = 0.0
        arrest_immunity = 8.0
        police_officer.position = Vector3(-34, 0, 0)
        if in_car:
            in_car = false
            car_speed = 0.0
            player.global_position = car_position + Vector3(2.5, 0.2, 0)
        player.global_position = Vector3(0, 1.0, 28)
        player.velocity = Vector3.ZERO
        _save_game(false)
        _status("ARRESTED — $%d fine paid" % fine)
        return
    if wanted_timer <= 0.0:
        wanted_level = maxi(0, wanted_level - 1)
        wanted_timer = 75.0 if wanted_level > 0 else 0.0

func _build_storefronts() -> void:
    var shops := [
        {"p": Vector3(17.0, 0, 17.0), "name": "CORNER STORE", "color": Color(0.72, 0.28, 0.12)},
        {"p": Vector3(-17.0, 0, 17.0), "name": "BARBER SHOP", "color": Color(0.12, 0.24, 0.48)},
        {"p": Vector3(17.0, 0, -17.0), "name": "CAROLINA GRILL", "color": Color(0.62, 0.34, 0.12)},
        {"p": Vector3(-17.0, 0, -17.0), "name": "RECORDS", "color": Color(0.28, 0.20, 0.38)}
    ]
    for shop in shops:
        var p: Vector3 = shop["p"]
        var accent: Color = shop["color"]
        var shop_asset_path := "res://assets/models/market.glb" if str(shop["name"]) == "CORNER STORE" else "res://assets/models/corner_shop.glb"
        var imported_shop := _spawn_asset(self, shop_asset_path, p, Vector3(4.5, 4.5, 4.5))
        if imported_shop == null:
            _make_box(self, p + Vector3(0, 2.2, 0), Vector3(11.0, 4.4, 8.0), Color(0.30, 0.31, 0.32), true, "StoreBuilding")
            _make_box(self, p + Vector3(0, 1.55, -4.06), Vector3(8.2, 2.1, 0.10), Color(0.10, 0.19, 0.23), false, "StoreGlass")
            _make_box(self, p + Vector3(0, 3.25, -4.12), Vector3(8.7, 0.72, 0.18), accent, false, "StoreSign")
            _make_box(self, p + Vector3(-4.45, 1.65, -4.12), Vector3(0.12, 2.5, 0.16), Color(0.76, 0.72, 0.62), false, "StoreFrame")
            _make_box(self, p + Vector3(4.45, 1.65, -4.12), Vector3(0.12, 2.5, 0.16), Color(0.76, 0.72, 0.62), false, "StoreFrame")
            _make_box(self, p + Vector3(2.75, 1.25, -4.2), Vector3(1.15, 2.1, 0.20), Color(0.20, 0.24, 0.25), false, "StoreDoor")
            _make_box(self, p + Vector3(0, 0.12, -5.3), Vector3(12.0, 0.22, 2.0), Color(0.48, 0.47, 0.43), false, "StoreEntry")
        else:
            # Imported storefronts are visual-only GLBs; give each a reliable
            # gameplay collider so players and vehicles cannot pass through it.
            var shop_collision_body := StaticBody3D.new()
            shop_collision_body.name = "StorefrontCollision"
            shop_collision_body.position = p + Vector3(0.0, 2.5, 0.0)
            var shop_collision := CollisionShape3D.new()
            var shop_collision_shape := BoxShape3D.new()
            shop_collision_shape.size = Vector3(11.0, 5.0, 8.0)
            shop_collision.shape = shop_collision_shape
            shop_collision_body.add_child(shop_collision)
            add_child(shop_collision_body)
        var label := Label3D.new()
        label.text = str(shop["name"])
        label.position = p + Vector3(0, 3.23, -4.25)
        label.font_size = 48
        label.pixel_size = 0.012
        label.modulate = Color.WHITE
        label.outline_size = 8
        add_child(label)

func _build_traffic_lights() -> void:
    for corner in [Vector3(-9.0, 0, -9.0), Vector3(9.0, 0, 9.0)]:
        _make_box(self, corner + Vector3(0, 3.0, 0), Vector3(0.16, 6.0, 0.16), Color(0.10, 0.11, 0.12), false, "SignalPole")
        _make_box(self, corner + Vector3(0, 5.35, -0.42), Vector3(0.48, 1.12, 0.38), Color(0.045, 0.05, 0.055), false, "SignalHousing")
        for i in range(3):
            var lens := MeshInstance3D.new()
            var sphere := SphereMesh.new()
            sphere.radius = 0.13
            sphere.height = 0.26
            lens.mesh = sphere
            lens.position = corner + Vector3(0, 5.72 - float(i) * 0.36, -0.64)
            var color: Color = [Color(0.9, 0.08, 0.05), Color(0.95, 0.58, 0.05), Color(0.08, 0.72, 0.22)][i]
            lens.material_override = _mat(color, 0.25)
            add_child(lens)

func _build_crosswalks() -> void:
    for i in range(7):
        var offset := -6.0 + float(i) * 2.0
        _make_box(self, Vector3(offset, 0.055, 10.0), Vector3(1.15, 0.035, 3.8), Color(0.88, 0.87, 0.80), false, "CrosswalkStripe")
        _make_box(self, Vector3(10.0, 0.055, offset), Vector3(3.8, 0.035, 1.15), Color(0.88, 0.87, 0.80), false, "CrosswalkStripe")

func _load_game() -> void:
    var config := ConfigFile.new()
    var error := config.load("user://carolina_cowboys_save.cfg")
    if error != OK:
        return
    cash = int(config.get_value("player", "cash", cash))
    bank_balance = int(config.get_value("player", "bank_balance", bank_balance))
    var px: float = float(config.get_value("player", "x", saved_player_position.x))
    var py: float = float(config.get_value("player", "y", saved_player_position.y))
    var pz: float = float(config.get_value("player", "z", saved_player_position.z))
    saved_player_position = Vector3(px, maxf(py, 1.0), pz)
    var cx: float = float(config.get_value("vehicle", "x", saved_car_position.x))
    var cy: float = float(config.get_value("vehicle", "y", saved_car_position.y))
    var cz: float = float(config.get_value("vehicle", "z", saved_car_position.z))
    saved_car_position = Vector3(cx, cy, cz)
    car_yaw = float(config.get_value("vehicle", "yaw", car_yaw))
    job_cooldown = maxf(0.0, float(config.get_value("player", "job_cooldown", 0.0)))
    game_time_hours = fposmod(float(config.get_value("world", "game_time_hours", game_time_hours)), 24.0)
    wanted_level = clampi(int(config.get_value("player", "wanted_level", 0)), 0, 5)
    player_health = clampf(float(config.get_value("player", "health", 100.0)), 0.0, 100.0)
    hunger = clampf(float(config.get_value("player", "hunger", 100.0)), 0.0, 100.0)
    thirst = clampf(float(config.get_value("player", "thirst", 100.0)), 0.0, 100.0)
    business_owned = bool(config.get_value("business", "corner_store_owned", false))
    business_income_timer = maxf(0.0, float(config.get_value("business", "income_timer", 0.0)))
    var saved_character: String = str(config.get_value("player", "character", "pedestrian_male"))
    selected_character_key = saved_character if saved_character in ["pedestrian_male", "pedestrian_female"] else "pedestrian_male"

func _save_game(show_feedback: bool = true) -> void:
    var config := ConfigFile.new()
    config.set_value("player", "cash", cash)
    config.set_value("player", "character", selected_character_key)
    config.set_value("player", "bank_balance", bank_balance)
    config.set_value("player", "job_cooldown", job_cooldown)
    config.set_value("world", "game_time_hours", game_time_hours)
    config.set_value("player", "wanted_level", wanted_level)
    config.set_value("player", "health", player_health)
    config.set_value("player", "hunger", hunger)
    config.set_value("player", "thirst", thirst)
    config.set_value("business", "corner_store_owned", business_owned)
    config.set_value("business", "income_timer", business_income_timer)
    var save_position := saved_player_position
    if is_instance_valid(player):
        save_position = player.global_position
    if in_car:
        save_position = car_position + Vector3(2.5, 0.2, 0.0)
    config.set_value("player", "x", save_position.x)
    config.set_value("player", "y", save_position.y)
    config.set_value("player", "z", save_position.z)
    config.set_value("vehicle", "x", car_position.x)
    config.set_value("vehicle", "y", car_position.y)
    config.set_value("vehicle", "z", car_position.z)
    config.set_value("vehicle", "yaw", car_yaw)
    var error := config.save("user://carolina_cowboys_save.cfg")
    if show_feedback:
        if error == OK:
            _status("Game saved")
        else:
            _status("Save failed: %s" % error)

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
        _save_game(false)


func _build_bank() -> void:
    var bank_position := Vector3(45.0, 0.0, 45.0)
    _make_box(self, bank_position + Vector3(0, 3.0, 0), Vector3(16, 6, 11), Color(0.24, 0.28, 0.34), true, "CarolinaBank")
    _make_box(self, bank_position + Vector3(0, 5.2, -5.62), Vector3(16.2, 1.0, 0.22), Color(0.78, 0.68, 0.42), false, "BankSign")
    var sign := Label3D.new()
    sign.text = "CAROLINA COMMUNITY BANK"
    sign.position = bank_position + Vector3(0, 5.15, -5.8)
    sign.font_size = 42
    sign.pixel_size = 0.012
    sign.modulate = Color(1.0, 0.91, 0.68)
    add_child(sign)
    _make_box(self, bank_position + Vector3(-4.0, 1.2, -5.75), Vector3(1.4, 2.4, 0.18), Color(0.12, 0.18, 0.22), false, "BankDoor")
    _make_box(self, bank_position + Vector3(4.0, 1.7, -5.75), Vector3(2.0, 2.8, 0.18), Color(0.18, 0.42, 0.50), false, "BankWindow")
    _make_box(self, bank_position + Vector3(6.0, 1.4, -6.3), Vector3(1.1, 1.8, 0.8), Color(0.12, 0.17, 0.20), true, "ATM")
    var atm_label := Label3D.new()
    atm_label.text = "ATM"
    atm_label.position = bank_position + Vector3(6.0, 2.7, -6.4)
    atm_label.font_size = 34
    atm_label.pixel_size = 0.012
    atm_label.modulate = Color(0.5, 0.95, 0.85)
    add_child(atm_label)

func _use_bank() -> void:
    if in_car or player.global_position.distance_to(Vector3(45.0, 0.0, 45.0)) > 12.0:
        _status("Go to Carolina Community Bank to use the ATM")
        return
    if cash > 0:
        bank_balance += cash
        _status("Deposited $%d into your bank" % cash)
        cash = 0
    elif bank_balance > 0:
        var withdrawal := mini(bank_balance, 500)
        bank_balance -= withdrawal
        cash += withdrawal
        _status("Withdrew $%d from your bank" % withdrawal)
    else:
        _status("Your bank account is empty")
    _save_game(false)
