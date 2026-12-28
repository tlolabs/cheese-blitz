extends Node2D

const Game = preload("res://scripts/game.gd")
const Film = preload("res://scripts/film.gd")
const Effects = preload("res://scripts/effects.gd")
const Paint = preload("res://scripts/paint.gd")
const WOOD := preload("res://art/wood.svg")
const CHEESE := preload("res://art/cheese.webp")
const WIDTH := 600.0

var game: Game
var sheet := ShaderMaterial.new()
var field: Image
var state: ImageTexture
var film := Film.new()
var density := SubViewport.new()
var liquid := Sprite2D.new()
var effects := Effects.new()
var _revision := -1
var _clock := 0.0
var _root := Node2D.new()

func setup(model: Game) -> void:
	game = model
	game.reset.connect(_reset)
	add_child(_root)
	var solid := Sprite2D.new()
	solid.name = "Cheese"
	solid.centered = false
	solid.texture = CHEESE
	solid.scale = Vector2.ONE * (WIDTH / CHEESE.get_width())
	sheet.shader = preload("res://shaders/cheese.gdshader")
	solid.material = sheet
	_root.add_child(solid)
	density.name = "Density"
	density.disable_3d = true
	density.transparent_bg = true
	density.size = Vector2i.ONE * Film.RESOLUTION
	density.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(density)
	density.add_child(film)
	liquid.name = "MoltenCheese"
	liquid.texture = density.get_texture()
	liquid.centered = false
	liquid.scale = Vector2.ONE * (WIDTH / Film.RESOLUTION)
	var material_shader := ShaderMaterial.new()
	material_shader.shader = preload("res://shaders/liquid.gdshader")
	liquid.material = material_shader
	_root.add_child(liquid)
	effects.game = game
	effects.name = "Tools"
	_root.add_child(effects)
	_reset()

func _reset() -> void:
	var board := game.board
	_revision = -1
	field = Image.create(board.side + 2, board.side + 2, false, Image.FORMAT_RGBA8)
	field.fill(Color.BLACK)
	state = ImageTexture.create_from_image(field)
	sheet.set_shader_parameter("field", state)
	sheet.set_shader_parameter("side", float(board.side))
	sheet.set_shader_parameter("layers", float(board.layers))
	film.flow = board.flow
	refresh(0.0)

func _draw() -> void:
	var bounds := Rect2(-26, -26, 652, 652)
	var board := Paint.box(Color("9d4815"), 42, 5)
	board.shadow_size = 20
	board.shadow_offset = Vector2(0, 14)
	board.shadow_color = Color("50190050")
	draw_style_box(board, Rect2(bounds.position + Vector2.DOWN * 10, bounds.size))
	Paint.fill(self, bounds, Color("ffdc8b"), 42, 5)
	Paint.fill(self, Rect2(-21, -14, 642, 634), Color("ed933f"), 37)
	Paint.fill(self, Rect2(-12, -10, 624, 624), Color("ffbc63"), 29)
	Paint.fill(self, Rect2(-12, -12, 624, 623), Color("9c4819"), 29, 3, Color("73300a"))
	draw_texture_rect(WOOD, Rect2(-2, -2, 604, 604), false, Color("c89179"))
	for x in [55, 175, 382, 470]:
		draw_line(Vector2(x, -17), Vector2(x + 52, -17), Color("bb5f2266"), 2.0, true)
		draw_line(Vector2(x - 20, 616), Vector2(x + 30, 616), Color("ffcf7577"), 2.0, true)

func refresh(delta: float) -> void:
	_clock += delta
	var board := game.board
	if _revision != board.revision:
		_revision = board.revision
		for row in board.side:
			for col in board.side:
				var i := row * board.side + col
				field.set_pixel(col + 1, row + 1, Color(
					float(board.hp[i]) / board.layers, minf(1.0, board.temperature[i] * 0.9), board.melted[i]))
		state.update(field)
	var reduced := game.reduced_motion
	var kick := game.weapons.kick if not reduced else 0.0
	_root.position = Vector2(sin(_clock * 141.0), cos(_clock * 122.0)) * kick * 4.4
	sheet.set_shader_parameter("clock_time", 0.0 if reduced else _clock)
	liquid.visible = not board.flow.parcels.is_empty()
	if liquid.visible:
		film.queue_redraw()
		density.render_target_update_mode = SubViewport.UPDATE_ONCE
	effects.clock = _clock
	effects.queue_redraw()
