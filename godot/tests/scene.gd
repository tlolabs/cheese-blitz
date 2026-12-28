extends SceneTree
## Tests the actual scene through Godot viewport input, without a display.
const Main = preload("res://scripts/main.gd")
const Game = preload("res://scripts/game.gd")
const Store = preload("res://scripts/store.gd")
const SCENE = preload("res://main.tscn")
const DT := 1.0 / 60.0
var app: Main
var path := "user://scene-test-%d.json" % Time.get_ticks_usec()
var checks := 0
var failures := 0

func check(condition: bool, detail: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", detail)

func _initialize() -> void:
	run.call_deferred()

func start() -> void:
	app = SCENE.instantiate()
	app.store = Store.new(path)
	root.add_child(app)
	app.set_physics_process(false)
	app.set_process(false)
	await process_frame

func frames(count: int) -> void:
	for frame in count:
		app._physics_process(DT)
		app._process(DT)
		await process_frame

func mouse(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	e.pressed = pressed
	root.push_input(e, true)

func motion(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	root.push_input(e, true)

func touch(pos: Vector2, down: bool, finger := 0, canceled := false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = pos
	e.pressed = down
	e.canceled = canceled
	root.push_input(e, true)

func drag(pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position = pos
	root.push_input(e, true)

func key(code: Key, pressed := true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = pressed
	root.push_input(e, true)

func click(pos: Vector2) -> void:
	motion(pos)
	mouse(pos, true)
	mouse(pos, false)

func button(id: String) -> void:
	var items := app.menu.buttons if app.menu.visible else app.hud.buttons
	if not items.has(id):
		check(false, "missing button " + id + " on " + app.menu.page)
		return
	var b: Button = items[id]
	click(b.get_global_rect().get_center())
	await process_frame

func at(x: float, y: float) -> Vector2:
	var tile := 600.0 / app.game.board.side
	return app.view.position + app.view.scale * tile * Vector2(x, y)

func run() -> void:
	root.size = Vector2i(1340, 900)
	await start()
	await layout_checks()
	await desktop()
	await mobile()
	await win_and_save()
	app.audio.mute(true)
	app.free()
	# The dummy audio driver runs on wall time, independently of fixed FPS.
	var until := Time.get_ticks_msec() + 120
	while Time.get_ticks_msec() < until:
		OS.delay_msec(4)
		await process_frame
	DirAccess.remove_absolute(path)
	print("Scene and input: ", checks, " checks, ", failures, " failed")
	quit(int(failures != 0))

func layout_checks() -> void:
	for dims in [Vector2i(320, 568), Vector2i(390, 844), Vector2i(768, 1024), Vector2i(844, 390), Vector2i(1920, 1080), Vector2i(1340, 900)]:
		root.size = dims
		await process_frame
		var viewport := Rect2(Vector2.ZERO, Vector2(dims)).grow(0.1)
		check(app.hud.portrait == (dims.x < dims.y), "layout orientation %s" % dims)
		var rect := Rect2(app.view.position, app.view.scale * 600)
		check(viewport.encloses(rect), "board fits screen %s" % dims)
		check(app.hud.buttons.size() == 10, "all controls present")
		var used: Array[Rect2] = [rect]
		for b in app.hud.buttons.values():
			var within := viewport.encloses(b.get_global_rect())
			for prior in used:
				if prior.intersects(b.get_global_rect()):
					within = false
			check(within, "no overlap or clipping for %s at %s" % [b.name, dims])
			used.append(b.get_global_rect())
		await button("help")
		check(app.menu.page == "help" and viewport.encloses(app.menu.get_global_rect()), "help opens and fits")
		await button("done")
		check(not app.menu.visible, "help closes")

func desktop() -> void:
	var game := app.game
	var board := game.board
	await button("sound")
	check(game.muted and not app.audio.enabled, "mute")
	await button("sound")
	check(not game.muted and app.audio.enabled, "unmute")
	motion(at(0.5, 0.5))
	mouse(at(0.5, 0.5), true)
	motion(at(7.5, 0.5))
	mouse(at(7.5, 0.5), false)
	await frames(4)
	check(app.view.liquid.visible and app.view.field.get_pixel(1, 1).b > 0, "partial melt and liquid in render data")
	await frames(12)
	check(board.remaining == 392 and app.view.field.get_pixel(1, 1).r == 0, "continuous mouse stroke")
	await button("tool1")
	click(at(9.5, 8.5))
	await frames(3)
	check(game.weapons.bombs.size() == 1, "slingshot launch")
	var paused := board.revision
	var flight := game.weapons.bombs[0].elapsed
	await button("shop")
	await frames(35)
	check(app.menu.page == "shop" and board.revision == paused and game.weapons.bombs[0].elapsed == flight,
		"menu pauses both runoff and time of flight")
	await button("done")
	key(KEY_3)
	await frames(42)
	check(board.hp.slice(20, 28).count(0) == 8, "released mouse stroke melts the row below")
	var hits := 0
	for y in range(6, 11):
		for x in range(7, 12):
			if (x - 9) ** 2 + (y - 8) ** 2 <= 4 and board.hp[y * 20 + x] == 0:
				hits += 1
	check(game.tool == 2 and hits == 13, "original bomb hits after switching")
	var before := board.remaining
	key(KEY_RIGHT)
	key(KEY_SPACE)
	key(KEY_SPACE, false)
	await frames(28)
	var turn := board.remaining
	check(turn < before and game.weapons.blades.size() == 1, "keyboard outbound")
	await frames(40)
	check(board.remaining < turn and game.weapons.blades.is_empty(), "return through fresh cheese")
	key(KEY_1)
	key(KEY_UP)
	key(KEY_SPACE)
	key(KEY_RIGHT)
	key(KEY_SPACE, false)
	check(not game.held and game.weapons.flames.size() == 2, "arrow and Space stroke")
	key(KEY_ESCAPE)
	await process_frame
	check(app.menu.page == "help", "Esc pauses")
	await button("motion")
	check(game.reduced_motion, "motion preference")
	key(KEY_ESCAPE)
	await process_frame
	check(not app.menu.visible, "Esc resumes")
	await button("previous")
	check(app.menu.page == "confirm", "switch confirms on changed board")
	await button("close2")
	check(not app.menu.visible and game.level == 0 and game.board == board, "cancel preserves cheese")
	await button("levels")
	await button("pick4")
	await button("start")
	check(game.level == 4 and game.board.remaining == 1600, "difficulty choice")
	await button("tool1")
	click(at(1.5, 1.5))
	await button("restart")
	await button("start")
	await frames(40)
	check(game.board.hp.count(4) == 1600, "restart cancels impact")
	await button("next")
	check(game.level == 0, "difficulty wraps")
	await button("tool0")

func mobile() -> void:
	root.size = Vector2i(390, 844)
	await process_frame
	var g := app.game
	touch(at(1.5, 1.5), true)
	touch(at(18.5, 18.5), true, 1)
	touch(at(18.5, 18.5), false, 1)
	drag(at(8.5, 1.5))
	touch(at(8.5, 1.5), false)
	await frames(15)
	check(g.board.remaining == 392 and g.board.hp[378] == 1, "touch drag ignores other contacts")
	touch(at(5.5, 4.5), true)
	touch(at(5.5, 4.5), false, 0, true)
	check(not g.held, "cancel stops a held tool")
	touch(at(2.5, 6.5), true)
	app.notification(Main.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(26)
	check(not g.held and app._blurred, "focus loss cancels input")
	app.notification(Main.NOTIFICATION_APPLICATION_FOCUS_IN)
	g.start(3)
	g.board.strike(410, 2)
	touch(at(10.9, 10.5), true)
	drag(at(14.5, 10.5))
	touch(at(14.5, 10.5), false)
	check(g.weapons.flames.size() == 4, "assisted first tile is not heated twice when crossing it")
	g.start(3)
	g.board.hp.fill(0)
	g.board.hp[411] = 2
	g.board.hp[409] = 1
	g.board.remaining = 2
	touch(at(10.9, 10.5), true)
	drag(at(10.7, 10.5))
	await frames(34)
	touch(at(10.7, 10.5), false)
	check(g.board.hp[411] == 0 and g.board.hp[409] == 1, "near miss holds the nearest piece")

func win_and_save() -> void:
	var g := app.game
	g.start(0)
	g.board.hp.fill(0)
	g.board.hp[0] = 1
	g.board.remaining = 1
	click(at(0.5, 0.5))
	await frames(70)
	check(g.coins == 50 and app.menu.page == "win", "award and victory")
	app.free()
	await start()
	check(app.game.coins == 50 and app.menu.page == "win" and app.game.reduced_motion, "restore completed board")
	await button("shop")
	await button("buy0")
	check(app.game.upgrades[0] == 1 and app.game.coins == 0, "buy upgrade with winnings")
	await button("done")
	await button("advance")
	check(app.game.board.remaining == 900 and app.game.upgrades[0] == 1, "carry upgrade into Medium")
	var other := Store.new(path)
	var newer := Game.new()
	check(other.load_game(newer), "load save independently")
	newer.coins = 125
	check(other.save(newer), "external update")
	click(at(4.5, 4.5))
	await frames(22)
	check(app.menu.page == "conflict", "stale play pauses")
	await button("reload")
	check(app.game.coins == 125 and app.game.board.remaining == 900 and not app.menu.visible, "load new progress")
