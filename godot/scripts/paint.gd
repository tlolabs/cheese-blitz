extends RefCounted

const INK := Color("48200f")
const BROWN := Color("804020")
const CREAM := Color("fff8df")
const LIGHT := Color("fffef4")
const DISPLAY := preload("res://art/lilita.woff2")
const BODY := preload("res://art/nunito.woff2")
const LOGO := preload("res://art/title.webp")
const MOUSE := preload("res://art/mouse.webp")
const COIN := preload("res://art/coin.svg")
const WEDGE := preload("res://art/wedge.svg")
const TOOLS := [preload("res://art/torch.webp"), preload("res://art/slingshot.webp"), preload("res://art/boomerang.webp")]
const LEVEL_COLORS := [Color("7ed633"), Color("ffca2d"), Color("ff8734"), Color("ff6861"), Color("df9aff")]
const PAPER := ["fff6d5", "ffd994", "b56932"]
const LIME := ["8cde32", "48b522", "307d25"]
const ORANGE := ["ff9231", "f45d16", "b13e0f"]
const SELECTED := ["ffe54b", "ffb514", "df6f06"]
const GRAY := ["e6d3ba", "c5aa8b", "99765a"]

static func box(color: Color, radius: float, border := 0, stroke := INK) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(roundi(radius))
	style.corner_detail = 12
	style.border_color = stroke
	style.set_border_width_all(border)
	return style

static func fill(c: CanvasItem, rect: Rect2, color: Color, radius: float, border := 0, stroke := INK) -> void:
	c.draw_style_box(box(color, radius, border, stroke), rect)

static func panel(c: CanvasItem, rect: Rect2, palette: Array, radius := 20.0, depth := 5.0, border := 4) -> void:
	var shadow := box(Color(palette[2]), radius, border)
	shadow.shadow_color = Color("5b241135")
	shadow.shadow_offset = Vector2(0, 6)
	shadow.shadow_size = 5
	c.draw_style_box(shadow, Rect2(rect.position + Vector2(0, depth), rect.size))
	fill(c, rect, Color(palette[1]), radius, border)
	var inset := rect.grow(-border)
	inset.size.y -= maxf(3.0, depth + 1.0)
	fill(c, inset, Color("fffdf1") if palette == PAPER else Color(palette[0]).lightened(0.40), radius - border)
	inset.position.y += 4.0
	inset.size.y -= 4.0
	fill(c, inset, Color(palette[0]), radius - border)

static func picture(c: CanvasItem, tex: Texture2D, center: Vector2, bounds: Vector2, color := Color.WHITE) -> void:
	var fit := bounds / tex.get_size()
	var size := tex.get_size() * minf(fit.x, fit.y)
	c.draw_texture_rect(tex, Rect2(center - size * 0.5, size), false, color)

static func label(c: CanvasItem, value: String, center: Vector2, size: int, color := INK, outline := 0, width := 0.0, font: Font = DISPLAY) -> void:
	var span := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	if width > 0.0 and span > width:
		size = maxi(1, floori(size * width / span))
		span = font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var offset := Vector2(-span * 0.5, (font.get_ascent(size) - font.get_descent(size)) * 0.5)
	var pos := (center + offset).round()
	if outline:
		c.draw_string_outline(font, pos + Vector2.DOWN * maxf(1, size * 0.055), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, INK)
		c.draw_string_outline(font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, INK)
	c.draw_string(font, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

static func tick(c: CanvasItem, center: Vector2, span: float) -> void:
	var points := PackedVector2Array([Vector2(-0.47, 0.0), Vector2(-0.12, 0.34), Vector2(0.45, -0.36)])
	for i in points.size():
		points[i] = center + points[i] * span
	c.draw_polyline(points, Color.WHITE, span * 0.22, true)

static func star(c: CanvasItem, center: Vector2, radius: float, points: int, color: Color, angle := 0.0, inset := 0.58) -> void:
	var polygon := PackedVector2Array()
	for j in points * 2:
		polygon.append(center + Vector2.from_angle(angle + j * PI / points) * radius * (1.0 if j % 2 == 0 else inset))
	c.draw_colored_polygon(polygon, color)
