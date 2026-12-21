extends SceneTree

const ASSET_PATHS: Array[String] = [
    "res://assets/ci_verify/city_building.glb",
    "res://assets/ci_verify/realistic_house.glb",
    "res://assets/ci_verify/red_brick_cottage.glb",
    "res://assets/ci_verify/pedestrian_male.glb",
    "res://assets/ci_verify/pedestrian_female.glb"
]

func _initialize() -> void:
    call_deferred("_verify_assets")

func _verify_assets() -> void:
    for asset_path in ASSET_PATHS:
        var file := FileAccess.open(asset_path, FileAccess.READ)
        if file == null:
            push_error("Missing downloaded model: " + asset_path)
            quit(1)
            return
        var bytes: PackedByteArray = file.get_buffer(file.get_length())
        file.close()
        var document := GLTFDocument.new()
        var state := GLTFState.new()
        var parse_error: Error = document.append_from_buffer(bytes, "", state)
        if parse_error != OK:
            push_error("Godot could not parse " + asset_path + ": " + str(parse_error))
            quit(1)
            return
        var generated := document.generate_scene(state)
        if generated == null:
            push_error("Godot generated no scene for " + asset_path)
            quit(1)
            return
        _assign_scene_owner(generated, generated)
        var packed := PackedScene.new()
        var pack_error: Error = packed.pack(generated)
        generated.free()
        if pack_error != OK:
            push_error("Godot could not pack " + asset_path + ": " + str(pack_error))
            quit(1)
            return
        var instantiated := packed.instantiate()
        if instantiated == null:
            push_error("Godot could not instantiate packed model: " + asset_path)
            quit(1)
            return
        var mesh_count := _count_meshes(instantiated)
        if mesh_count == 0:
            push_error("Packed model contains no mesh instances: " + asset_path)
            instantiated.free()
            quit(1)
            return
        if asset_path.contains("pedestrian_"):
            var animation_player := _find_animation_player(instantiated)
            if animation_player == null or animation_player.get_animation_list().size() < 2:
                push_error("Packed rigged character is missing its walk/run animation clips: " + asset_path)
                instantiated.free()
                quit(1)
                return
        print("Verified packed GLB: ", asset_path, " | meshes: ", mesh_count)
        instantiated.free()
    print("All five high-detail CC0 GLB assets imported successfully.")
    quit(0)

func _count_meshes(node: Node) -> int:
    var total := 1 if node is MeshInstance3D else 0
    for child in node.get_children():
        total += _count_meshes(child)
    return total

func _find_animation_player(node: Node) -> AnimationPlayer:
    for child in node.get_children():
        if child is AnimationPlayer:
            return child as AnimationPlayer
        var nested := _find_animation_player(child)
        if nested:
            return nested
    return null

func _assign_scene_owner(node: Node, scene_root: Node) -> void:
    for child in node.get_children():
        child.owner = scene_root
        _assign_scene_owner(child, scene_root)

