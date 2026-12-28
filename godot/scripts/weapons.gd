extends RefCounted

const Cheese = preload("res://scripts/cheese.gd")
const MAX_SHARDS := 180
const WAVE_TIME := 0.14
const BLADE_RADIUS := 0.64

signal cue(name: String)

class Bomb:
	var origin: Vector2
	var target: Vector2
	var power: int
	var radius: float
	var elapsed := 0.0
	var flight: float
	var exploded := false
	var wave := -0.01

	func position() -> Vector2:
		var u := clampf(elapsed / flight, 0.0, 1.0)
		return origin.lerp(target, u) + Vector2.UP * (4.0 * u * (1.0 - u) * 0.18 * origin.y)

class Blade:
	var origin: Vector2
	var target: Vector2
	var power: int
	var duration: float
	var u := 0.0
	var touched := PackedByteArray()

	# The blade overshoots the aim point and crosses it on both legs.
	# Its lateral offset changes sign on the way back, cutting a second arc.
	func position(t: float) -> Vector2:
		var axis := target - origin
		var reach := sin(PI * t) / 0.9
		var bend := sin(TAU * t) * clampf((1.0 - reach) * 2.25, -1.0, 1.0)
		return origin + axis * reach + axis.orthogonal() * (0.19 * bend)

class Shard:
	var pos: Vector2
	var vel: Vector2
	var angle: float
	var spin: float
	var size: float
	var life: float
	var shade: int

class Flame:
	var pos: Vector2
	var age := 0.0

var cheese: Cheese
var bombs: Array[Bomb] = []
var blades: Array[Blade] = []
var shards: Array[Shard] = []
var flames: Array[Flame] = []
var kick := 0.0
var _rng := RandomNumberGenerator.new()

func _init(board: Cheese) -> void:
	cheese = board
	_rng.seed = 3321

func light(i: int, power: int) -> void:
	cheese.torch(i, power)
	var f := Flame.new()
	f.pos = cheese.center(i)
	if flames.size() >= 96:
		flames.pop_front()
	flames.append(f)
	cue.emit("torch")

func blast_radius(power: int) -> float:
	return 2.18 + 0.23 * (power - 1)

func sling(target: Vector2, power: int) -> void:
	var bomb := Bomb.new()
	bomb.origin = Vector2(-0.02, 0.89) * cheese.side
	bomb.target = target
	bomb.power = power
	bomb.radius = blast_radius(power)
	bomb.flight = 0.2 + 0.19 * bomb.origin.distance_to(target) / cheese.side
	bombs.append(bomb)
	cue.emit("launch")

func blade_path(target: Vector2, power: int) -> Blade:
	var blade := Blade.new()
	blade.origin = Vector2(-0.065, 0.90) * cheese.side
	blade.target = target
	blade.power = power
	blade.duration = 0.95 - 0.08 * (power - 1)
	return blade

func throw_blade(target: Vector2, power: int) -> void:
	var blade := blade_path(target, power)
	blade.touched.resize(cheese.hp.size())
	blades.append(blade)
	cue.emit("slice")

func _scatter(point: Vector2, velocity: Vector2, amount: int, scale: float) -> void:
	for k in amount:
		var piece := Shard.new()
		piece.pos = point + Vector2(_rng.randf_range(-0.22, 0.22), _rng.randf_range(-0.22, 0.22))
		piece.vel = velocity.rotated(_rng.randf_range(-0.38, 0.38)) * _rng.randf_range(0.73, 1.12)
		piece.angle = _rng.randf_range(-PI, PI)
		piece.spin = _rng.randf_range(-19.0, 19.0)
		piece.size = scale * _rng.randf_range(0.13, 0.36)
		piece.life = _rng.randf_range(0.48, 0.85)
		piece.shade = _rng.randi_range(0, 2)
		if shards.size() == MAX_SHARDS:
			shards.pop_front()
		shards.append(piece)

func _detonate(bomb: Bomb) -> void:
	bomb.exploded = true
	kick = 1.0
	cue.emit("bomb")
	var reach := bomb.radius * 1.7
	var impulse := (1.3 + bomb.power * 0.14) * cheese.side
	cheese.flow.impulse(bomb.target, reach, impulse)
	for shard in shards:
		var radial := shard.pos - bomb.target
		shard.vel += radial.normalized() * impulse * maxf(0.0, 1.0 - radial.length() / reach)

func _shock(bomb: Bomb) -> void:
	var t := (bomb.elapsed - bomb.flight) / WAVE_TIME
	var radius := bomb.radius * sqrt(minf(1.0, t))
	if radius <= bomb.wave:
		return
	var n := cheese.side
	var origin := bomb.target
	for y in range(maxi(0, int(origin.y - radius)), mini(n, int(origin.y + radius) + 1)):
		for x in range(maxi(0, int(origin.x - radius)), mini(n, int(origin.x + radius) + 1)):
			var i := y * n + x
			if not cheese.hp[i]:
				continue
			var offset := cheese.center(i) - origin
			var distance := offset.length()
			if distance > radius or distance <= bomb.wave:
				continue
			var pressure := 1.0 - distance / bomb.radius
			# Peak overpressure fractures an extra layer near the center.
			var damage := bomb.power + int(pressure + 0.22 * cheese.temperature[i] > 0.7)
			cheese.strike(i, damage)
			var axis := offset.normalized() if distance > 0.01 else Vector2.UP.rotated(_rng.randf_range(-PI, PI))
			var velocity := axis * n * (0.33 + pressure * 0.82) + Vector2.UP * (n * 0.11)
			_scatter(cheese.center(i), velocity, 1 if cheese.hp[i] else 3, 1.1)
	bomb.wave = radius

func _cut(blade: Blade, a: Vector2, b: Vector2, leg: int) -> void:
	# Sweep a capsule, rather than testing a single point each frame. Each
	# of the two leg bits can be consumed only once per square per throw.
	var low := a.min(b) - Vector2.ONE * BLADE_RADIUS
	var high := a.max(b) + Vector2.ONE * BLADE_RADIUS
	var n := cheese.side
	var tangent := (b - a).normalized()
	for y in range(maxi(0, int(low.y)), mini(n, int(high.y) + 1)):
		for x in range(maxi(0, int(low.x)), mini(n, int(high.x) + 1)):
			var i := y * n + x
			if not cheese.hp[i] or blade.touched[i] & leg:
				continue
			var center := cheese.center(i)
			var closest := Geometry2D.get_closest_point_to_segment(center, a, b)
			if center.distance_squared_to(closest) > BLADE_RADIUS * BLADE_RADIUS:
				continue
			blade.touched[i] |= leg
			cheese.strike(i, blade.power)
			var normal := tangent.orthogonal()
			if normal.dot(center - closest) < 0.0:
				normal = -normal
			_scatter(center, (normal * 0.31 + tangent * 0.19) * n, 2, 0.72)
	cheese.flow.impulse(b, 1.15, n * 0.14)

func _step_blade(blade: Blade, dt: float) -> void:
	var start := blade.u
	blade.u = minf(1.0, start + dt / blade.duration)
	# Split at the turn, even if a physics step straddles it.
	if start < 0.5:
		_cut(blade, blade.position(start), blade.position(minf(0.5, blade.u)), 1)
		if blade.u >= 0.5:
			cue.emit("return")
	if blade.u > 0.5:
		_cut(blade, blade.position(maxf(start, 0.5)), blade.position(blade.u), 2)

func _step_shards(dt: float) -> void:
	var side := cheese.side
	for i in range(shards.size() - 1, -1, -1):
		var s := shards[i]
		s.life -= dt
		s.vel.y += 1.65 * side * dt
		s.vel *= 1.0 - 0.9 * dt
		s.pos += s.vel * dt
		s.angle += s.spin * dt
		# Lose kinetic energy against the wooden frame.
		if s.pos.x < 0.0 or s.pos.x > side:
			s.vel.x *= -0.48
			s.spin *= -0.6
			s.pos.x = clampf(s.pos.x, 0.0, side)
		if s.pos.y < 0.0:
			s.pos.y = 0.0
			s.vel.y = absf(s.vel.y) * 0.4
		if s.pos.y > side or s.life <= 0.0:
			shards.remove_at(i)

func step(dt: float) -> void:
	kick = maxf(0.0, kick - 4.8 * dt)
	_step_shards(dt)
	for f in flames:
		f.age += dt
	while not flames.is_empty() and flames[0].age > 0.24:
		flames.pop_front()
	for i in range(bombs.size() - 1, -1, -1):
		var bomb := bombs[i]
		bomb.elapsed += dt
		if bomb.elapsed >= bomb.flight:
			if not bomb.exploded:
				_detonate(bomb)
			_shock(bomb)
		if bomb.elapsed > bomb.flight + 0.48:
			bombs.remove_at(i)
	for i in range(blades.size() - 1, -1, -1):
		_step_blade(blades[i], dt)
		if blades[i].u >= 1.0:
			blades.remove_at(i)
