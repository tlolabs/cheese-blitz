extends "res://scripts/buttons.gd"

const WIDE := Vector2(1340, 900)
const TALL := Vector2(720, 1330)
const TIPS := ["Hold or drag to melt the cheese", "Aim the blast to scatter cheese", "Cut on the way out and back"]
var portrait := false
var board_origin: Vector2
var _last := []

func layout(tall: bool) -> void:
	clear_buttons()
	portrait = tall
	size = TALL if portrait else WIDE
	board_origin = Vector2(60, 421) if portrait else Vector2(370, 190)
	var diameter := 78.0 if portrait else 63.0
	var start := Vector2(31, 148) if portrait else Vector2(40, 45)
	for j in 3:
		var id: String = ["help", "sound", "restart"][j]
		var rect := Rect2(start + Vector2(j * (diameter + 14), 0), Vector2.ONE * diameter)
		add_action(id, rect, ["How to play", "Sound", "Restart"][j], draw_round.bind(id))
	add_action("shop", Rect2(493, 148, 196, 78) if portrait else Rect2(1126, 45, 174, 63), "Upgrades", _shop)
	add_action("previous", Rect2(44, 278, 57, 59) if portrait else Rect2(51, 257, 47, 48), "Previous difficulty", draw_arrow.bind(-1.0))
	add_action("next", Rect2(280, 278, 57, 59) if portrait else Rect2(248, 257, 47, 48), "Next difficulty", draw_arrow.bind(1.0))
	add_action("levels", Rect2(102, 254, 177, 105) if portrait else Rect2(98, 243, 150, 91), "Choose difficulty", _level)
	for j in 3:
		var rect := Rect2(31 + 225 * j, 1072, 208, 169) if portrait else Rect2(1029, 315 + 144 * j, 277, 119)
		add_action("tool" + str(j), rect, Game.TOOLS[j], _tool.bind(j))
	_last.clear()
	refresh()

func refresh() -> void:
	if buttons.is_empty():
		return
	var summary := [game.level, game.coins, game.tool, game.muted, game.board.remaining, Array(game.upgrades)]
	if summary == _last:
		return
	_last = summary
	buttons.sound.accessibility_name = "Enable sound" if game.muted else "Mute sound"
	buttons.levels.accessibility_name = "Difficulty, " + Game.NAMES[game.level]
	for index in 3:
		var title := "%s, level %d" % [Game.TOOLS[index], game.upgrades[index] + 1]
		buttons["tool" + str(index)].accessibility_name = title + (", selected" if index == game.tool else "")
	for b in buttons.values():
		b.queue_redraw()
	queue_redraw()

func _draw() -> void:
	if not game:
		return
	var logo_center := Vector2(362, 72) if portrait else Vector2(668, 80)
	Paint.picture(self, Paint.LOGO, logo_center, Vector2(437, 122) if portrait else Vector2(520, 140))
	var badge := logo_center + Vector2(209, 19) if portrait else logo_center + Vector2(249, 24)
	Paint.star(self, badge + Vector2.DOWN * 3, 42, 10, Paint.INK, 0.07, 0.83)
	Paint.star(self, badge, 37, 10, Color("f55425"), 0.07, 0.83)
	Paint.label(self, "2", badge - Vector2(0, 2), 50, Paint.LIGHT, 4)
	if portrait:
		Paint.picture(self, Paint.MOUSE, Vector2(76, 74), Vector2(119, 119))
		_balance(Rect2(317, 154, 160, 66))
		Paint.panel(self, Rect2(31, 247, 658, 120), Paint.PAPER, 28)
		draw_dashed_line(Vector2(353, 265), Vector2(353, 345), Color("e1ac6d"), 3, 8)
		_progress(Vector2(522, 277), 284, true)
	else:
		_balance(Rect2(981, 49, 128, 55))
		Paint.panel(self, Rect2(34, 187, 277, 329), Paint.PAPER, 29, 7)
		Paint.label(self, "DIFFICULTY", Vector2(173, 220), 24, Paint.BROWN)
		draw_dashed_line(Vector2(60, 344), Vector2(284, 344), Color("e1ac6d"), 3, 8)
		_progress(Vector2(173, 380), 230, false)
		Paint.picture(self, Paint.MOUSE, Vector2(173, 673), Vector2(270, 270))
		Paint.label(self, "TOOLS", Vector2(1167, 258), 47, Paint.LIGHT, 7)
		for sign_x in [-1, 1]:
			for j in range(-1, 2):
				var p := Vector2(1167 + sign_x * 87, 258 + 12 * j)
				draw_line(p, p + Vector2(sign_x * (26 - 11 * absi(j)), j * 8), Paint.INK, 6, true)
	var hint_center := Vector2(360, 1291) if portrait else Vector2(670, 859)
	var width := 575.0 if portrait else 452.0
	var height := 55.0 if portrait else 43.0
	Paint.fill(self, Rect2(hint_center - Vector2(width, height) * 0.5, Vector2(width, height)), Color("672c10ed"), height * 0.5, 2)
	Paint.label(self, TIPS[game.tool], hint_center - Vector2.DOWN, 29 if portrait else 23, Paint.CREAM, 0, width - 22)

func _progress(center: Vector2, width: float, compact: bool) -> void:
	var total := game.board.hp.size()
	var left := game.board.remaining
	var title_pos := center + Vector2(-53, 0) if compact else center + Vector2(15, 0)
	Paint.picture(self, Paint.WEDGE, title_pos - Vector2(83, 0), Vector2(35, 32))
	Paint.label(self, "Cheese left", title_pos, 25 if compact else 27)
	var y := 30 if compact else 36
	var meter := Rect2(center + Vector2(-width * 0.5, y - 5), Vector2(width, 41))
	Paint.fill(self, meter, Color("96532d"), 23, 3)
	var bar := meter.grow(-3)
	bar.size.x *= float(left) / total
	if bar.size.x >= 1.0:
		Paint.fill(self, bar, Color("62c728"), minf(18, bar.size.x * 0.5))
		if bar.size.x > 18:
			Paint.fill(self, Rect2(bar.position + Vector2(4, 2), Vector2(bar.size.x - 8, 13)), Color("a3e939"), 9)
	Paint.label(self, "%d / %d" % [left, total], meter.get_center() - Vector2.DOWN, 23, Paint.LIGHT, 4)
	var reward := center + Vector2(90, 0) if compact else center + Vector2(39, 102)
	if not compact:
		Paint.label(self, "Reward", reward - Vector2(84, 0), 22, Paint.BROWN)
	Paint.picture(self, Paint.COIN, reward - Vector2(21, 0), Vector2(32, 32))
	Paint.label(self, "+" + str(Game.REWARDS[game.level]), reward + Vector2(24, 0), 23 if compact else 26)

func _balance(rect: Rect2) -> void:
	Paint.panel(self, rect, Paint.PAPER, rect.size.y * 0.5, 3)
	var center := rect.position + Vector2(30, rect.size.y * 0.5 - 1)
	Paint.picture(self, Paint.COIN, center, Vector2.ONE * (50 if portrait else 43))
	var room := rect.size.x - 72
	Paint.label(self, str(game.coins), center + Vector2(27 + room * 0.5, 0), 33, Paint.INK, 0, room)

func _level(b: Button) -> void:
	var center := b.size * 0.5
	Paint.label(b, Game.NAMES[game.level], center - Vector2(0, 16), 44, Paint.LEVEL_COLORS[game.level], 4, b.size.x - 10)
	var side := game.board.side
	Paint.label(b, "%d × %d" % [side, side], center + Vector2(0, 28), 21, Paint.BROWN)

func _shop(b: Button) -> void:
	Paint.panel(b, Rect2(Vector2.ZERO, b.size), Paint.LIME, 19)
	var center := b.size * 0.5
	for j in 2:
		var start := Vector2(28, center.y - 11 + j * 12)
		var line := PackedVector2Array([start + Vector2(-10, 8), start, start + Vector2(10, 8)])
		b.draw_polyline(line, Color("347327"), 10, true)
		b.draw_polyline(line, Paint.CREAM, 6, true)
	Paint.label(b, "Upgrades", center + Vector2(17, -1), 31, Paint.LIGHT, 3, b.size.x - 55)

func _tool(b: Button, index: int) -> void:
	var selected := index == game.tool
	Paint.panel(b, Rect2(Vector2.ZERO, b.size), Paint.SELECTED if selected else Paint.PAPER, 25, 6)
	var icon := Vector2(104, 50) if portrait else Vector2(58, 57)
	var extent := Vector2.ONE * (101 if selected else 89)
	Paint.picture(b, Paint.TOOLS[index], icon + Vector2(0, 4), extent, Color("7a381431"))
	Paint.picture(b, Paint.TOOLS[index], icon, extent)
	var title := Vector2(104, 111) if portrait else Vector2(186, 42)
	Paint.label(b, Game.TOOLS[index], title, 29 if portrait else 28, Paint.INK, 0, 181 if portrait else 151)
	var level := title + (Vector2(0, 31) if portrait else Vector2(-33, 37))
	Paint.fill(b, Rect2(level - Vector2(35, 13), Vector2(70, 26)), Color("7132051b"), 14)
	Paint.label(b, "Lv. %d" % (1 + game.upgrades[index]), level, 18, Paint.BROWN)
	if not portrait:
		Paint.fill(b, Rect2(231, 69, 28, 29), Color("fffddc99"), 7, 2, Color("a15e32"))
		Paint.label(b, str(1 + index), Vector2(245, 83), 18, Paint.BROWN)
	if selected:
		var badge := Vector2(b.size.x - 11, 10)
		b.draw_circle(badge + Vector2.DOWN * 2.5, 23, Paint.INK, true, -1, true)
		b.draw_circle(badge, 22, Paint.INK, true, -1, true)
		b.draw_circle(badge, 18, Color("64c52b"), true, -1, true)
		Paint.tick(b, badge, 22)
