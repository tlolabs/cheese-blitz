extends "res://scripts/buttons.gd"

const TITLES := {
	"help": "How to play", "shop": "Upgrades", "levels": "Difficulty",
	"confirm": "Restart level?", "win": "Cheese cleared!", "conflict": "Progress changed"
}
const HEIGHTS := {"help": 682, "shop": 625, "levels": 650, "confirm": 330, "win": 588, "conflict": 315}
const HOW := [
	["Hold to heat the cheese or drag a trail.", "Hot cheese melts and runs downhill."],
	["Bombs break cheese in a widening ring.", "Blast a pool to send it flying."],
	["Throw through the target and back.", "The return arc makes a second cut."],
]
var page := ""
var destination := 0
var saving := true

func open(which: String) -> void:
	clear_buttons()
	page = which
	size = Vector2(650, HEIGHTS[page])
	show()
	if page not in ["win", "conflict"]:
		add_action("close", Rect2(565, 24, 55, 55), "Close", draw_round.bind("close"))
	match page:
		"levels":
			for i in 5:
				add_action("pick" + str(i), Rect2(44, 107 + i * 103, 562, 82), Game.NAMES[i], _level_row.bind(i))
		"help":
			_text("motion", Rect2(42, 572, 340, 67), "Use full motion" if game.reduced_motion else "Reduce motion", Paint.PAPER)
			_text("done", Rect2(403, 572, 201, 67), "Got it!", Paint.LIME)
		"confirm":
			_text("close2", Rect2(65, 207, 235, 73), "Cancel", Paint.PAPER)
			_text("start", Rect2(350, 207, 235, 73), "Restart" if destination == game.level else "Switch", Paint.LIME)
		"shop":
			for i in 3:
				var price := game.price(i)
				var b := add_action("buy" + str(i), Rect2(437, 182 + 117 * i, 163, 69), "Upgrade " + Game.TOOLS[i], _price.bind(i))
				b.disabled = price < 0 or price > game.coins
				if b.disabled:
					b.mouse_default_cursor_shape = Control.CURSOR_ARROW
			_text("done", Rect2(197, 515, 256, 66), "Done", Paint.LIME)
		"win":
			_text("play", Rect2(45, 362, 259, 73), "Play again", Paint.PAPER)
			if game.level < 4:
				_text("advance", Rect2(324, 362, 281, 73), "Next · " + Game.NAMES[game.level + 1], Paint.LIME)
			else:
				_text("levels", Rect2(324, 362, 281, 73), "Choose level", Paint.LIME)
			_text("shop", Rect2(194, 461, 262, 72), "Upgrades", Paint.LIME)
		"conflict":
			_text("reload", Rect2(175, 197, 300, 67), "Reload game", Paint.LIME)
	var first: Button = buttons.values()[0]
	if page == "levels":
		first = buttons["pick" + str(game.level)]
	elif page == "win":
		first = buttons.get("advance", buttons.play)
	elif buttons.has("done"):
		first = buttons.done
	first.grab_focus()
	queue_redraw()

func _text(id: String, rect: Rect2, title: String, palette: Array) -> void:
	add_action(id, rect, title, draw_text_button.bind(title, palette))

func _level_row(b: Button, i: int) -> void:
	Paint.panel(b, Rect2(Vector2.ZERO, b.size), Paint.SELECTED if i == game.level else Paint.PAPER, 19)
	Paint.label(b, Game.NAMES[i], Vector2(109, 38), 33, Paint.INK, 0, 187)
	Paint.label(b, "%d × %d" % [Game.SIZES[i], Game.SIZES[i]], Vector2(292, 24), 23, Paint.BROWN)
	var thick: int = Game.LAYERS[i]
	Paint.label(b, "%d layer%s" % [thick, "" if thick == 1 else "s"], Vector2(292, 52), 21, Paint.BROWN)
	Paint.picture(b, Paint.COIN, Vector2(421, 40), Vector2.ONE * 43)
	Paint.label(b, "+" + str(Game.REWARDS[i]), Vector2(495, 39), 30)

func _price(b: Button, i: int) -> void:
	var price := game.price(i)
	Paint.panel(b, Rect2(Vector2.ZERO, b.size), Paint.GRAY if b.disabled else Paint.LIME, 18)
	if price < 0:
		Paint.label(b, "Max", b.size * 0.5, 30)
	else:
		Paint.picture(b, Paint.COIN, Vector2(43, 33), Vector2.ONE * 42)
		Paint.label(b, str(price), Vector2(103, 33), 32, Paint.CREAM, 3)

func _draw() -> void:
	if page.is_empty():
		return
	Paint.panel(self, Rect2(Vector2.ZERO, size), Paint.PAPER, 39, 9, 6)
	var title: String = TITLES[page]
	if page == "confirm" and destination != game.level:
		title = "Switch to " + Game.NAMES[destination] + "?"
	Paint.label(self, title, Vector2(325, 57), 49, Paint.INK, 0, 455)
	match page:
		"help":
			for i in 3:
				var y := 142 + i * 108
				Paint.picture(self, Paint.TOOLS[i], Vector2(90, y + 12), Vector2(87, 87))
				Paint.label(self, Game.TOOLS[i], Vector2(371, y - 18), 28)
				for j in 2:
					_body(HOW[i][j], 371, y + 11 + j * 26, 452)
			draw_dashed_line(Vector2(45, 436), Vector2(605, 436), Color("da9951"), 3, 8)
			_body("Choose a tool with 1, 2 or 3. Aim with the arrow keys.", 325, 465)
			_body("Hold Space to use it. Press Esc to pause.", 325, 494)
			Paint.label(self, "Saved on this device" if saving else "Storage unavailable. This session only.", Vector2(325, 534), 22, Paint.BROWN)
		"shop":
			Paint.picture(self, Paint.COIN, Vector2(272, 119), Vector2.ONE * 48)
			Paint.label(self, str(game.coins), Vector2(359, 118), 34, Paint.INK, 0, 114)
			for i in 3:
				var y := 215 + 117 * i
				Paint.picture(self, Paint.TOOLS[i], Vector2(91, y), Vector2(96, 92))
				Paint.label(self, "%s   Lv. %d" % [Game.TOOLS[i], 1 + game.upgrades[i]], Vector2(277, y - 18), 29, Paint.INK, 0, 264)
				Paint.label(self, "Power %d   ·   %.2f s" % [1 + game.upgrades[i], game.cooldown(i)], Vector2(278, y + 18), 22, Paint.BROWN)
		"confirm":
			_body("This resets the current board.", 325, 125)
			_body("You keep your coins and upgrades.", 325, 158)
		"win":
			Paint.picture(self, Paint.MOUSE, Vector2(325, 175), Vector2.ONE * 156)
			Paint.label(self, Game.NAMES[game.level] + " complete!", Vector2(325, 272), 30, Paint.BROWN)
			Paint.picture(self, Paint.COIN, Vector2(267, 319), Vector2.ONE * 53)
			Paint.label(self, "+" + str(Game.REWARDS[game.level]), Vector2(358, 317), 39)
		"conflict":
			_body("Another window saved newer progress.", 325, 116)
			_body("Reload to keep playing from that save.", 325, 150)

func _body(value: String, x: float, y: float, width := 557.0) -> void:
	Paint.label(self, value, Vector2(x, y), 23, Paint.BROWN, 0, width, Paint.BODY)
