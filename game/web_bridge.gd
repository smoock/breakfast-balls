extends Node

# Observability remains detached and read-only. The separate room bridge accepts
# only the typed messages handled by OnlineSession; it exports no game object.
const PUBLISH_INTERVAL: float=0.25
var game: Node
var elapsed: float=0.0
var browser_window: JavaScriptObject
var browser_document: JavaScriptObject
var browser_canvas: JavaScriptObject
var blur_callback: JavaScriptObject
var visibility_callback: JavaScriptObject
var touch_cancel_callback: JavaScriptObject
var online_callback: JavaScriptObject
var online_browser: JavaScriptObject

func _ready() -> void:
	if not OS.has_feature("web"):
		set_process(false)
		return
	browser_window=JavaScriptBridge.get_interface("window")
	# A player can reload before Godot's filesystem syncs. Keep the browser's
	# swing preference in step with the immediate unlock in the lobby.
	var launcher=browser_window.BreakfastLaunch
	if launcher!=null:
		var style=launcher.inputStyle
		if style=="0" or style=="1": game.input_style=int(style)
		game.input_style_changed.connect(func(value: int): launcher.saveInputStyle(value))
	browser_document=JavaScriptBridge.get_interface("document")
	browser_canvas=browser_document.getElementById("canvas")
	# Hold callback references for the node's lifetime. Browser focus changes are
	# not consistently forwarded as Godot application notifications.
	blur_callback=JavaScriptBridge.create_callback(_on_blur)
	visibility_callback=JavaScriptBridge.create_callback(_on_visibility_change)
	# Capture focus changes before regular page handlers can synthesize releases.
	browser_window.addEventListener("blur",blur_callback,true)
	browser_document.addEventListener("visibilitychange",visibility_callback,true)
	if browser_canvas!=null:
		if str(browser_canvas.dataset.software) == "true":
			var view := preload("res://game/course_view.gd").new()
			view.game = game
			add_child(view)
			# Bound catch-up to half a second. Every tick retains four substeps.
			Engine.max_physics_steps_per_frame = 30
		# The web template translates touchcancel into an ordinary touch release.
		# Clear the gesture during capture, before that release can launch a shot.
		touch_cancel_callback=JavaScriptBridge.create_callback(_on_touch_cancel)
		browser_canvas.addEventListener("touchcancel",touch_cancel_callback,true)
	online_browser=JavaScriptBridge.get_interface("BreakfastOnline")
	if online_browser!=null:
		online_callback=JavaScriptBridge.create_callback(_on_online_message)
		game.online.outbound.connect(_send_online_message)
		online_browser.ready(online_callback)
		game.bengal_discovered.connect(_unlock_bengal)
		# A quick reload can happen before Godot finishes syncing preferences to IndexedDB.
		if online_browser.bengalUnlocked: game.bengal_unlocked=true
		elif game.bengal_unlocked: _unlock_bengal()
	_publish()

func _unlock_bengal() -> void:
	online_browser.unlockBengal()

func _on_online_message(arguments: Array) -> void:
	if arguments.size()!=1 or not arguments[0] is String: return
	game.online.receive(arguments[0])
	_publish()

func _send_online_message(payload: String) -> void:
	if online_browser!=null: online_browser.emit(payload)

func _on_blur(arguments: Array) -> void:
	var event: JavaScriptObject=arguments[0]
	if event.target==browser_canvas and event.relatedTarget!=null and game.hud.mobile_layout:
		var destination: JavaScriptObject=event.relatedTarget
		if destination.tagName in ["INPUT","TEXTAREA"] and destination.parentElement==browser_canvas.parentElement:
			# Godot's virtual keyboard temporarily transfers canvas focus to its own
			# sibling input. Keep both the game and the engine focused for this edit.
			event.stopPropagation()
			return
	if event.target!=browser_window and event.target!=browser_canvas: return
	game.pause_play(true)
	_publish()

func _on_touch_cancel(_arguments: Array) -> void:
	if game.hud.mobile_layout: game.cancel_swing_input()

func _on_visibility_change(_arguments: Array) -> void:
	if browser_document.hidden:
		game.pause_play(true)
		_publish()

func _process(delta: float) -> void:
	elapsed+=delta
	if elapsed<PUBLISH_INTERVAL: return
	elapsed=fmod(elapsed,PUBLISH_INTERVAL)
	_publish()

static func snapshot(source: Node) -> Dictionary:
	var strokes: Array=[]
	var done: Array=[]
	var scores: Array=[]
	var tags: Array=[]
	for player in source.players:
		strokes.append(int(player.strokes))
		done.append(bool(player.done))
		scores.append(player.scores.duplicate())
		tags.append(str(player.tag))
	var touch_targets: Dictionary=source.hud.touch_targets()
	return {
		"schema_version":1,
		"state":source.state,"previous_state":source.previous_state,
		"clubhouse_page":source.hud.clubhouse.page,
		"mobile_layout":source.hud.mobile_layout,"hud_size":[source.hud.size.x,source.hud.size.y],
		"touch_targets":touch_targets,"aim":source.aim,
		"donate_visible":touch_targets.has("donate") if source.hud.mobile_layout else source.hud.donate_button.visible,
		"book_open":source.hud.reading_book,"green_detail":source.hud.yardage_book.green_detail,
		"feedback_visible":source.player_feedback.visible,"feedback_pending":source.player_feedback.pending.size(),
		"ball":{"x":source.ball_pos.x,"y":source.ball_pos.y,"z":source.ball_pos.z},
		"planned_power":source.planned_power, "power_ready":source.power_ready(),
		"preview_distance":source.preview_distance_text() if source.state=="aim" else "",
		"preview_lie":source.preview.get("lie","") if source.state=="aim" else "",
		"fast_flight":source.fast_flight and source.state=="flight","shot_time":source.shot_time,
		"path_offset":source.path_offset,"shot_shape":source.shot_shape,
		"practice_medal":source.drills.last_medal,"practice_streak":source.drills.streak,
		"practice_active":source.practice_active,"practice_station":source.practice_station,
		"tour":source.tour.snapshot(),
		"player_count":source.player_count,"player_index":source.player_index,
		"golfer":source.active_golfer(),"golfer_ratings":source.Data.GOLFER_PROFILES[source.active_golfer()].ratings.duplicate(),
		"club_range":source.club_range(),"contact_speed":source.contact_speed(),
		"contact_error_scale":source.contact_error_scale(),"pressure_reason":source.pressure_reason(),
		"strokes":strokes[source.player_index] if source.player_index<strokes.size() else 0,
		"player_strokes":strokes,"player_done":done,
		"player_scores":scores,"player_tags":tags,
		"shared_records":source.shared_records.books.duplicate(true),"records_status":source.shared_records.status,
		"records_pending":source.shared_records.pending.size(),"name_entry_value":source.name_entry_value,
		"online_active":source.online.active,"online_seat":source.online.seat,
		"online_can_act":source.online.can_control(),"online_pending":source.online.pending,
		"online_revision":source.online.revision,
		"online_view":source.online.view,"online_turn_cue":source.online.turn_cue,
		"online_cover":source.online.cover_seat,"online_recap":source.online.recap,
		"online_result_delay":source.online.result_delay,
		"multiplayer_hint":source.multiplayer_hint(),"pin_target_feet":source.pin_target_feet(),
		"course_index":source.course_index,"course_id":source.Data.COURSES[source.course_index].id,
		"course_preview":source.hud.course_picker.preview,
		"round_holes":source.round_holes.duplicate(),"round_tees":source.round_tees,"tees":source.tees,
		"hole_index":source.hole_index,"hole_number":source.hole_index+1,
		"round_position":source.round_position,"round_length":source.round_length,
		"nine_side":source.nine_side,"amen_corner":source.amen_corner,"overview":source.overview,
		"mode":source.mode,"club":source.club,"charge":source.charge,
		"spin":source.spin,"shot_style":source.shot_style,
		"swing_power":source.swing_power(),"keyboard_charge":source.keyboard_charge,
		"dragging":source.dragging,"aiming_drag":source.aiming_drag,
		"input_style":source.input_style,"settings_open":source.settings_open,
		"help_open":source.help_open,"focus_paused":source.focus_paused,
		"breakfast_offer":source.breakfast_offer,"sound_enabled":source.sound_enabled,
		"music_track":source.music.stream.resource_name if source.music.playing else "",
		"performance":{
			"software_course":source.get_viewport().disable_3d,
			"fps":Engine.get_frames_per_second(),
			"draw_calls":int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives":int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		}
	}

func _publish() -> void:
	if not OS.has_feature("web"): return
	var payload: String=JSON.stringify(snapshot(game))
	JavaScriptBridge.eval("""(() => {
		const freeze = value => {
			if (value && typeof value === 'object') {
				Object.values(value).forEach(freeze);
				Object.freeze(value);
			}
			return value;
		};
		const snapshot = freeze(%s);
		Object.defineProperty(window, '__breakfastBallsState', {
			get: () => snapshot, configurable: true, enumerable: true
		});
	})();"""%payload,true)

func _exit_tree() -> void:
	if browser_window!=null: browser_window.removeEventListener("blur",blur_callback,true)
	if browser_document!=null: browser_document.removeEventListener("visibilitychange",visibility_callback,true)
	if browser_canvas!=null:
		browser_canvas.removeEventListener("touchcancel",touch_cancel_callback,true)
