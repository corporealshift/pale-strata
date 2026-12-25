extends Control
class_name ThumbJoystick
## Multi-touch-safe floating virtual joystick for left-thumb Android movement.

signal vector_changed(vec: Vector2)

@export var max_radius: float = 64.0
@export var deadzone: float = 0.12

var output: Vector2 = Vector2.ZERO

var _touch_index: int = -1
var _base_pos: Vector2 = Vector2.ZERO
var _knob_pos: Vector2 = Vector2.ZERO
var _rest_pos: Vector2 = Vector2(126.0, -126.0)
var _active: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reset_to_rest()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_reset_to_rest()


func _reset_to_rest() -> void:
	_rest_pos = Vector2(maxf(104.0, size.x * 0.36), size.y - 112.0)
	if not _active:
		_base_pos = _rest_pos
		_knob_pos = _rest_pos
		queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var ev := event as InputEventScreenTouch
		var local_pt: Vector2 = get_global_transform_with_canvas().affine_inverse() * ev.position
		if ev.pressed:
			if _touch_index == -1 and Rect2(Vector2.ZERO, size).has_point(local_pt):
				_touch_index = ev.index
				_active = true
				_base_pos = local_pt.clamp(Vector2(max_radius + 16.0, max_radius + 16.0), size - Vector2(max_radius + 16.0, max_radius + 16.0))
				_update_knob(local_pt)
		elif ev.index == _touch_index:
			_release()
	elif event is InputEventScreenDrag:
		var ev := event as InputEventScreenDrag
		if ev.index == _touch_index:
			var local_pt: Vector2 = get_global_transform_with_canvas().affine_inverse() * ev.position
			_update_knob(local_pt)


func _update_knob(local_pt: Vector2) -> void:
	var delta_vec := local_pt - _base_pos
	var dist := delta_vec.length()
	if dist > max_radius:
		delta_vec = delta_vec.normalized() * max_radius
		dist = max_radius
	_knob_pos = _base_pos + delta_vec

	var norm := delta_vec / max_radius
	if norm.length() < deadzone:
		output = Vector2.ZERO
	else:
		output = norm
	vector_changed.emit(output)
	queue_redraw()


## Drops any held touch, e.g. when a modal pauses the game and the lift is never seen.
func cancel_touch() -> void:
	if _active:
		_release()


func _release() -> void:
	_touch_index = -1
	_active = false
	output = Vector2.ZERO
	_base_pos = _rest_pos
	_knob_pos = _rest_pos
	vector_changed.emit(output)
	queue_redraw()


func _draw() -> void:
	var base_alpha := 0.34 if _active else 0.18
	var ring_alpha := 0.72 if _active else 0.38
	draw_circle(_base_pos, max_radius, Color(0.11, 0.13, 0.16, base_alpha))
	draw_arc(_base_pos, max_radius, 0.0, TAU, 36, Color(0.76, 0.72, 0.64, ring_alpha), 2.2, true)
	draw_arc(_base_pos, max_radius * 0.48, 0.0, TAU, 24, Color(0.76, 0.72, 0.64, ring_alpha * 0.45), 1.2, true)

	var knob_col := Color(0.92, 0.78, 0.52, 0.85) if _active else Color(0.72, 0.68, 0.60, 0.48)
	draw_circle(_knob_pos, 26.0, knob_col)
	draw_arc(_knob_pos, 26.0, 0.0, TAU, 24, Color(0.12, 0.11, 0.10, 0.85), 2.0, true)
