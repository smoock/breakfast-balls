extends Control

# Continue the native boot image while the first clubhouse frame comes into view.
const FADE_START := 0.85
const DURATION := 1.3
# Highlights on the lettering, the ball's wake and the fried egg, in artwork UVs.
const GLINTS := [
	Vector2(0.143, 0.199), Vector2(0.419, 0.288), Vector2(0.524, 0.484),
	Vector2(0.692, 0.104), Vector2(0.862, 0.049), Vector2(0.937, 0.340),
]
const STAR := [
	Vector2(0, -1), Vector2(0.13, -0.14), Vector2(0.78, 0), Vector2(0.13, 0.14),
	Vector2(0, 1), Vector2(-0.13, 0.14), Vector2(-0.78, 0), Vector2(-0.13, -0.14),
]

var artwork: Texture2D
var elapsed := 0.0

static func should_animate() -> bool:
	# The OS can report -1 when it doesn't expose a motion preference.
	if DisplayServer.get_name() == "headless" or DisplayServer.accessibility_should_reduce_animation() == 1:
		return false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa"):
			return false
	return true

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	artwork = load(ProjectSettings.get_setting("application/boot_splash/image"))

func _input(event: InputEvent) -> void:
	if event.is_pressed():
		# A tap on the mascot shouldn't select a golfer behind the opaque art.
		if modulate.a > 0.5 and (event is InputEventMouseButton or event is InputEventScreenTouch):
			get_viewport().set_input_as_handled()
		queue_free()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= DURATION:
		queue_free()
		return
	modulate.a = 1.0 - smoothstep(FADE_START, DURATION, elapsed)
	queue_redraw()

func _draw() -> void:
	var fit := size / artwork.get_size()
	var extent := artwork.get_size() * minf(fit.x, fit.y)
	var origin := (size - extent) * 0.5
	var bar := Vector2(size.x, origin.y) if origin.y > 0.0 else Vector2(origin.x, size.y)
	var pine: Color = ProjectSettings.get_setting("application/boot_splash/bg_color")
	draw_rect(Rect2(Vector2.ZERO, bar), pine)
	draw_rect(Rect2(size - bar, bar), pine)
	draw_texture_rect(artwork, Rect2(origin, extent), false)
	# Trace the gold arc from the clubhouse to the ball.
	var t := clampf(elapsed / FADE_START, 0.0, 1.0)
	var trail := Vector2(0.390, 0.707).bezier_interpolate(
		Vector2(0.149, 0.763), Vector2(0.591, 0.938), Vector2(0.610, 0.653), t)
	_glint(origin + trail * extent, extent.y * 0.048, t)
	for i in GLINTS.size():
		var radius := extent.y * minf(0.062, GLINTS[i].y)
		_glint(origin + GLINTS[i] * extent, radius, (elapsed - i * 0.13) / 0.35)

func _glint(at: Vector2, radius: float, phase: float) -> void:
	if phase <= 0.0 or phase >= 1.0:
		return
	draw_set_transform(at, 0.35 * (phase - 0.5), Vector2.ONE * radius * sin(PI * phase))
	draw_circle(Vector2.ZERO, 0.45, Color(1, 0.8, 0.24, 0.2), true, -1, true)
	draw_colored_polygon(STAR, Color("ffffed"))
