extends RefCounted

const Cheese = preload("res://scripts/cheese.gd")
const Weapons = preload("res://scripts/weapons.gd")
const MotionSave = preload("res://scripts/motion_save.gd")
const NAMES := ["Easy", "Medium", "Hard", "Super Hard", "Impossible"]
const SIZES := [20, 30, 40, 40, 40]
const LAYERS := [1, 1, 1, 2, 4]
const REWARDS := [50, 100, 175, 300, 500]
const TOOLS := ["Blowtorch", "Slingshot", "Boomerang"]
const PRICES := [50, 125, 250]
const INTERVALS := [0.16, 0.53, 1.0]
const NONE := Vector2(-1, -1)
const MAX_COINS := 9007199254740991

signal cue(name: String)
signal changed
signal won
signal reset

var level := 0
var tool := 0
var coins := 0
var upgrades := PackedByteArray([0, 0, 0])
var muted := false
var reduced_motion := false
var board: Cheese
var weapons: Weapons
var cleared := false
var aim := NONE
var held := false
var _queued := NONE
var _cooldowns := PackedFloat32Array([0, 0, 0])

func _init() -> void:
	start(0)

func start(index: int) -> void:
	if index < 0 or index >= NAMES.size():
		return
	var fresh := Cheese.new(SIZES[index], LAYERS[index])
	_attach(index, Weapons.new(fresh))

func _attach(index: int, arsenal: Weapons) -> void:
	cancel()
	level = index
	weapons = arsenal
	board = weapons.cheese
	weapons.cue.connect(cue.emit)
	_cooldowns.fill(0.0)
	cleared = board.remaining == 0
	reset.emit()
	changed.emit()

func select(index: int) -> void:
	if index >= 0 and index < TOOLS.size() and not cleared:
		held = false
		_queued = NONE
		tool = index
		changed.emit()

func price(index: int) -> int:
	if index < 0 or index >= TOOLS.size() or upgrades[index] == PRICES.size():
		return -1
	return PRICES[upgrades[index]]

func upgrade(index: int) -> bool:
	var cost := price(index)
	if cost < 0 or cost > coins:
		return false
	coins -= cost
	upgrades[index] += 1
	cue.emit("coin")
	changed.emit()
	return true

func cooldown(index: int) -> float:
	return INTERVALS[index] * (1.0 - upgrades[index] * 0.11)

func _fire(point: Vector2) -> void:
	var i := board.index(point)
	if i < 0 or cleared:
		return
	var power := int(upgrades[tool]) + 1
	match tool:
		0: weapons.light(i, power)
		1: weapons.sling(board.center(i), power)
		2: weapons.throw_blade(board.center(i), power)
	_cooldowns[tool] = cooldown(tool)

func press(point: Vector2) -> void:
	if held or board.index(point) < 0 or cleared:
		return
	held = true
	aim = point
	# A quick tap during cooldown still fires on release when ready.
	if _cooldowns[tool] <= 0.0:
		_fire(point)
		changed.emit()
	else:
		_queued = point

func move(point: Vector2, assisted := -1) -> void:
	var before := aim
	aim = point if board.index(point) >= 0 else NONE
	if not held or aim == NONE or board.index(before) == board.index(aim):
		return
	if tool == 0:
		if _queued != NONE:
			_fire(_queued)
			_queued = NONE
		# Fill gaps between events even when the finger outruns the frame rate.
		if before == NONE:
			before = point
		var distance := (point.floor() - before.floor()).abs()
		var count := maxi(1, int(maxf(distance.x, distance.y)))
		var last := board.index(before) if before != point else -1
		for j in range(1, count + 1):
			var sample := before.lerp(point, float(j) / count)
			var i := board.index(sample)
			if i != last and i != assisted:
				_fire(sample)
				last = i

func release() -> void:
	held = false

func cancel() -> void:
	release()
	aim = NONE
	_queued = NONE

func step(dt: float) -> void:
	for k in _cooldowns.size():
		_cooldowns[k] = maxf(0.0, _cooldowns[k] - dt)
	if not cleared and _cooldowns[tool] <= 0.0:
		if _queued != NONE:
			_fire(_queued)
			_queued = NONE
		elif held and aim != NONE:
			_fire(aim)
	var flying := not weapons.bombs.is_empty() or not weapons.blades.is_empty()
	var previous := board.revision
	weapons.step(dt)
	board.step(dt)
	if not cleared and board.remaining == 0:
		cleared = true
		coins = mini(MAX_COINS, coins + REWARDS[level])
		cancel()
		changed.emit()
		won.emit()
	elif (flying or board.revision != previous) and not cleared:
		changed.emit()

func snapshot() -> Dictionary:
	return {
		"version": 2, "level": level, "tool": tool, "coins": coins,
		"upgrades": Array(upgrades), "muted": muted, "reduced_motion": reduced_motion,
		"cells": Array(board.hp), "temperature": Array(board.temperature), "melted": Array(board.melted),
		"motion": MotionSave.capture(weapons) if not cleared else {},
		"cooldowns": Array(_cooldowns),
	}

static func _integer_in(value: Variant, high: int) -> bool:
	return (value is int or value is float) and value >= 0 and value <= high and int(value) == value

func restore(data: Dictionary) -> bool:
	# Also accepts the original browser save. Validate first, so a malformed
	# save cannot leave the game partially restored or duplicate a reward.
	var version: Variant = data.get("version", 1)
	if not _integer_in(version, 2) or version < 1:
		return false
	if not _integer_in(data.get("level"), 4) or not _integer_in(data.get("tool"), 2):
		return false
	if not _integer_in(data.get("coins"), MAX_COINS):
		return false
	var ranks: Variant = data.get("upgrades")
	if not ranks is Array or ranks.size() != 3:
		return false
	for rank in ranks:
		if not _integer_in(rank, 3):
			return false
	var idx := int(data.level)
	var cells: Variant = data.get("cells")
	if not cells is Array or cells.size() != SIZES[idx] * SIZES[idx]:
		return false
	for value in cells:
		if not _integer_in(value, LAYERS[idx]):
			return false
	for name in ["temperature", "melted"]:
		if not data.has(name):
			continue
		var values: Variant = data[name]
		if not values is Array or values.size() != cells.size():
			return false
		for value in values:
			if not (value is float or value is int) or not is_finite(value) or value < 0:
				return false
			if (name == "temperature" and value > Cheese.MAX_HEAT) or (name == "melted" and value >= 1.0):
				return false
	var delays: Variant = data.get("cooldowns", [0, 0, 0])
	if not delays is Array or delays.size() != 3:
		return false
	for value in delays:
		if not (value is float or value is int) or not is_finite(value) or value < 0 or value > 1.0:
			return false
	var restored := Cheese.new(SIZES[idx], LAYERS[idx])
	restored.hp = PackedByteArray(cells)
	restored.remaining = restored.hp.size() - restored.hp.count(0)
	if data.has("temperature"):
		restored.temperature = PackedFloat32Array(data.temperature)
		restored.hot = restored.temperature.count(0.0) != restored.hp.size()
	if data.has("melted"):
		restored.melted = PackedFloat32Array(data.melted)
	var arsenal := Weapons.new(restored)
	if not MotionSave.restore(data.get("motion", {}), arsenal):
		return false
	coins = int(data.coins)
	tool = int(data.tool)
	upgrades = PackedByteArray(ranks)
	muted = data.get("muted") is bool and data.muted
	reduced_motion = data.get("reduced_motion") is bool and data.reduced_motion
	_attach(idx, arsenal)
	_cooldowns = PackedFloat32Array(delays)
	return true
