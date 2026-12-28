extends RefCounted

## One square can have multiple layers. Temperature is measured relative to
## room temperature, with 1 unit of heat approximately the onset of melting.
const Flow = preload("res://scripts/flow.gd")
const MELT_POINT := 0.72
const DIFFUSIVITY := 0.64
const LATENT_HEAT := 0.92
const COOLING := 0.62
const MAX_HEAT := 15.0
# Higher powers need extra energy to offset heat lost while successive
# layers melt. An isolated tap can melt one cold layer per power level.
const ENERGY := [3.35, 5.5, 8.95, 14.8]

var side: int
var layers: int
var hp := PackedByteArray()
var temperature := PackedFloat32Array()
var melted := PackedFloat32Array()
var flow: Flow
var remaining: int
var revision := 0
var hot := false
var _scratch := PackedFloat32Array()

func _init(width: int, thickness: int) -> void:
	side = width
	layers = thickness
	remaining = side * side
	hp.resize(remaining)
	hp.fill(thickness)
	temperature.resize(remaining)
	melted.resize(remaining)
	_scratch.resize(remaining)
	flow = Flow.new(side)

func index(point: Vector2) -> int:
	if point.x < 0 or point.y < 0 or point.x >= side or point.y >= side:
		return -1
	return int(point.y) * side + int(point.x)

func center(i: int) -> Vector2:
	@warning_ignore("integer_division")
	return Vector2(i % side + 0.5, i / side + 0.5)

func torch(i: int, power: int) -> void:
	if i < 0 or i >= hp.size():
		return
	hot = true
	var point := center(i)
	var energy := float(ENERGY[power - 1])
	temperature[i] = minf(MAX_HEAT, temperature[i] + energy)
	flow.warm(point, energy)
	# A flame held in a hole reaches its rim, so holding and dragging
	# are both useful. Each pulse can also preheat nearby intact squares.
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var other := index(point + d)
		if other >= 0:
			var spill := minf(6.0, energy) * (0.09 if hp[i] else 0.34)
			temperature[other] = minf(MAX_HEAT, temperature[other] + spill)
	revision += 1

func strike(i: int, amount: int) -> void:
	if hp[i] == 0:
		return
	hp[i] = maxi(0, hp[i] - amount)
	if hp[i] == 0:
		remaining -= 1
		melted[i] = 0.0
	revision += 1

func step(dt: float) -> void:
	if not hot and flow.parcels.is_empty():
		return
	flow.step(dt, hp, temperature)
	# Explicit five-point diffusion. Reflect at the board boundary.
	# Read the entire previous field before swapping buffers, so the
	# simulation does not favour the scan direction.
	hot = false
	for i in hp.size():
		var t := temperature[i]
		var sum := 0.0
		if i >= side:
			sum += temperature[i - side] - t
		if i + side < hp.size():
			sum += temperature[i + side] - t
		if i % side != 0:
			sum += temperature[i - 1] - t
		if i % side != side - 1:
			sum += temperature[i + 1] - t
		var loss := COOLING if hp[i] else 1.25
		t += dt * (DIFFUSIVITY * sum - loss * t)
		if t > MELT_POINT and hp[i]:
			var prior := melted[i]
			var delta := minf(1.0 - prior, dt * minf(3.3 + 0.94 * t, (t - MELT_POINT) * 9.0))
			melted[i] = prior + delta
			t -= LATENT_HEAT * delta
			# Latent heat is consumed continuously. Release a quarter tile of
			# liquid at a time, rather than deleting a square on contact.
			for quarter in range(int(prior * 4.0), int(melted[i] * 4.0)):
				flow.pour(center(i), t, quarter)
			if melted[i] >= 1.0:
				melted[i] = 0.0
				strike(i, 1)
		if t > 0.002:
			hot = true
			_scratch[i] = t
		else:
			_scratch[i] = 0.0
	var old := temperature
	temperature = _scratch
	_scratch = old
	revision += 1
