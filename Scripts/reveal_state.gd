extends Node
## Before / after the reveal. Autoloaded as "Reveal" (Project Settings > Globals).
##
## Before the reveal the town is bright under the "Summer Puffs" sky. After it, colours drain
## out of the world (an Environment colour adjustment, so every texture is affected without
## touching any materials), the sky turns to "Thunderstorm", and the sun and fog go grey.
##
## The change is staged so it feels like the life drains out: colour goes first, then the sun
## dims, and the storm rolls in last. The clouds keep their shape and position the whole
## time; they only darken and thicken. The background music fades out completely, then
## assets/audio/background_music_bad.mp3 fades in from its start and loops.
##
## From story code:  Reveal.set_revealed(true)          # drains over transition_time
##                   Reveal.set_revealed(false, 0.0)    # instant
## Debug keys (debug builds only):  hold N and M together to switch: drains the world, or
## brings the life back if it's already drained.

signal reveal_changed(revealed: bool)

const StylizedSkyLib := preload("res://addons/stylized_skies/stylized_sky.gd")
const NORMAL_SKY: ShaderMaterial = preload("res://addons/stylized_skies/presets/day_summer_puffs.tres")
const REVEALED_SKY: ShaderMaterial = preload("res://addons/stylized_skies/presets/weather_thunderstorm.tres")

# --- Tuning: how dull the world gets after the reveal ---
var transition_time := 10.0           ## seconds for the drain when no duration is given
var restore_time := 3.0               ## seconds for M to bring the life back
var bad_music_path := "res://assets/audio/background_music_bad.mp3"
## Sky settings that decide where clouds are and what shape they are. Blending these makes the
## clouds slide and morph, so they stay at the Summer Puffs values.
const FIXED_SKY_PARAMS := [&"cloud_seed", &"cumulus_seed", &"bank_seed", &"cumulus_scale",
		&"cloud_scale", &"cirrus_scale", &"bank_height", &"cloud_wind", &"sun_direction"]
var sky_energy := 1.0                 ## background brightness of the stylized sky
var revealed_saturation := 0.2        ## 1 = normal colours, 0 = greyscale
var revealed_brightness := 0.85
var revealed_contrast := 1.08
var revealed_light_energy_scale := 0.45
var revealed_ambient_scale := 0.6
var revealed_fog_albedo := Color(0.55, 0.57, 0.6)
var revealed_fog_emission := Color(0.12, 0.13, 0.15)
var debug_keys_enabled := true

var revealed := false

var _t := 0.0                         # 0 = normal, 1 = revealed
var _scene: Node
var _env: Environment
var _light: DirectionalLight3D
var _sky_mat: ShaderMaterial
var _base := {}
var _tween: Tween
var _music: AudioStreamPlayer         # the scene's normal background music
var _bad_music: AudioStreamPlayer     # the drained version, owned by this autoload
var _music_db := 0.0
var _pulsing := false                # a pulse() muffles the music but never stops it


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	# Re-hook whenever the main scene changes (e.g. after change_scene_to_file).
	var scene := get_tree().current_scene
	if scene != _scene:
		_scene = scene
		_bind_scene(scene)
	# Keep the normal music silent once the world is drained, even if something restarts it.
	if _t >= 0.999 and is_instance_valid(_music) and _music.playing:
		_music.stop()


func set_revealed(value: bool, duration: float = -1.0) -> void:
	_pulsing = false
	if duration < 0.0:
		duration = transition_time
	revealed = value
	var target := 1.0 if value else 0.0
	if _tween:
		_tween.kill()
	if duration <= 0.0 or _env == null:
		_apply(target)
	else:
		_tween = create_tween()
		_tween.tween_method(_apply, _t, target, duration * absf(target - _t))
	reveal_changed.emit(value)


## Sets how drained the world is directly (0 = normal, 1 = fully drained), with no tween.
## The free-the-child ending calls this every frame as you walk home.
func set_amount(t: float) -> void:
	_pulsing = false
	if _tween:
		_tween.kill()
	var was := revealed
	revealed = t > 0.0
	_apply(clampf(t, 0.0, 1.0))
	if revealed != was:
		reveal_changed.emit(revealed)


## A short dip toward the drained look that comes back on its own (the "stay" ending uses it
## so the child is never quite gone). Leaves the music alone apart from a brief muffle.
func pulse(peak: float = 0.35, seconds: float = 3.0) -> void:
	if revealed or _env == null or (_tween and _tween.is_running()):
		return
	_pulsing = true
	_tween = create_tween()
	_tween.tween_method(_apply, _t, peak, seconds * 0.35).set_trans(Tween.TRANS_SINE)
	_tween.tween_interval(seconds * 0.15)
	_tween.tween_method(_apply, peak, 0.0, seconds * 0.5).set_trans(Tween.TRANS_SINE)
	_tween.tween_callback(func() -> void: _pulsing = false)


func toggle() -> void:
	set_revealed(not revealed)


func _unhandled_input(event: InputEvent) -> void:
	if not (debug_keys_enabled and OS.is_debug_build()):
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# N and M must be held together, so a stray key press can't switch the world.
		var key: Key = event.physical_keycode
		var combo := (key == KEY_N and Input.is_physical_key_pressed(KEY_M)) \
				or (key == KEY_M and Input.is_physical_key_pressed(KEY_N))
		if not combo:
			return
		if revealed:
			set_revealed(false, restore_time)
			print("[Reveal] normal world")
		else:
			set_revealed(true)
			print("[Reveal] draining the world")


func _bind_scene(scene: Node) -> void:
	_env = null
	_light = null
	if scene == null:
		return

	# Prefer the WorldEnvironment / sun that sit directly under the scene root
	# (minigame scenes carry their own for standalone testing).
	var we := scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null:
		var found := scene.find_children("*", "WorldEnvironment", true, false)
		if found.size() > 0:
			we = found[0] as WorldEnvironment
	if we == null or we.environment == null:
		return
	_env = we.environment

	_light = scene.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	if _light == null:
		var lights := scene.find_children("*", "DirectionalLight3D", true, false)
		if lights.size() > 0:
			_light = lights[0] as DirectionalLight3D

	_base = {
		"ambient": _env.ambient_light_energy,
		"fog_albedo": _env.volumetric_fog_albedo,
		"fog_emission": _env.volumetric_fog_emission,
	}
	if _light:
		_base["light_color"] = _light.light_color
		_base["light_energy"] = _light.light_energy

	# Swap the sky for a private copy of the Summer Puffs preset that we can blend.
	_sky_mat = NORMAL_SKY.duplicate() as ShaderMaterial
	for param in FIXED_SKY_PARAMS:   # cloud layout stays Summer Puffs for good
		var v = StylizedSkyLib.get_param(NORMAL_SKY, param)
		if typeof(v) == TYPE_INT:
			v = float(v)   # presets store whole numbers as ints; float uniforms reject those
		_sky_mat.set_shader_parameter(param, v)
	if _env.sky == null:
		_env.sky = Sky.new()
	_env.sky.sky_material = _sky_mat
	_env.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_env.background_mode = Environment.BG_SKY
	_env.background_energy_multiplier = sky_energy

	_bind_music(scene)
	_apply(_t)


func _bind_music(scene: Node) -> void:
	_music = null
	for n in scene.find_children("*", "AudioStreamPlayer", true, false):
		var p := n as AudioStreamPlayer
		if p.stream and p.stream.resource_path.get_file().begins_with("background_music"):
			_music = p
			break
	if _bad_music == null and ResourceLoader.exists(bad_music_path):
		_bad_music = AudioStreamPlayer.new()
		_bad_music.stream = load(bad_music_path)
		_bad_music.finished.connect(_bad_music.play)   # loop
		add_child(_bad_music)
	if _music:
		_music_db = _music.volume_db
	if _bad_music:
		_bad_music.stop()


func _apply(t: float) -> void:
	_t = t
	if _env == null:
		return

	# Each part of the world gives up at its own pace.
	var colour_t := smoothstep(0.0, 0.75, t)
	var light_t := smoothstep(0.1, 0.9, t)
	var sky_t := smoothstep(0.3, 1.0, t)
	_apply_music(t)

	StylizedSkyLib.blend(_sky_mat, NORMAL_SKY, REVEALED_SKY, sky_t, FIXED_SKY_PARAMS)
	_sky_mat.set_shader_parameter("sun_from_light0", true)  # sun disc follows the scene's sun

	_env.adjustment_enabled = t > 0.001
	_env.adjustment_saturation = lerpf(1.0, revealed_saturation, colour_t)
	_env.adjustment_brightness = lerpf(1.0, revealed_brightness, light_t)
	_env.adjustment_contrast = lerpf(1.0, revealed_contrast, colour_t)

	_env.ambient_light_energy = lerpf(_base["ambient"], _base["ambient"] * revealed_ambient_scale, light_t)
	_env.volumetric_fog_albedo = (_base["fog_albedo"] as Color).lerp(revealed_fog_albedo, sky_t)
	_env.volumetric_fog_emission = (_base["fog_emission"] as Color).lerp(revealed_fog_emission, sky_t)

	if _light and _base.has("light_color"):
		var storm_light: Color = REVEALED_SKY.get_meta("light_color", Color(0.66, 0.7, 0.77))
		_light.light_color = (_base["light_color"] as Color).lerp(storm_light, light_t)
		_light.light_energy = lerpf(_base["light_energy"], _base["light_energy"] * revealed_light_energy_scale, light_t)


func _apply_music(t: float) -> void:
	# 0 -> 0.35: the normal music fades out.  0.35 -> 0.45: quiet.  0.45 -> 0.8: bad music fades in.
	if not is_instance_valid(_music) or _bad_music == null:
		return
	if _pulsing:
		t = minf(t, 0.3)
	var good := 1.0 - smoothstep(0.0, 0.35, t)
	var bad := smoothstep(0.45, 0.8, t)

	if good <= 0.001:
		if _music.playing:
			_music.stop()          # stop() does not fire "finished", so it will not loop back
	elif not _music.playing:
		_music.play()
	_music.volume_db = _music_db + linear_to_db(maxf(good, 0.0001))

	if bad <= 0.001:
		if _bad_music.playing:
			_bad_music.stop()
	elif not _bad_music.playing:
		_bad_music.play()          # from the start of the track
	_bad_music.volume_db = _music_db + linear_to_db(maxf(bad, 0.0001))
