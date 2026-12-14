extends CanvasLayer
## Waking up at the start of the game: two plain black bars (one from the top, one from
## the bottom, straight edges) slide open and shut a few times while the screen is blurry, and every dialogue line makes it a little
## clearer until it is sharp by the last line.
##
## Made and driven by dialogue/dialogue_trigger.gd when a dialogue JSON has
## "wake_up_effect": true (dialogue/opening_mom.json). It sits below the dialogue box
## (canvas layer 1), so the text stays crisp; only the world is blurred.

const SHADER := """
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur : hint_range(0.0, 6.0) = 4.0;   // mip level: 0 = sharp
uniform float openness : hint_range(0.0, 1.0) = 0.0; // 0 = eyes shut, 1 = wide open

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE * (1.0 + blur * 2.5);
	vec3 c = textureLod(screen_tex, uv, blur).rgb * 0.4;
	c += textureLod(screen_tex, uv + vec2(px.x, px.y), blur).rgb * 0.15;
	c += textureLod(screen_tex, uv + vec2(-px.x, px.y), blur).rgb * 0.15;
	c += textureLod(screen_tex, uv + vec2(px.x, -px.y), blur).rgb * 0.15;
	c += textureLod(screen_tex, uv + vec2(-px.x, -px.y), blur).rgb * 0.15;

	// A drowsy vignette that fades as the eyes clear.
	float vig = smoothstep(0.85, 0.25, length(uv - 0.5));
	c *= mix(1.0, vig, clamp(blur / 4.0, 0.0, 1.0) * 0.6);

	// Two flat black bars, straight horizontal edges, meeting in the middle when shut.
	float half_open = openness * 0.5;
	float eye = step(abs(uv.y - 0.5), half_open);
	if (openness >= 0.999) {
		eye = 1.0;
	}
	COLOR = vec4(c * eye, 1.0);
}
"""

## Blur at the first line (mip level). Clears to 0 by the last line.
@export var start_blur := 4.5
## How far the bars are open after each step of the opening blinks: [target, seconds] pairs.
var blink_steps := [
	[0.0, 0.9], [0.28, 2.0], [0.04, 1.0], [0.04, 0.7],
	[0.5, 1.8], [0.12, 0.8], [0.12, 0.5],
	[0.78, 1.7], [0.4, 0.6], [1.0, 2.0],
]

var _rect: ColorRect
var _mat: ShaderMaterial
var _blur_tween: Tween
var _lid_tween: Tween
var _progress := 0.0
var _finished := false
var _crosshair_layer: CanvasLayer = null   # the player's "+" looks odd on closed eyes


func _ready() -> void:
	layer = 0
	_mat = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = SHADER
	_mat.shader = shader
	_mat.set_shader_parameter("blur", start_blur)
	_mat.set_shader_parameter("openness", 0.0)
	_rect = ColorRect.new()
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	var flow := get_node_or_null("/root/GameFlow")
	if flow:
		flow.block_hud(self)
	var player := get_tree().get_first_node_in_group("player")
	if player:
		var ui := player.get_node_or_null("InteractionUI")
		if ui is CanvasLayer and ui.visible:
			ui.visible = false
			_crosshair_layer = ui
	_lid_tween = create_tween()
	var previous := 0.0
	for step in blink_steps:
		_lid_tween.tween_method(_set_openness, previous, float(step[0]), float(step[1])) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		previous = float(step[0])


## 0 at the first line, 1 at the last: the blur clears as the dialogue goes on.
func set_progress(fraction: float) -> void:
	if _finished:
		return
	var first_line := _progress == 0.0
	_progress = clampf(fraction, 0.0, 1.0)
	var target := start_blur * (1.0 - _progress)
	if _blur_tween:
		_blur_tween.kill()
	_blur_tween = create_tween()
	_blur_tween.tween_method(_set_blur, _blur(), target, 1.6).set_trans(Tween.TRANS_SINE)
	# A slow blink now and then once the eyes are open.
	if not first_line and _progress < 0.95 and _lid_done() and randf() < 0.6:
		_blink()


## The dialogue is over: wide awake. Fades away and frees itself.
func finish() -> void:
	if _finished:
		return
	_finished = true
	if _blur_tween:
		_blur_tween.kill()
	if _lid_tween:
		_lid_tween.kill()
	var t := create_tween().set_parallel()
	t.tween_method(_set_blur, _blur(), 0.0, 0.8)
	t.tween_method(_set_openness, _openness(), 1.0, 0.9)
	t.chain().tween_callback(_done)


func _done() -> void:
	var flow := get_node_or_null("/root/GameFlow")
	if flow:
		flow.unblock_hud(self)
	queue_free()


func _exit_tree() -> void:
	var flow := get_node_or_null("/root/GameFlow")
	if flow:
		flow.unblock_hud(self)
	if is_instance_valid(_crosshair_layer):
		_crosshair_layer.visible = true


func _blink() -> void:
	_lid_tween = create_tween()
	_lid_tween.tween_method(_set_openness, 1.0, 0.15, 0.55).set_trans(Tween.TRANS_SINE)
	_lid_tween.tween_method(_set_openness, 0.15, 1.0, 1.0).set_trans(Tween.TRANS_SINE)


func _lid_done() -> bool:
	return _lid_tween == null or not _lid_tween.is_running()


func _openness() -> float:
	return float(_mat.get_shader_parameter("openness"))


func _blur() -> float:
	return float(_mat.get_shader_parameter("blur"))


func _set_openness(v: float) -> void:
	_mat.set_shader_parameter("openness", v)


func _set_blur(v: float) -> void:
	_mat.set_shader_parameter("blur", v)
