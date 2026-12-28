extends Node2D

const Game = preload("res://scripts/game.gd")
const Weapons = preload("res://scripts/weapons.gd")
const Paint = preload("res://scripts/paint.gd")
const CHIP := [Color("ffb61c"), Color("ffed62"), Color("ffcf15")]
const FIRE := Color("ff6810")
const ICE := Color("88faff")
var game: Game
var clock := 0.0
var tile: float

func _draw() -> void:
	tile = 600.0 / game.board.side
	var weapons := game.weapons
	if game.aim != Game.NONE and not game.cleared:
		_preview(game.board.center(game.board.index(game.aim)))
	if not game.reduced_motion:
		_bubbles()
		for piece in weapons.shards:
			_chip(piece)
	for f in weapons.flames:
		_flame(f)
	for bomb in weapons.bombs:
		_bomb(bomb)
	for blade in weapons.blades:
		_blade(blade)

func _preview(point: Vector2) -> void:
	var center := point * tile
	var rank := 1 + int(game.upgrades[game.tool])
	if game.tool == 1:
		var radius := tile * game.weapons.blast_radius(rank)
		draw_circle(center, radius, Color("ff703530"))
		draw_arc(center, radius, 0.0, TAU, 64, Paint.INK, 5.0, true)
		draw_arc(center, radius, 0.0, TAU, 64, Paint.CREAM, 2.3, true)
	elif game.tool == 2:
		var path := game.weapons.blade_path(point, rank)
		for j in range(1, 49):
			var dot := path.position(j / 49.0)
			if game.board.index(dot) < 0:
				continue
			draw_circle(dot * tile, 3.0, Color("582911a6"))
			draw_circle(dot * tile, 1.8, Paint.LIGHT if j < 25 else ICE)
	var rect := Rect2(center - Vector2.ONE * tile * 0.5, Vector2.ONE * tile)
	Paint.fill(self, rect.grow(1.6), Color("fffef432"), 4, 4, Paint.INK)
	Paint.fill(self, rect, Color.TRANSPARENT, 3, 2, Paint.LIGHT)

func _bubbles() -> void:
	var drops := game.board.flow.parcels
	for i in range(0, drops.size(), 4):
		var p := drops[i]
		if p.heat < 0.52:
			continue
		var u := fmod(clock * 2.2 + i * 0.27, 1.0)
		var point := (p.pos + Vector2(sin(i * 13.0) * 0.13, -u * 0.23)) * tile
		var r := (0.045 + u * 0.085) * tile
		draw_circle(point, r, Color(0.93, 0.41, 0.03, 1.0 - u))
		draw_arc(point, r, PI, PI * 1.7, 8, Color(1, 1, 0.82, 1.0 - u), 1.3, true)

func _chip(piece: Weapons.Shard) -> void:
	var w := piece.size * tile * minf(1.0, piece.life * 6.0)
	if w < 0.8:
		return
	draw_set_transform(piece.pos * tile, piece.angle)
	var chip := PackedVector2Array([Vector2(-0.55, -0.35), Vector2(0.42, -0.55), Vector2(0.57, 0.32), Vector2(-0.14, 0.55)])
	for i in chip.size():
		chip[i] *= w
	draw_colored_polygon(chip, CHIP[piece.shade])
	chip.append(chip[0])
	draw_polyline(chip, Color("a14a0b"), 1.25, true)
	draw_line(chip[0], chip[1], Color("fff8b0"), 1.1, true)
	draw_set_transform(Vector2.ZERO)

func _flame(f: Weapons.Flame) -> void:
	var t := f.age / 0.24
	var fade := 1.0 - smoothstep(0.47, 1.0, t)
	var center := f.pos * tile
	if game.reduced_motion:
		draw_circle(center, tile * 0.35, Color(1, 0.38, 0.01, fade))
		return
	var scale_factor := maxf(23.0, tile) * (1.0 - 0.25 * t)
	var wave := sin(clock * 45.0 + f.pos.x + f.pos.y * 3.0)
	draw_circle(center, scale_factor * 0.88, Color(1.0, 0.40, 0.015, fade * 0.18))
	draw_circle(center, scale_factor * 0.61, Color(1.0, 0.79, 0.04, fade * 0.30))
	# Keep the white-hot foot on the actual hit. Only the tip flickers.
	for j in 3:
		var amount := [1.0, 0.76, 0.43][j] as float
		var color: Color = [Color("df3606"), Color("ff9411"), Color("fffea4")][j]
		color.a = fade
		var r := scale_factor * amount
		var outline := PackedVector2Array([
			Vector2(-0.46, -0.28), Vector2(-0.37, -0.75), Vector2(-0.22, -0.61),
			Vector2(-0.13, -1.02), Vector2(0.21 * wave, -1.5 - 0.22 * wave),
			Vector2(0.28, -0.61), Vector2(0.4, -0.89), Vector2(0.49, -0.26)])
		for i in range(9):
			var a := float(i) / 8.0 * PI
			outline.append(Vector2(0.46 * cos(a), -0.21 + sin(a) * 0.55))
		for i in outline.size():
			outline[i] = center + outline[i] * r
		draw_colored_polygon(outline, color)
	draw_circle(center, 0.14 * scale_factor, Color(1, 1, 1, fade))

func _bomb(bomb: Weapons.Bomb) -> void:
	var center := bomb.position() * tile
	if not bomb.exploded:
		var u := bomb.elapsed / bomb.flight
		var r := 16.0 + 6.0 * sin(PI * u)
		draw_circle(bomb.target * tile, r * u, Color("6536194a"))
		draw_set_transform(center, 1.4 * u - 0.45)
		var fuse := Vector2(0.51, -1.68) * r
		draw_line(Vector2(0, -r), fuse, Paint.INK, 5.0, true)
		draw_rect(Rect2(-0.35 * r, -1.21 * r, 0.72 * r, r * 0.4), Color("ff8017"))
		draw_circle(Vector2.ZERO, r + 3, Color("381912"), true, -1, true)
		draw_circle(Vector2.ZERO, r, Color("29253e"), true, -1, true)
		draw_circle(Vector2(-0.17, -0.24) * r, r * 0.73, Color("4a4a68"), true, -1, true)
		draw_circle(Vector2(-0.4, -0.46) * r, r * 0.22, Color("fff9dc"), true, -1, true)
		Paint.star(self, fuse, 12, 6, FIRE, clock * 10.0, 0.38)
		Paint.star(self, fuse, 7, 5, Paint.LIGHT, -clock * 13.0)
		draw_set_transform(Vector2.ZERO)
		return
	var elapsed := bomb.elapsed - bomb.flight
	var t := clampf(elapsed / 0.48, 0.0, 1.0)
	var radius := maxf(1.0, bomb.wave * tile)
	if game.reduced_motion:
		draw_arc(center, radius, 0, TAU, 50, Color(1, 0.6, 0.1, 1.0 - t), 5.0, true)
		return
	var fade := 1.0 - smoothstep(0.22, 0.80, t)
	draw_arc(center, radius * (1.0 + 0.46 * t), 0.0, TAU, 64, Color(1, 0.95, 0.6, 1.0 - t), 1.0 + 6.0 * (1.0 - t), true)
	for j in 8:
		var angle := TAU * j / 8.0 + 0.06
		var pt := center + Vector2.from_angle(angle) * radius * (0.56 + 0.73 * t) + Vector2.UP * t * 37
		draw_circle(pt, radius * (0.21 + 0.18 * t), Color(0.47, 0.26, 0.16, (1.0 - t) * 0.61))
	if fade > 0.0:
		Paint.star(self, center, radius * 1.28, 11, Color(1, 0.27, 0.02, fade), t * 0.28)
		Paint.star(self, center, radius, 11, Color(1, 0.77, 0.10, fade), t * 0.28)
		Paint.star(self, center, radius * 0.78, 10, Color(1, 1, 0.8, fade), 0.19 - 0.28 * t)

func _blade(blade: Weapons.Blade) -> void:
	var center := blade.position(blade.u) * tile
	if not game.reduced_motion:
		var before := center
		for j in range(1, 17):
			var t := maxf(0.0, blade.u - j * 0.007)
			var point := blade.position(t) * tile
			var trail := ICE if t > 0.5 else Paint.LIGHT
			trail.a = (17 - j) * 0.05
			draw_line(before, point, trail, (17 - j) * 0.78, true)
			before = point
			if t <= 0.0:
				break
	var angle := 0.0 if game.reduced_motion else TAU * blade.u * 5.5
	draw_set_transform(center, angle)
	var size := Vector2.ONE * clampf(tile * 2.3, 45.0, 64.0)
	Paint.picture(self, Paint.TOOLS[2], Vector2(3, 5), size, Color("55241261"))
	Paint.picture(self, Paint.TOOLS[2], Vector2.ZERO, size)
	draw_set_transform(Vector2.ZERO)
