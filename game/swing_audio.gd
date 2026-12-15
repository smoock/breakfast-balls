extends Node

# Generate short mono samples once. A separate voice for each layer keeps the
# downswing, strike and spray of sand audible together on Web Audio too.
const RATE := 22050
const SWISH_LEAD := 0.16
var samples: Dictionary[StringName, AudioStreamWAV] = {}
var voices: Array[AudioStreamPlayer] = []
var next_voice := 0

func _ready() -> void:
	for i in range(4):
		var voice := AudioStreamPlayer.new()
		voices.append(voice)
		add_child(voice)
	_build_samples()

func stop() -> void:
	for voice in voices:
		voice.stop()
		voice.stream = null

func _play(cue: StringName, gain: float = 1.0, pitch: float = 1.0) -> void:
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stream = samples[cue]
	voice.volume_linear = gain
	voice.pitch_scale = pitch
	voice.play()

func swish(speed: float) -> void:
	_play(&"swish", clampf(speed / 52.0, 0.12, 1.0))

func strike(club: int, speed: float, quality: float, lie: String) -> void:
	var strength := clampf(speed / (6.0 if club == 13 else 50.0), 0, 1)
	var cue := &"putt" if club == 13 else &"wood" if club <= 3 else &"iron"
	_play(cue, 0.48 + 0.52 * strength, 0.84 + 0.10 * strength + 0.12 * quality)
	if lie == "BUNKER":
		_play(&"sand", 0.8, 1.1)

func land(lie: String, speed: float) -> void:
	var strength := clampf(speed / 26.0, 0, 1)
	_play(&"sand" if lie == "BUNKER" else &"turf", 0.3 + 0.7 * strength, 0.86 + 0.22 * strength)

func splash() -> void:
	_play(&"splash")

func sink(celebrate: bool) -> void:
	_play(&"cup")
	if celebrate:
		chime()

func chime() -> void:
	_play(&"chime")

func crack() -> void:
	_play(&"egg")

func _blank(seconds: float) -> PackedFloat32Array:
	var mix := PackedFloat32Array()
	mix.resize(roundi(seconds * RATE))
	return mix

# Exponentially damped resonances with an optional pitch sweep in Hz/s.
func _ring(mix: PackedFloat32Array, delay: float, hz: float, gain: float, decay: float, sweep: float = 0.0) -> void:
	var start := roundi(delay * RATE)
	for i in range(start, mini(mix.size(), start + ceili(8.0 * RATE / decay))):
		var t := float(i - start) / RATE
		mix[i] += gain * exp(-t * decay) * sin(TAU * t * (hz + sweep * t * 0.5))

func _noise(mix: PackedFloat32Array, rng: RandomNumberGenerator, smoothing: float, gain: float, decay: float, swell: float = 0.0) -> void:
	var filtered := 0.0
	for i in range(mix.size()):
		var t := float(i) / RATE
		filtered = lerpf(filtered, rng.randf_range(-1, 1), smoothing)
		var env := pow(t / swell, 2) if t < swell else exp(-(t - swell) * decay)
		mix[i] += filtered * gain * env

func _store(cue: StringName, mix: PackedFloat32Array) -> void:
	var stream := AudioStreamWAV.new()
	stream.resource_name = cue
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	var pcm := PackedByteArray()
	pcm.resize(mix.size() * 2)
	for i in range(mix.size()):
		var tail := minf(1.0, (mix.size() - i - 1) / 110.0)
		pcm.encode_s16(i * 2, roundi(clampf(mix[i] * tail, -1, 1) * 32767))
	stream.data = pcm
	samples[cue] = stream

func _build_samples() -> void:
	# Local randomness leaves hole selection and all gameplay untouched.
	var rng := RandomNumberGenerator.new()
	rng.seed = 843
	var mix := _blank(0.3)
	_noise(mix, rng, 1.0, 0.30, 65)
	_ring(mix, 0, 1046, 0.10, 18)
	_store(&"egg", mix)

	mix = _blank(0.33)
	_noise(mix, rng, 0.13, 0.52, 26, SWISH_LEAD - 0.02)
	_store(&"swish", mix)

	# A hollow driver with a ringing crown, a shorter iron click and a soft tap.
	mix = _blank(0.28)
	_noise(mix, rng, 0.92, 0.30, 120)
	_ring(mix, 0, 265, 0.27, 64, -1300)
	_ring(mix, 0, 1730, 0.14, 75)
	_ring(mix, 0, 3440, 0.10, 21)
	_store(&"wood", mix)
	mix = _blank(0.19)
	_noise(mix, rng, 0.67, 0.30, 49)
	_ring(mix, 0, 470, 0.26, 100)
	_ring(mix, 0, 2860, 0.19, 54)
	_store(&"iron", mix)
	mix = _blank(0.14)
	_noise(mix, rng, 0.54, 0.14, 180)
	_ring(mix, 0, 810, 0.22, 95)
	_ring(mix, 0, 2110, 0.09, 57)
	_store(&"putt", mix)

	mix = _blank(0.16)
	_noise(mix, rng, 0.24, 0.25, 56)
	_ring(mix, 0, 195, 0.21, 49, -1050)
	_store(&"turf", mix)
	mix = _blank(0.31)
	_noise(mix, rng, 0.45, 0.26, 16, 0.012)
	_ring(mix, 0, 135, 0.16, 60)
	_store(&"sand", mix)
	mix = _blank(0.59)
	_noise(mix, rng, 0.23, 0.40, 9, 0.026)
	_ring(mix, 0, 118, 0.24, 18, 790)
	for i in range(18):
		_ring(mix, rng.randf_range(0.05, 0.44), rng.randf_range(370, 1670), 0.045, 46, 3200)
	_store(&"splash", mix)

	# The ball hits the liner, drops, then rattles to rest. A soft D-major
	# arpeggio in the key of Magnolia Morning answers the last bounce.
	mix = _blank(0.33)
	for tap in [[0.0, 930, 0.19], [0.076, 470, 0.23], [0.128, 680, 0.13], [0.164, 590, 0.07]]:
		_ring(mix, tap[0], tap[1], tap[2], 50)
		_ring(mix, tap[0], tap[1] * 2.72, tap[2] * 0.6, 75)
	_store(&"cup", mix)
	mix = _blank(0.88)
	for i in range(3):
		var hz: float = [587.33, 739.99, 880.0][i]
		_ring(mix, 0.205 + i * 0.085, hz, 0.10, 9)
		_ring(mix, 0.205 + i * 0.085, hz * 2.01, 0.025, 13)
	_store(&"chime", mix)
