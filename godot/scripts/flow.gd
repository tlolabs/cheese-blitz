extends RefCounted

## A thin film running over the face of a vertical cheese board. Positions and
## velocities are in tiles and tiles/second. Each parcel carries volume and heat.
## Neighbour forces act in equal/opposite pairs, including across merged parcels.
const MAX_PARCELS := 512
const SUPPORT := 1.0
# Only a thin surface layer touches a falling drop on first contact.
# Masses are in tiles. A smaller surface mass gives a longer melt trail.
const SURFACE_MASS := 0.025

class Parcel:
	var pos: Vector2
	var vel: Vector2
	var heat: float
	var mass := 0.25
	var lip_time := 0.0
	var force := Vector2.ZERO
	var link := -1

var parcels: Array[Parcel] = []
var discharged := 0.0
var side: int
var _heads := PackedInt32Array()
var _rng := RandomNumberGenerator.new()

func _init(width: int) -> void:
	side = width
	_heads.resize(side * side)
	_rng.seed = 349033

func pour(center: Vector2, heat: float, quarter: int) -> void:
	var drop := Parcel.new()
	drop.pos = center + Vector2(0.19 if quarter % 2 else -0.19, 0.2 if quarter < 2 else -0.2)
	drop.vel = Vector2(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0.25, 1.4))
	drop.heat = clampf(heat, 0.7, 2.3)
	if parcels.size() < MAX_PARCELS:
		parcels.append(drop)
		return
	# Rapid sweeps can liquefy an entire row. Keep work bounded without
	# discarding its mass, momentum or heat.
	var closest := parcels[0]
	var best := INF
	for p in parcels:
		var d := p.pos.distance_squared_to(drop.pos)
		if d < best:
			best = d
			closest = p
	var fraction := drop.mass / (drop.mass + closest.mass)
	closest.pos = closest.pos.lerp(drop.pos, fraction)
	closest.vel = closest.vel.lerp(drop.vel, fraction)
	closest.heat = lerpf(closest.heat, drop.heat, fraction)
	closest.mass += drop.mass

func impulse(origin: Vector2, radius: float, power: float) -> void:
	for p in parcels:
		var offset := p.pos - origin
		var falloff := 1.0 - offset.length() / radius
		if falloff > 0.0:
			var normal := offset.normalized() if offset.length_squared() > 0.0001 else Vector2.UP
			p.vel += normal * power * falloff / sqrt(p.mass * 4.0)
			p.lip_time = 0.3

func warm(point: Vector2, energy: float) -> void:
	for p in parcels:
		var d := p.pos.distance_squared_to(point)
		if d < 1.5:
			p.heat = minf(2.3, p.heat + energy * (1.0 - d / 1.5))

func _interact(p: Parcel, q: Parcel, dt: float) -> void:
	var delta := q.pos - p.pos
	var d2 := delta.length_squared()
	if d2 >= SUPPORT * SUPPORT or d2 < 0.000001:
		return
	var distance := sqrt(d2)
	var weight := 1.0 - distance / SUPPORT
	var axis := delta / distance
	var rest := minf(0.74, 0.46 * sqrt((p.mass + q.mass) * 2.0))
	# Repulsion resists compression. The attractive tail forms threads
	# between departing drops. Cold cheese resists shear more strongly.
	var pressure := maxf(rest - distance, 0.0) * 360.0
	var cohesion := minf(distance - rest, 0.18) * 23.0
	var viscosity := 7.0 / (0.45 + (p.heat + q.heat) * 0.5)
	var pair := (axis * (cohesion - pressure) + (q.vel - p.vel) * viscosity) * weight * 0.25
	p.force += pair
	q.force -= pair
	var exchange := (q.heat - p.heat) * weight * dt * 0.45
	p.heat += exchange / p.mass
	q.heat -= exchange / q.mass

func _wet_surface(p: Parcel, next: Vector2, hp: PackedByteArray, temperature: PackedFloat32Array) -> void:
	# A blast can send a drop across more than one row in a tick. Heat the
	# cheese it actually crosses, once per downward crossing. The usual
	# contact exchange handles any further time spent on that square.
	for row in range(int(p.pos.y) + 1, mini(side, int(next.y) + 1)):
		var t := (row - p.pos.y) / (next.y - p.pos.y)
		var col := floori(lerpf(p.pos.x, next.x, t))
		if col < 0 or col >= side:
			break
		var cell := row * side + col
		if hp[cell] and p.heat > temperature[cell]:
			# Bring the drop and the exposed surface to thermal equilibrium.
			p.heat = lerpf(temperature[cell], p.heat, p.mass / (p.mass + SURFACE_MASS))
			temperature[cell] = p.heat

func step(dt: float, hp: PackedByteArray, temperature: PackedFloat32Array) -> void:
	if parcels.is_empty():
		return
	# A linked cell list makes each pair interact once, even at boundaries.
	_heads.fill(-1)
	for i in parcels.size():
		var p := parcels[i]
		p.force = Vector2.ZERO
		var x := int(p.pos.x)
		var y := int(p.pos.y)
		for row in range(maxi(0, y - 1), mini(side, y + 2)):
			for col in range(maxi(0, x - 1), mini(side, x + 2)):
				var j := _heads[row * side + col]
				while j >= 0:
					var q := parcels[j]
					_interact(p, q, dt)
					j = q.link
		p.link = _heads[y * side + x]
		_heads[y * side + x] = i

	for i in range(parcels.size() - 1, -1, -1):
		var p := parcels[i]
		var cell := int(p.pos.y) * side + int(p.pos.x)
		var touching := hp[cell] > 0
		if touching:
			# Coalesced parcels can outweigh one tile. Do not exchange
			# more energy than would equalize both temperatures.
			var transfer := (p.heat - temperature[cell]) * minf(dt * 1.75, 1.0 / (1.0 + p.mass))
			p.heat -= transfer
			temperature[cell] += transfer * p.mass
		p.heat *= 1.0 - dt * 0.46
		var drag := (4.3 if touching else 1.9) / (0.56 + p.heat)
		p.vel = (p.vel + (Vector2(0.0, 1.85 * side) + p.force / p.mass) * dt) / (1.0 + drag * dt)
		var next := p.pos + p.vel * dt
		if next.y < 0.0:
			next.y = 0.0
			p.vel.y *= -0.33
		# Pool on the lip of a cut. Hot, fast or heavy drops spill over it
		# sooner. A neighbouring opening gives the film a path around it.
		var below := cell + side
		if not touching and below < hp.size() and hp[below] and next.y >= floorf(p.pos.y) + 0.94:
			p.lip_time += dt
			if p.lip_time < 0.23 / (0.55 + p.heat + p.mass) and p.vel.y < side * 0.75:
				var x := int(p.pos.x)
				if x > 0 and not hp[below - 1]:
					p.vel.x -= 28.0 * dt
				elif x < side - 1 and not hp[below + 1]:
					p.vel.x += 28.0 * dt
				next.y = floorf(p.pos.y) + 0.94
				p.vel.y = 0.0
		else:
			p.lip_time = 0.0
		if int(next.y) > int(p.pos.y):
			_wet_surface(p, next, hp, temperature)
		if next.x < 0.0 or next.x >= side or next.y >= side:
			discharged += p.mass
			parcels.remove_at(i)
			continue
		p.pos = next
