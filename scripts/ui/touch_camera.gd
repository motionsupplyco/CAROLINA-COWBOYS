class_name CarolinaTouchCamera
extends Node

var camera_pivot: Node3D
var look_finger: int = -1
var previous_look: Vector2 = Vector2.ZERO
var touch_start_ratio: float = 0.42
var yaw_sensitivity: float = 0.006
var pitch_sensitivity: float = 0.004
var min_pitch: float = -0.85
var max_pitch: float = 0.25

func configure(target_pivot: Node3D) -> void:
    camera_pivot = target_pivot

func _unhandled_input(event: InputEvent) -> void:
    if not is_instance_valid(camera_pivot):
        return
    if event is InputEventScreenTouch:
        if event.pressed and look_finger == -1 and event.position.x > get_viewport().get_visible_rect().size.x * touch_start_ratio:
            look_finger = event.index
            previous_look = event.position
        elif not event.pressed and event.index == look_finger:
            look_finger = -1
    elif event is InputEventScreenDrag and event.index == look_finger:
        var movement: Vector2 = event.position - previous_look
        previous_look = event.position
        camera_pivot.rotation.y -= movement.x * yaw_sensitivity
        camera_pivot.rotation.x = clampf(camera_pivot.rotation.x - movement.y * pitch_sensitivity, min_pitch, max_pitch)
    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        camera_pivot.rotation.y -= event.relative.x * yaw_sensitivity
        camera_pivot.rotation.x = clampf(camera_pivot.rotation.x - event.relative.y * pitch_sensitivity, min_pitch, max_pitch)
