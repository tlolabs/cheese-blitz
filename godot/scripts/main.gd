extends Control

const Game = preload("res://scripts/game.gd")
const Store = preload("res://scripts/store.gd")
const Board = preload("res://scripts/board.gd")
const Hud = preload("res://scripts/hud.gd")
const Menu = preload("res://scripts/menu.gd")
const Sound = preload("res://scripts/sound.gd")
const MOUSE := -1
const KEYBOARD := -2
const IDLE := -3

var game := Game.new()
var store := Store.new()
@onready var hud: Hud = $HUD
@onready var view: Board = $Board
@onready var menu: Menu = $Menu
@onready var audio: Sound = $Sound
@onready var _shade: ColorRect = $Shade
var _source := IDLE
var _contact := Game.NONE
var _dirty := false
var _save_time := 0.0
var _win_delay := 0.0
var _blurred := false

func _ready() -> void:
	store.load_game(game)
	audio.mute(game.muted)
	hud.game = game
	menu.game = game
	view.setup(game)
	_shade.gui_input.connect(_outside)
	hud.action.connect(_action)
	menu.action.connect(_action)
	game.changed.connect(_on_change)
	game.won.connect(_on_win)
	game.cue.connect(audio.play)
	_layout()
	resized.connect(_layout)
	if game.cleared:
		_open("win")

func _layout() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var portrait := size.x < size.y
	if hud.buttons.is_empty() or portrait != hud.portrait:
		hud.layout(portrait)
	var fit := minf(size.x / hud.size.x, size.y / hud.size.y)
	hud.scale = Vector2.ONE * fit
	hud.position = (size - hud.size * fit) * 0.5
	view.position = hud.position + hud.board_origin * fit
	view.scale = hud.scale
	_place_menu()

func _place_menu() -> void:
	if menu.visible:
		var ratio := minf(size.x / 716.0, size.y / (menu.size.y + 72.0))
		menu.scale = Vector2.ONE * minf(hud.scale.x * 1.25, ratio)
		menu.position = (size - menu.size * menu.scale) * 0.5

func _on_change() -> void:
	_dirty = true
	hud.refresh()

func _on_win() -> void:
	_source = IDLE
	_win_delay = 0.55
	_save()

func _save() -> void:
	if _dirty:
		_dirty = false
		_save_time = 0.0
		store.save(game)
	if store.conflict and menu.page != "conflict":
		_open("conflict")

func _physics_process(delta: float) -> void:
	if _blurred or menu.visible:
		return
	game.step(delta)
	if _dirty:
		_save_time += delta
		if _save_time >= 0.3:
			_save()
	if _win_delay > 0.0 and not menu.visible:
		_win_delay -= delta
		if _win_delay <= 0.0 and game.weapons.blades.is_empty():
			audio.play("win")
			_open("win")
		elif _win_delay <= 0.0:
			_win_delay = delta

func _process(delta: float) -> void:
	if not menu.visible and not _blurred:
		view.refresh(delta)

func _cancel_input() -> void:
	game.cancel()
	_source = IDLE
	_contact = Game.NONE
	mouse_default_cursor_shape = Control.CURSOR_ARROW

func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT:
			_blurred = true
			_cancel_input()
			_save()
		NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_IN:
			_blurred = false
			if not store.current():
				_open("conflict")
		NOTIFICATION_WM_MOUSE_EXIT:
			if _source in [MOUSE, IDLE]:
				_cancel_input()
		NOTIFICATION_WM_CLOSE_REQUEST:
			_save()

func _exit_tree() -> void:
	if _dirty:
		store.save(game)

func _outside(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close()

func _open(page: String) -> void:
	_cancel_input()
	hud.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	_shade.show()
	menu.saving = store.available
	menu.open(page)
	_place_menu()

func _close() -> void:
	if menu.page == "conflict":
		return
	if game.cleared:
		if menu.page != "win":
			_open("win")
		return
	menu.hide()
	menu.page = ""
	_shade.hide()
	hud.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED

func _new_board(level: int) -> void:
	_win_delay = 0.0
	game.start(level)
	_close()
	_save()

func _request(level: int) -> void:
	var board := game.board
	if not game.cleared and (board.hot or board.hp.count(board.layers) != board.hp.size()
			or board.melted.count(0.0) != board.hp.size() or game.held
			or not game.weapons.bombs.is_empty() or not game.weapons.blades.is_empty()):
		menu.destination = level
		_open("confirm")
	else:
		_new_board(level)

func _action(id: String) -> void:
	if _win_delay > 0.0 and not menu.visible:
		return
	if menu.page == "conflict" and id != "reload":
		return
	if id != "reload" and not store.current():
		_open("conflict")
		return
	if id != "sound" and not id.begins_with("buy"):
		audio.play("tap")
	match id:
		"sound":
			game.muted = not game.muted
			audio.mute(game.muted)
			audio.play("tap")
			_on_change()
		"motion":
			game.reduced_motion = not game.reduced_motion
			_on_change()
			_open("help")
			menu.buttons.motion.grab_focus()
		"help", "levels", "shop":
			_open(id)
		"close", "close2", "done":
			_close()
		"next":
			_request((game.level + 1) % Game.NAMES.size())
		"previous":
			_request(posmod(game.level - 1, Game.NAMES.size()))
		"restart":
			_request(game.level)
		"start":
			_new_board(menu.destination)
		"play":
			_new_board(game.level)
		"advance":
			_new_board(game.level + 1)
		"reload":
			_dirty = false
			_win_delay = 0.0
			if not store.load_game(game):
				game.start(0)
				game.coins = 0
				game.upgrades.fill(0)
				game.select(0)
			audio.mute(game.muted)
			menu.page = ""
			_close()
			_dirty = false
		_:
			var index := int(id.right(1))
			if id.begins_with("tool"):
				_source = IDLE
				game.select(index)
			elif id.begins_with("pick"):
				if index == game.level and not game.cleared:
					_close()
				else:
					_request(index)
			elif id.begins_with("buy") and game.upgrade(index):
				_open("shop")
				var b: Button = menu.buttons[id]
				if not b.disabled:
					b.grab_focus()
	_save()

func _point(screen: Vector2) -> Vector2:
	return (screen - view.position) / (view.scale.x * Board.WIDTH) * game.board.side

func _touch_target(point: Vector2) -> Vector2:
	var board := game.board
	var tile_pixels := Board.WIDTH * view.scale.x / board.side / store.pixel_ratio()
	if tile_pixels >= 16 or board.hp[board.index(point)]:
		return point
	var best := pow(16.0 / tile_pixels, 2.0)
	var target := point
	for i in board.hp.size():
		if board.hp[i]:
			var p := board.center(i)
			var d := point.distance_squared_to(p)
			if d < best:
				best = d
				target = p
	if game.tool == 1 and best <= pow(game.weapons.blast_radius(1 + game.upgrades[1]), 2):
		return point
	return target

func _press(source: int, pos: Vector2) -> bool:
	var p := _point(pos)
	if _source != IDLE or game.board.index(p) < 0:
		return false
	get_viewport().gui_release_focus()
	_source = source
	var target := _touch_target(p) if source >= 0 else p
	_contact = p if target != p else Game.NONE
	game.press(target)
	return true

func _move(source: int, pos: Vector2) -> void:
	var p := _point(pos)
	if source == MOUSE and _source == IDLE:
		mouse_default_cursor_shape = Control.CURSOR_CROSS if game.board.index(p) >= 0 else Control.CURSOR_ARROW
	elif _source != source:
		return
	var assisted := -1
	if _contact != Game.NONE:
		if p.floor() == _contact.floor():
			return
		# Start dragging from the real finger position, not a snapped tap.
		assisted = game.board.index(game.aim)
		game.aim = _contact
		_contact = Game.NONE
	game.move(p, assisted)

func _release(source: int, pos: Vector2) -> bool:
	if source != _source:
		return false
	_move(source, pos)
	game.release()
	_source = IDLE
	if source != MOUSE:
		game.move(Game.NONE)
	_contact = Game.NONE
	return true

func _key(event: InputEventKey) -> bool:
	if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
		return false
	if event.keycode == KEY_ESCAPE and event.pressed and not event.echo:
		if menu.visible:
			_close()
		elif not game.cleared:
			_open("help")
		return true
	if menu.visible or game.cleared:
		return false
	var key := event.keycode
	if event.pressed and key in [KEY_1, KEY_2, KEY_3]:
		if not event.echo:
			get_viewport().gui_release_focus()
			_action("tool" + str(key - KEY_1))
		return true
	var arrows := {KEY_LEFT: Vector2.LEFT, KEY_UP: Vector2.UP, KEY_RIGHT: Vector2.RIGHT, KEY_DOWN: Vector2.DOWN}
	var side := game.board.side
	var base := game.aim if game.aim != Game.NONE else Vector2.ONE * (side * 0.5 + 0.5)
	if event.pressed and arrows.has(key):
		if _source in [IDLE, KEYBOARD]:
			get_viewport().gui_release_focus()
			var pt := base.floor() + Vector2(0.5, 0.5) + Vector2(arrows[key])
			game.move(pt.clampf(0.5, side - 0.5))
		return true
	if key in [KEY_SPACE, KEY_ENTER] and not get_viewport().gui_get_focus_owner():
		if event.pressed and not event.echo and _source == IDLE:
			_source = KEYBOARD
			game.press(base)
		elif not event.pressed and _source == KEYBOARD:
			_source = IDLE
			game.release()
		return true
	return false

func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		if _key(event):
			get_viewport().set_input_as_handled()
		return
	if menu.visible or game.cleared or _blurred:
		return
	var consumed := false
	if event is InputEventScreenTouch:
		if event.canceled and _source == event.index:
			_cancel_input()
		elif event.pressed:
			consumed = _press(event.index, event.position)
		else:
			consumed = _release(event.index, event.position)
	elif event is InputEventScreenDrag:
		_move(event.index, event.position)
	elif event.device != InputEvent.DEVICE_ID_EMULATION:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			consumed = _press(MOUSE, event.position) if event.pressed else _release(MOUSE, event.position)
		elif event is InputEventMouseMotion:
			_move(MOUSE, event.position)
	if consumed:
		get_viewport().set_input_as_handled()
