extends Node2D

## Draw into an additive density buffer. The liquid shader thresholds and
## lights this field once, so adjacent drops join and stretch into ribbons.
const Flow = preload("res://scripts/flow.gd")
const RESOLUTION := 512
var flow: Flow
var kernel: ImageTexture

func _init() -> void:
	var image := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	for y in 48:
		for x in 48:
			var r := (Vector2(x, y) - Vector2(23.5, 23.5)).length_squared() / (24.0 * 24.0)
			var weight := pow(maxf(0.0, 1.0 - r), 3.0)
			image.set_pixel(x, y, Color(weight, weight, 0.0, 1.0))
	kernel = ImageTexture.create_from_image(image)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = additive

func _draw() -> void:
	if not flow:
		return
	var pixels := float(RESOLUTION) / flow.side
	for p in flow.parcels:
		var r := minf(1.25, 0.48 * sqrt(p.mass * 4.0)) * pixels
		var stretch := 1.0 + minf(0.85, absf(p.vel.y) / flow.side)
		var extent := Vector2(r / sqrt(stretch), r * stretch)
		draw_texture_rect(kernel, Rect2(p.pos * pixels - extent, extent * 2.0), false, Color(1, clampf(p.heat * 0.7, 0.0, 1.0), 0))
