extends Control

## Keep Godot's native keyboard navigation, input capture and accessibility
## on the custom illustrated buttons.
const Paint = preload("res://scripts/paint.gd")
const Game = preload("res://scripts/game.gd")
signal action(id: String)
var game: Game
var buttons: Dictionary[String, Button] = {}

func add_action(id: String, rect: Rect2, title: String, painter: Callable) -> Button:
	var b := Button.new()
	b.name = id
	b.position = rect.position
	b.size = rect.size
	b.accessibility_name = title
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.flat = true
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", StyleBoxEmpty.new())
	b.draw.connect(_draw_button.bind(b, painter))
	b.pressed.connect(_on_button.bind(id))
	add_child(b)
	buttons[id] = b
	return b

func _on_button(id: String) -> void:
	buttons[id].release_focus()
	action.emit(id)

func _draw_button(b: Button, painter: Callable) -> void:
	var pressed := b.button_pressed
	var lift := 3.0 if pressed else -2.0 if b.is_hovered() and not b.disabled else 0.0
	b.draw_set_transform(Vector2(0, lift))
	painter.call(b)
	b.draw_set_transform(Vector2.ZERO)
	if b.has_focus():
		Paint.fill(b, Rect2(Vector2.ZERO, b.size).grow(5), Color.TRANSPARENT, 18, 4, Color("05608a"))

func clear_buttons() -> void:
	for b in buttons.values():
		remove_child(b)
		b.queue_free()
	buttons.clear()

func draw_text_button(b: Button, text: String, palette: Array, font_size := 31) -> void:
	Paint.panel(b, Rect2(Vector2.ZERO, b.size), palette, 18.0)
	var plain := palette == Paint.PAPER or palette == Paint.GRAY
	Paint.label(b, text, b.size * 0.5 - Vector2(0, 2), font_size, Paint.INK if plain else Paint.LIGHT, 0 if plain else 3, b.size.x - 22)

func draw_arrow(b: Button, direction: float) -> void:
	Paint.panel(b, Rect2(Vector2.ZERO, b.size), Paint.ORANGE, 14, 4, 3)
	var radius := b.size.x * 0.23
	var center := b.size * 0.5 - Vector2(0, 1)
	var points := PackedVector2Array()
	for p in [Vector2(-0.55, -1), Vector2(0.85, 0), Vector2(-0.55, 1)]:
		points.append(center + p * Vector2(direction, 1) * radius)
	b.draw_colored_polygon(points, Color.WHITE)

func draw_round(b: Button, kind: String) -> void:
	var r := b.size.x * 0.5
	var center := b.size * 0.5 - Vector2(0, 2)
	Paint.panel(b, Rect2(Vector2.ZERO, b.size), Paint.PAPER, r, 4)
	match kind:
		"help":
			Paint.label(b, "?", center, roundi(1.36 * r))
		"close":
			for dir in [-1, 1]:
				var offset := Vector2(dir, 1) * r * 0.34
				b.draw_line(center - offset, center + offset, Paint.INK, r * 0.21, true)
		"sound":
			var horn := PackedVector2Array()
			for p in [Vector2(-0.55, -0.19), Vector2(-0.32, -0.19), Vector2(-0.04, -0.47), Vector2(-0.04, 0.47), Vector2(-0.32, 0.19), Vector2(-0.55, 0.19)]:
				horn.append(center + p * r)
			b.draw_colored_polygon(horn, Paint.INK)
			if game.muted:
				for dir in [-1, 1]:
					var offset := Vector2(dir, 1) * r * 0.16
					var origin := center + Vector2.RIGHT * r * 0.31
					b.draw_line(origin - offset, origin + offset, Paint.INK, r * 0.13, true)
			else:
				for size_factor in [0.27, 0.52]:
					b.draw_arc(center, r * size_factor, -0.89, 0.89, 20, Paint.INK, r * 0.13, true)
		"restart":
			b.draw_arc(center, r * 0.43, PI * 1.07, PI * 2.87, 40, Paint.INK, r * 0.15, true)
			var tip := center + Vector2(-0.49, -0.025) * r
			b.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-0.16, -0.44) * r, tip + Vector2(0.35, -0.26) * r]), Paint.INK)
