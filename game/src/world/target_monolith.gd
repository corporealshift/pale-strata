extends Node2D
class_name TargetMonolith
## Simple interactive stone obelisk in the M0 chamber so players can verify
## smart nearest-target auto-aim, drag-to-aim skills, and hit feedback.

var _sprite: Sprite2D
var _flash_time: float = 0.0
var _flash_color: Color = Color.WHITE
var _base_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	_base_pos = position
	_sprite = Sprite2D.new()
	var tex := CanvasTexture.new()
	tex.diffuse_texture = load("res://assets/sprites/crystal_cluster.png")
	tex.normal_texture = load("res://assets/sprites/crystal_cluster_n.png")
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.texture = tex
	_sprite.position = Vector2(0.0, -14.0)
	_sprite.modulate = Color(1.0, 0.86, 0.72)
	add_child(_sprite)


func pulse_hit(accent: Color) -> void:
	_flash_time = 0.18
	_flash_color = accent


func _process(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time = maxf(0.0, _flash_time - delta)
		var t := _flash_time / 0.18
		_sprite.modulate = Color(1.0, 0.86, 0.72).lerp(_flash_color * 1.8, t)
		_sprite.position = Vector2(sin(t * 40.0) * 2.5, -14.0)
	else:
		_sprite.modulate = Color(1.0, 0.86, 0.72)
		_sprite.position = Vector2(0.0, -14.0)
