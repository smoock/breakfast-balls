extends Node

# Local records remain available on disk. This separate book contains only
# server-confirmed shared records; old browser totals are never auto-imported.
const Data=preload("res://game/data.gd")
const LEGACY_COURSE: String="magnolia"
var game: Node
var course_books: Dictionary={}
var books: Dictionary:
	get: return course_books.get(_course_id(),{})
var request_course: String=""
var pending: Array=[]
var status: String="Open to load shared records."
var storage_path: String="user://shared_records_v1.json"
var endpoint: String="https://breakfast-balls.vercel.app/api/leaderboard"
var request: HTTPRequest
var busy: bool=false
var submitted_count: int=0
var retry_in: float=0.0
var refresh_in: float=0.0

func _ready() -> void:
	request=HTTPRequest.new(); request.timeout=12.0; add_child(request)
	request.request_completed.connect(_completed)
	if OS.has_feature("web"):
		var location=JavaScriptBridge.get_interface("location")
		endpoint=str(location.origin)+"/api/leaderboard"
	if FileAccess.file_exists(storage_path):
		var file:=FileAccess.open(storage_path,FileAccess.READ)
		var saved=JSON.parse_string(file.get_as_text()) if file else null
		if saved is Dictionary:
			if saved.get("pending") is Array: pending=saved.pending
			# The original v1 file held a single pair of Magnolia tee books.
			if _valid_books(saved.get("books")): course_books[LEGACY_COURSE]=saved.books
			if saved.get("course_books") is Dictionary:
				for id in saved.course_books:
					if _valid_books(saved.course_books[id]): course_books[id]=saved.course_books[id]
	if not books.is_empty(): status="Saved shared records · Refreshing when opened."

func _course_id() -> String:
	return Data.COURSES[game.course_index].id

func available() -> bool:
	return game!=null and not game.qa_mode and DisplayServer.get_name()!="headless"

func book(tees: int) -> Dictionary:
	return books.get("club" if tees==1 else "championship",game._default_leaderboard())

func submit(kind: String,value: float,tag: String,tees: int) -> void:
	if not available() or not game.records_enabled: return
	pending.append({"id":Crypto.new().generate_random_bytes(16).hex_encode(),"kind":kind,
		"value":value,"name":tag,"tees":tees,"course_id":_course_id()})
	_save()
	refresh()

func refresh() -> void:
	if not available() or busy: return
	retry_in=0.0
	_send()

func _process(delta: float) -> void:
	if not available() or busy: return
	retry_in=maxf(0.0,retry_in-delta); refresh_in=maxf(0.0,refresh_in-delta)
	if retry_in>0.0: return
	if not pending.is_empty() or (game.state=="leaderboard" and refresh_in<=0.0): _send()

func _send() -> void:
	# Offline rounds can span multiple courses. Drain in order, grouping
	# consecutive events for one course per transaction, regardless of the menu.
	request_course=_course_id() if pending.is_empty() else pending[0].get("course_id",LEGACY_COURSE)
	var payload: Dictionary={"op":"read","course_id":request_course}
	submitted_count=0
	for i in mini(16,pending.size()):
		if pending[i].get("course_id",LEGACY_COURSE)!=request_course: break
		submitted_count+=1
	if submitted_count>0:
		payload.op="submit" if request_course==LEGACY_COURSE else "submit_course"
		payload.events=pending.slice(0,submitted_count)
	busy=true; status="Syncing shared records…" if submitted_count>0 else "Loading shared records…"
	var error: Error=request.request(endpoint,PackedStringArray(["Content-Type: application/json"]),HTTPClient.METHOD_POST,JSON.stringify(payload))
	if error!=OK: _failed()

func _failed() -> void:
	busy=false; retry_in=30.0
	status="Shared records unavailable · Retrying in 30s." if books.is_empty() else "Offline · Showing saved shared records."
	if not pending.is_empty(): status="Offline · Your records are saved and will retry."

func _completed(result: int,code: int,_headers: PackedStringArray,body: PackedByteArray) -> void:
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200:
		_failed()
		return
	var json:=JSON.new()
	if json.parse(body.get_string_from_utf8())!=OK:
		_failed()
		return
	var parsed=json.data
	if not parsed is Dictionary or parsed.get("course_id",LEGACY_COURSE)!=request_course or not _valid_books(parsed.get("boards")):
		_failed()
		return
	course_books[request_course]=parsed.boards
	for i in range(submitted_count): pending.pop_front()
	busy=false; retry_in=0.0; refresh_in=30.0
	status="Shared across all players · Updated just now."
	if request_course!=_course_id():
		# A late response must never fill a different course's record book.
		refresh_in=0.0
		status="Loading shared records…"
	_save()

func _valid_books(value) -> bool:
	if not value is Dictionary: return false
	for tee in ["championship","club"]:
		if not value.get(tee) is Dictionary: return false
		for key in ["hole_in_ones","longest_drive","front_nine","back_nine","course_total"]:
			var record=value[tee].get(key)
			if not record is Dictionary or not record.get("name") is String or not record.get("detail") is String: return false
			if not (record.get("value") is float or record.get("value") is int): return false
	return true

func _save() -> void:
	var file:=FileAccess.open(storage_path,FileAccess.WRITE)
	if file: file.store_string(JSON.stringify({"pending":pending,"course_books":course_books}))
