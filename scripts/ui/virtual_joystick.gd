class_name CarolinaVirtualJoystick
extends Control

    var value: Vector2 = Vector2.ZERO
    var knob_position: Vector2 = Vector2.ZERO
    var active_touch: int = -1
    var mouse_active: bool = false
    const JOYSTICK_RADIUS: float = 62.0

    func _ready() -> void:
        custom_minimum_size = Vector2(160, 160)
        mouse_filter = Control.MOUSE_FILTER_STOP
        queue_redraw()

    func _gui_input(event: InputEvent) -> void:
        if event is InputEventScreenTouch:
            if event.pressed and active_touch == -1:
                active_touch = event.index
                _update_stick(event.position)
            elif not event.pressed and event.index == active_touch:
                active_touch = -1
                _reset_stick()
        elif event is InputEventScreenDrag and event.index == active_touch:
            _update_stick(event.position)
        elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
            mouse_active = event.pressed
            if mouse_active:
                _update_stick(event.position)
            else:
                _reset_stick()
        elif event is InputEventMouseMotion and mouse_active:
            _update_stick(event.position)

    func _update_stick(local_position: Vector2) -> void:
        # Control GUI input positions are already local to this joystick.
        # Subtracting global_position here made the stick pin to an edge on phones.
        var center: Vector2 = size * 0.5
        var offset: Vector2 = local_position - center
        var distance: float = offset.length()
        if distance > JOYSTICK_RADIUS:
            offset = offset / distance * JOYSTICK_RADIUS
        knob_position = offset
        var strength: float = offset.length() / JOYSTICK_RADIUS
        if strength < 0.08:
            value = Vector2.ZERO
        else:
            value = offset.normalized() * ((strength - 0.08) / 0.92)
        queue_redraw()

    func _reset_stick() -> void:
        value = Vector2.ZERO
        knob_position = Vector2.ZERO
        queue_redraw()

    func _draw() -> void:
        var center: Vector2 = size * 0.5
        draw_circle(center, 76.0, Color(0.03, 0.04, 0.06, 0.48))
        draw_arc(center, 76.0, 0.0, TAU, 64, Color(0.85, 0.88, 0.92, 0.55), 3.0, true)
        draw_circle(center + knob_position, 31.0, Color(0.82, 0.86, 0.91, 0.82))
        draw_arc(center + knob_position, 31.0, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.9), 2.0, true)
