extends SceneTree
## Run with Godot --headless --path godot --script tests/physics.gd
const Game = preload("res://scripts/game.gd")
const Cheese = preload("res://scripts/cheese.gd")
const Store = preload("res://scripts/store.gd")
const DT := 1.0 / 60.0
var checks := 0
var failures := 0

func check(condition: bool, detail: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ", detail)

func frames(game: Game, n: int) -> void:
	for i in n:
		game.step(DT)

func tap(game: Game, pos: Vector2) -> void:
	game.press(pos)
	game.release()

func _initialize() -> void:
	_heat()
	_runoff()
	_film()
	_bombs()
	_blades()
	_progress()
	_saves()
	_midflight()
	_stress()
	print("Physics and rules: ", checks, " checks, ", failures, " failed")
	quit(int(failures != 0))

func _heat() -> void:
	var game := Game.new()
	var board := game.board
	var pos := Vector2(10.5, 10.5)
	tap(game, pos)
	check(board.remaining == 400 and board.temperature[210] > 1.0, "fire deposits energy before clearing")
	var start := board.temperature[211]
	frames(game, 3)
	check(board.temperature[211] > start and board.temperature[212] > 0.0, "heat diffuses beyond flame")
	check(is_equal_approx(board.temperature[209], board.temperature[211]), "no scan-direction bias")
	check(board.hp[210] and board.melted[210] > 0.0, "softening precedes removal")
	check(not board.flow.parcels.is_empty(), "partial melt releases liquid")
	frames(game, 15)
	check(board.remaining == 399 and board.hp[210] == 0, "single tap melts target")
	frames(game, 14)
	check(board.hp[230] == 0 and board.hp[250] == 1, "first drip melts the square immediately below")
	frames(game, 28)
	check(board.hp[250] == 0, "the trail reaches a second square after release")
	frames(game, 540)
	check(not board.hot and board.temperature.count(0.0) == board.hp.size(), "unattended board cools")
	check(board.remaining == 397, "one tap leaves a short vertical trail")
	var poured := float(board.hp.size() - board.remaining)
	for fraction in board.melted:
		poured += floorf(fraction * 4.0) * 0.25
	check(board.flow.discharged == poured, "all whole tiles and released quarters drain exactly once")
	game.press(pos)
	frames(game, 38)
	game.release()
	check(board.remaining <= 395, "holding over a hole melts its rim")
	for rank in 4:
		game.start(4)
		game.upgrades[0] = rank
		tap(game, pos)
		frames(game, 60)
		check(game.board.hp[410] == 3 - rank, "torch delivers its rated power at rank %d" % rank)
	game.upgrades[0] = 0
	game.start(4)
	tap(game, pos)
	frames(game, 20)
	check(game.board.hp[410] == 3, "thick cheese keeps its lower layers")
	game.press(pos)
	frames(game, 55)
	game.release()
	check(game.board.hp[410] == 0, "sustained torch melts all layers")
	game.start(0)
	game.press(Vector2(0.5, 1.5))
	game.move(Vector2(19.5, 1.5))
	game.release()
	frames(game, 15)
	check(game.board.hp.slice(20, 40).count(0) == 20, "fast drag does not skip cells")
	game.start(0)
	tap(game, pos)
	tap(game, Vector2(2.5, 2.5))
	frames(game, 23)
	check(game.board.hp[42] == 0, "buffered tap during cooldown")

func _runoff() -> void:
	var g := Game.new()
	for level in Game.SIZES.size():
		g.start(level)
		var b := g.board
		var i := 4 * b.side + 8
		tap(g, b.center(i))
		frames(g, 90)
		check(b.hp[i + b.side] == b.layers - 1 and b.hp[i + 2 * b.side] == b.layers - 1,
			"runoff melts a layer below on %s" % Game.NAMES[level])
		check(b.hp[i - 1] == b.layers and b.hp[i + 1] == b.layers and b.hp[i - b.side] == b.layers,
			"one tap spares the sides and the row above on %s" % Game.NAMES[level])
	g.start(0)
	tap(g, Vector2(0.5, 19.5))
	frames(g, 120)
	check(g.board.remaining == 399 and g.board.hp[380] == 0, "bottom edge drains without wrapping")

	# Isolate contact from the slower diffusion and melting step.
	var board := Cheese.new(20, 1)
	var flow := board.flow
	flow.pour(Vector2(3.5, 16.5), 2.0, 0)
	var p := flow.parcels[0]
	p.pos = Vector2(3.5, 16.9)
	p.vel = Vector2(0, 210)
	board.strike(343, 1)
	flow.step(DT, board.hp, board.temperature)
	check(board.temperature[343] == 0.0 and board.temperature[363] > Cheese.MELT_POINT,
		"fast drops pass through holes and heat the next solid")
	check(board.temperature[363] > board.temperature[383] and board.temperature[383] > Cheese.MELT_POINT,
		"each contact cools a drop before it leaves the board")
	check(flow.parcels.is_empty() and flow.discharged == 0.25, "fast drop drains at the bottom")
	flow.pour(Vector2(0.5, 2.5), 2.0, 0)
	p = flow.parcels[0]
	p.pos = Vector2(0.05, 2.9)
	p.vel = Vector2(-12, 12)
	flow.step(DT, board.hp, board.temperature)
	check(board.temperature[60] == 0.0 and board.temperature[59] == 0.0, "side exits never heat a different row")

func _film() -> void:
	var b := Cheese.new(20, 1)
	# Step the film alone to isolate the two original drops from secondary melting.
	var flow := b.flow
	flow.pour(Vector2(5.5, 4.5), 1.5, 0)
	flow.pour(Vector2(5.5, 4.5), 1.5, 1)
	var a := flow.parcels[0]
	var q := flow.parcels[1]
	var y := a.pos.y
	a.vel = Vector2.ZERO
	q.vel = Vector2.ZERO
	flow.step(DT, b.hp, b.temperature)
	check(a.pos.x < 5.31 and q.pos.x > 5.69, "compressed liquid separates")
	check(is_equal_approx(a.vel.x, -q.vel.x), "balanced pressure impulses")
	check(a.pos.y > y and a.vel.y > 0, "gravity accelerates liquid")
	check(b.temperature[85] > 0.0 and a.heat < 1.5, "film exchanges heat with solid")
	a.pos = Vector2(5.1, 7.2)
	q.pos = Vector2(5.8, 7.2)
	a.vel = Vector2.ZERO
	q.vel = Vector2.ZERO
	flow.step(DT, b.hp, b.temperature)
	check(a.vel.x > 0 and q.vel.x < 0, "surface cohesion pulls a thread together")
	a.pos = Vector2(2.5, 1.5)
	q.pos = Vector2(7.5, 1.5)
	a.vel = Vector2(2, 2)
	q.vel = a.vel
	a.heat = 0.2
	q.heat = 2.0
	flow.step(DT, b.hp, b.temperature)
	check(a.vel.y < q.vel.y, "cooling increases drag")
	b.strike(22, 1)
	a.pos = Vector2(2.5, 1.93)
	a.vel = Vector2(0, 2)
	flow.step(DT, b.hp, b.temperature)
	check(a.pos.y < 2.0 and is_zero_approx(a.vel.y), "liquid pools against an exposed ledge")
	for k in 30:
		flow.step(DT, b.hp, b.temperature)
	check(a.pos.y > 2.0, "pool spills over the lip")
	for k in 420:
		flow.step(DT, b.hp, b.temperature)
	check(flow.parcels.is_empty() and flow.discharged == 0.5, "liquid drains without residual mass")

func _bombs() -> void:
	var g := Game.new()
	g.start(4)
	g.select(1)
	var target := Vector2(20.5, 20.5)
	tap(g, target)
	var bomb := g.weapons.bombs[0]
	g.select(0)
	frames(g, 7)
	check(bomb.position().y < bomb.origin.lerp(target, bomb.elapsed / bomb.flight).y, "bomb follows an arc")
	check(g.board.hp.count(4) == 1600, "no damage in flight")
	while bomb.elapsed + DT < bomb.flight:
		g.step(DT)
	g.board.flow.pour(target + Vector2.LEFT, 1.0, 0)
	g.board.flow.pour(target + Vector2.RIGHT, 1.0, 1)
	var parcels := g.board.flow.parcels
	g.step(DT)
	check(parcels[0].vel.x < -5 and parcels[1].vel.x > 5, "blast pushes liquid radially")
	check(g.board.hp[820] == 2 and g.board.hp[822] == 4, "wave front starts at impact")
	frames(g, 12)
	check(g.board.hp[822] == 3 and g.board.hp[823] == 4, "shock attenuates and has finite reach")
	check(g.board.hp.count(4) == 1587, "each square sees the front once")
	check(not g.weapons.shards.is_empty(), "explosion produces physical debris")
	var piece := g.weapons.shards[0]
	piece.pos = Vector2(0.05, 8)
	piece.vel = Vector2(-12, 0)
	g.step(DT)
	check(piece.vel.x > 0 and piece.vel.x < 12 and piece.vel.y > 0, "damped rebound plus gravity")
	frames(g, 110)
	check(g.weapons.shards.is_empty() and g.weapons.bombs.is_empty(), "blast cleanup")
	g.start(0)
	g.select(1)
	tap(g, Vector2(0.5, 0.5))
	frames(g, 42)
	check(g.board.hp[0] == 0 and g.board.hp[19] == 1 and g.board.hp[399] == 1, "edge blast does not wrap")
	tap(g, target - Vector2.ONE)
	g.start(1)
	frames(g, 80)
	check(g.board.remaining == 900 and g.weapons.bombs.is_empty(), "in-flight bomb cannot hit a restarted board")

func _blades() -> void:
	var g := Game.new()
	for pos in [Vector2(0.5, 0.5), Vector2(39.5, 0.5), Vector2(0.5, 39.5), Vector2(39.5, 39.5), Vector2(20.5, 20.5)]:
		g.start(4)
		g.select(2)
		var i := g.board.index(pos)
		tap(g, pos)
		var blade := g.weapons.blades[0]
		var origin := blade.origin
		frames(g, 28)
		check(g.board.hp[i] == 3 and blade.touched[i] == 1, "outbound cuts once at %s" % pos)
		g.select(0)
		frames(g, 35)
		check(g.board.hp[i] == 2 and blade.touched[i] == 3, "return cuts same target once at %s" % pos)
		check(blade.position(1.0).is_equal_approx(origin) and g.weapons.blades.is_empty(), "blade comes home")
		check(not g.board.hp.has(1) and not g.board.hp.has(0), "no multi-hit per leg")
		if pos.x == 20.5:
			check(blade.touched.count(2) > 0 and blade.touched.count(1) > 0, "return also cuts fresh cheese")

func _progress() -> void:
	var g := Game.new()
	for level in [0, 1, 2, 3, 4, 2]: # Replay Hard to afford all nine upgrades.
		g.start(level)
		check(g.board.remaining == Game.SIZES[level] ** 2 and g.board.hp[0] == Game.LAYERS[level], "difficulty %d" % level)
		g.board.hp.fill(0)
		g.board.hp[0] = 1
		g.board.remaining = 1
		g.select(1)
		var previous := g.coins
		g.press(Vector2(0.5, 0.5))
		frames(g, 150)
		check(g.cleared and g.coins == previous + Game.REWARDS[level], "reward exactly once per board")
	g.start(0)
	var before := g.coins
	for tool in 3:
		for rank in 3:
			var delay := g.cooldown(tool)
			var ok := g.upgrade(tool)
			if ok:
				before -= Game.PRICES[rank]
			check(ok and g.cooldown(tool) < delay and g.coins == before, "upgrade cost and speed")
		check(not g.upgrade(tool), "max upgrade")
	check(not g.upgrade(-1) and not g.upgrade(3), "invalid upgrades")
	var poor := Game.new()
	check(not poor.upgrade(0), "cannot overspend")

func _saves() -> void:
	var g := Game.new()
	var data := {"level": 3, "tool": 1, "coins": 125, "upgrades": [0, 1, 2], "cells": [], "muted": true}
	data.cells.resize(1600)
	data.cells.fill(2)
	data.cells[50] = 0
	check(g.restore(data) and g.board.remaining == 1599 and g.muted, "imports v1")
	g.select(0)
	tap(g, Vector2(10.5, 10.5))
	frames(g, 3)
	var snap := g.snapshot()
	var copy := Game.new()
	check(copy.restore(JSON.parse_string(JSON.stringify(snap))), "v2 JSON round trip")
	check(copy.board.hp == g.board.hp and is_equal_approx(copy.board.melted[410], g.board.melted[410]), "partial progress preserved")
	frames(copy, 25)
	check(copy.board.hp[410] == 1, "heat still melts after reload")
	for corrupt in [{"level": 99}, {"coins": -1}, {"cells": [1]}, {"upgrades": [0, 1, 7]}, {"temperature": [null]}, {"version": 5}]:
		var invalid := snap.merged(corrupt, true)
		check(not g.restore(invalid) and g.coins == 125 and g.board.remaining == 1599, "reject corrupt save")
	var path := "user://test-%d.json" % Time.get_ticks_usec()
	var store := Store.new(path)
	check(store.save(g), "save to local file")
	var second := Store.new(path)
	check(second.load_game(copy), "read a local file")
	copy.coins += 25
	check(second.save(copy), "second writer saves")
	check(not store.save(g) and store.conflict, "stale writer cannot undo progress")
	check(store.load_game(g) and g.coins == 150 and not store.conflict, "reload newer progress")
	DirAccess.remove_absolute(path)

func _midflight() -> void:
	for weapon in [1, 2]:
		for age in [4, 23, 35]:
			var game := Game.new()
			game.start(4)
			game.select(weapon)
			tap(game, Vector2(20.5, 20.5))
			frames(game, age)
			var again := Game.new()
			check(again.restore(JSON.parse_string(JSON.stringify(game.snapshot()))), "projectile state restores")
			frames(game, 70)
			frames(again, 70)
			check(game.board.hp == again.board.hp, "reload never loses or doubles a hit on weapon %d at %d" % [weapon, age])
	var torch := Game.new()
	tap(torch, Vector2(8.5, 2.5))
	frames(torch, 23)
	var resumed := Game.new()
	check(resumed.restore(JSON.parse_string(JSON.stringify(torch.snapshot()))), "moving liquid restores")
	var a := torch.board.flow.parcels
	var b := resumed.board.flow.parcels
	check(a.size() == b.size() and not b.is_empty(), "mass persists across save")
	frames(resumed, 4)
	check(b[0].pos.y > a[0].pos.y, "reloaded drops retain downward momentum")
	var invalid := torch.snapshot()
	frames(resumed, 63)
	frames(torch, 67)
	check(resumed.board.hp == torch.board.hp and resumed.board.hp[88] == 0, "mid-drip save preserves the melt trail")
	invalid.motion.drops[0][0] = -1
	check(not resumed.restore(invalid), "reject parcels outside the board")

func _stress() -> void:
	var g := Game.new()
	g.start(2)
	var peak := 0
	for row in 40:
		var x := 0.5 if row % 2 == 0 else 39.5
		if not g.held:
			g.press(Vector2(x, 0.5))
		g.move(Vector2(x, row + 0.5))
		g.move(Vector2(40 - x, row + 0.5))
		frames(g, 3)
		peak = maxi(peak, g.board.flow.parcels.size())
	g.release()
	frames(g, 180)
	check(g.board.remaining == 0 and g.coins == 175, "whole Hard board clears")
	check(peak == g.board.flow.MAX_PARCELS and g.board.flow.discharged == 1600, "coalescence conserves volume")
