class_name UILogo
extends Control
## The "REWIND" wordmark: the word plus three blue after-images trailing to the
## left, as if it had just been rewound into place.

@export var text := "REWIND"
@export var font_size := 118

const ECHOES := [Color("1f3555"), Color("2b4b72"), Color("3d6890")]


func _ready() -> void:
	var f := UIStyle.font("heading")
	custom_minimum_size = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size) \
			+ Vector2(0, 4)


func _draw() -> void:
	var f := UIStyle.font("heading")
	var base := Vector2(0, f.get_ascent(font_size))
	var step := font_size * 0.085
	for i in ECHOES.size():
		var offset := Vector2(-step * (ECHOES.size() - i), 0)
		draw_string(f, base + offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ECHOES[i])
	draw_string(f, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UIStyle.TEXT)
