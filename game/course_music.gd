extends Node

# Track names are stable across tees, rematches and shuffled routes.
const CLUBHOUSE := "magnolia_morning"
const DIRECTORY := "res://game/assets/audio/holes/"
const LEVEL := -21.0
const FADE := 0.85

var selected := CLUBHOUSE
var current := AudioStreamPlayer.new()
var outgoing := AudioStreamPlayer.new()
var stream: AudioStream:
	get: return current.stream
var playing: bool:
	get: return current.playing or outgoing.playing
var _fade: Tween
var _request: HTTPRequest
var _retry_url := ""

func _ready() -> void:
	add_child(current)
	add_child(outgoing)

func select(track: String, enabled: bool) -> void:
	if selected != track:
		_cancel_request()
	selected = track
	if not enabled:
		stop()
		return
	if _request != null or (current.playing and stream.resource_name == track):
		return
	if track == CLUBHOUSE:
		_clubhouse()
		return
	var path := DIRECTORY + track + ".ogg"
	if ResourceLoader.exists(path):
		_play_hole(load(path))
	elif OS.has_feature("web"):
		# The portable website ships these beside index.pck. Only download
		# the current hole, and let the prior cue play until it's ready.
		var base = JavaScriptBridge.get_interface("document").baseURI
		_retry_url = JavaScriptBridge.create_object("URL", track + ".ogg", base).href
		_request = HTTPRequest.new()
		_request.timeout = 12
		add_child(_request)
		_request.request_completed.connect(_downloaded)
		if _request.request(_retry_url) != OK:
			_cancel_request()
			_clubhouse()
	else:
		_clubhouse()

func _downloaded(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	# A slow first frame or a brief connection loss can time out a request
	# while joining a room. Retry once without blocking the first shot.
	if (result != HTTPRequest.RESULT_SUCCESS or code >= 500) and not _retry_url.is_empty():
		var url := _retry_url
		_retry_url = ""
		if _request.request(url) == OK: return
	_request.queue_free()
	_request = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and body.slice(0, 4) == "OggS".to_ascii_buffer():
		_play_hole(AudioStreamOggVorbis.load_from_buffer(body))
	else:
		_clubhouse()

func _cancel_request() -> void:
	if _request == null: return
	_request.request_completed.disconnect(_downloaded)
	_request.cancel_request()
	_request.queue_free()
	_request = null

func _clubhouse() -> void:
	if current.playing and stream.resource_name == CLUBHOUSE: return
	var cue: AudioStreamWAV = preload("res://game/assets/audio/magnolia_morning.wav")
	cue.loop_mode = AudioStreamWAV.LOOP_FORWARD
	cue.loop_end = roundi(cue.get_length() * cue.mix_rate)
	cue.resource_name = CLUBHOUSE
	_play(cue)

func _play_hole(cue: AudioStreamOggVorbis) -> void:
	if cue == null:
		_clubhouse()
		return
	cue.resource_name = selected
	cue.loop = true
	_play(cue)

func _play(cue: AudioStream) -> void:
	_end_fade()
	var next := outgoing
	outgoing = current
	current = next
	current.stream = cue
	current.volume_db = LEVEL
	if outgoing.playing:
		current.volume_linear = 0.0
		_fade = create_tween().set_parallel()
		_fade.tween_property(outgoing, "volume_linear", 0.0, FADE)
		_fade.tween_property(current, "volume_linear", db_to_linear(LEVEL), FADE)
		_fade.chain().tween_callback(_release_outgoing)
	current.play()

func _release_outgoing() -> void:
	outgoing.stop()
	outgoing.stream = null

func _end_fade() -> void:
	if _fade != null: _fade.kill()
	_release_outgoing()

func stop() -> void:
	_cancel_request()
	_end_fade()
	current.stop()
	current.stream = null
