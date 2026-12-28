extends RefCounted

## Save things that can still change the board. Flashes, crumbs and trails
## are cosmetic and can safely disappear when the game is closed.
const Weapons = preload("res://scripts/weapons.gd")
const Flow = preload("res://scripts/flow.gd")

static func capture(weapons: Weapons) -> Dictionary:
	var state := {"drops": [], "bombs": [], "blades": []}
	for p in weapons.cheese.flow.parcels:
		state.drops.append([p.pos.x, p.pos.y, p.vel.x, p.vel.y, p.heat, p.mass, p.lip_time])
	for bomb in weapons.bombs:
		if bomb.elapsed < bomb.flight + Weapons.WAVE_TIME:
			state.bombs.append([bomb.target.x, bomb.target.y, bomb.power, bomb.elapsed, bomb.wave])
	for blade in weapons.blades:
		state.blades.append([blade.target.x, blade.target.y, blade.power, blade.u, Array(blade.touched)])
	return state

static func _numbers(row: Array, count: int) -> bool:
	for i in count:
		var v: Variant = row[i]
		if not (v is float or v is int) or not is_finite(v):
			return false
	return true

static func _valid_shot(row: Array, weapons: Weapons) -> bool:
	return _numbers(row, 4) and weapons.cheese.index(Vector2(row[0], row[1])) >= 0 \
		and row[2] >= 1 and row[2] <= 4 and row[2] == int(row[2]) and row[3] >= 0 and row[3] <= 1

static func restore(state: Variant, weapons: Weapons) -> bool:
	if not state is Dictionary:
		return false
	for name in ["drops", "bombs", "blades"]:
		var rows: Variant = state.get(name, [])
		var limit := Flow.MAX_PARCELS if name == "drops" else 3
		if not rows is Array or rows.size() > limit:
			return false
		for row in rows:
			if not row is Array or row.size() != (7 if name == "drops" else 5):
				return false
			match name:
				"drops":
					if not _numbers(row, 7):
						return false
					var p := Flow.Parcel.new()
					p.pos = Vector2(row[0], row[1])
					p.vel = Vector2(row[2], row[3])
					if weapons.cheese.index(p.pos) < 0 or p.vel.length() > 500.0:
						return false
					if row[4] < 0 or row[4] > 15 or row[5] < 0.25 or row[5] > 6400 or row[6] < 0 or row[6] > 1:
						return false
					p.heat = row[4]
					p.mass = row[5]
					p.lip_time = row[6]
					weapons.cheese.flow.parcels.append(p)
				"bombs":
					if not _valid_shot(row, weapons) or not _numbers(row, 5):
						return false
					weapons.sling(Vector2(row[0], row[1]), int(row[2]))
					var bomb := weapons.bombs.back() as Weapons.Bomb
					bomb.elapsed = row[3]
					bomb.wave = row[4]
					bomb.exploded = bomb.wave >= 0.0
				"blades":
					if not _valid_shot(row, weapons) or not row[4] is Array or row[4].size() != weapons.cheese.hp.size():
						return false
					for flags in row[4]:
						if not (flags is float or flags is int) or flags < 0 or flags > 3 or flags != int(flags):
							return false
					weapons.throw_blade(Vector2(row[0], row[1]), int(row[2]))
					var blade := weapons.blades.back() as Weapons.Blade
					blade.u = row[3]
					blade.touched = PackedByteArray(row[4])
	return true
