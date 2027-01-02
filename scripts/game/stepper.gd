extends HBoxContainer
## "How many?" for the shops and the workbench:  [-] 3 [+] [Max].  A click changes it by one; holding the button
## down keeps going, slowly at first and then fast. It only picks the number: the Buy, Sell or Craft button beside
## it does the rest, so nobody spends anything by leaning on it.

signal picked(n: int)

const WAIT := 0.35        # held this long before it starts to run
const SLOW := 0.11        # then a step this often...
const FAST := 0.03        # ...and after RUN_UP steps, this often
const RUN_UP := 10

var n := 1
var most := 1

var _less: Button
var _more: Button
var _max: Button
var _num: Label
var _dir := 0             # which way a held button runs (0 = none held)
var _t := 0.0
var _ran := 0


func setup(start: int, limit: int, with_max: bool, num_color: Color) -> void:
	add_theme_constant_override("separation", 4)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	most = maxi(1, limit)
	n = clampi(start, 1, most)
	_less = _btn("-", 34.0)
	_num = Label.new()
	_num.custom_minimum_size = Vector2(34, 0)
	_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_num.add_theme_font_size_override("font_size", 18)
	_num.add_theme_color_override("font_color", num_color)
	add_child(_num)
	_more = _btn("+", 34.0)
	_less.button_down.connect(_hold.bind(-1))
	_more.button_down.connect(_hold.bind(1))
	_less.button_up.connect(_let_go)
	_more.button_up.connect(_let_go)
	if with_max:
		_max = _btn("Max", 54.0)
		_max.pressed.connect(func():
			Sfx.play("ui")
			pick(most))
	_show()


func _btn(text: String, w: float) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, 0)
	add_child(b)
	return b


func pick(v: int) -> void:
	v = clampi(v, 1, most)
	if v == n:
		return
	n = v
	_show()
	picked.emit(n)


func _show() -> void:
	_num.text = str(n)
	_less.disabled = n <= 1
	_more.disabled = n >= most
	if _max:
		_max.disabled = n >= most


func _hold(dir: int) -> void:
	_dir = dir
	_t = WAIT
	_ran = 0
	Sfx.play("ui")
	pick(n + dir)


func _let_go() -> void:
	_dir = 0


func _process(delta: float) -> void:
	if _dir == 0:
		return
	_t -= delta
	while _t <= 0.0 and _dir != 0:
		_ran += 1
		_t += SLOW if _ran < RUN_UP else FAST
		if (_dir > 0 and n >= most) or (_dir < 0 and n <= 1):
			_dir = 0
			return
		pick(n + _dir)
