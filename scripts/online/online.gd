extends Node
## The community levels: accounts, uploading, browsing. An autoload ("Online").
##
## Everything goes to Firebase (Google) over HTTPS, using its plain web APIs:
##   - Firebase Authentication: accounts (email + password), sign-in tokens
##   - Cloud Firestore: the database (uploaded levels, upload times, reports)
## No server of our own: the security rules (firebase/firestore.rules) run on
## Google's servers and decide what each request may do.
##
## How signing in works (the "tokens"):
##   - Signing in gives an ID TOKEN (a signed note from Google saying "this is
##     account X, email confirmed or not, name Y"), valid for an hour, and a
##     REFRESH TOKEN that gets a new ID token when it runs out.
##   - Every database request carries the ID token; the rules read it
##     (request.auth). Only the refresh token is kept on disk, so you stay
##     signed in between games.
##
## Every call here is a coroutine: `var r := await Online.upload(data)`. Each
## returns a Dictionary with "ok" (true or false) and, when it failed, "error":
## a sentence for the player.

signal account_changed          ## signed in, out, or the email got confirmed

const SESSION_FILE := "user://online_session.cfg"
const LIST_SIZE := 40           ## levels shown on the community page
const UPLOADS_PER_HOUR := 3     ## the same number as in the rules

var project_id: String = OnlineConfig.PROJECT_ID
var api_key: String = OnlineConfig.API_KEY
var _auth_url := "https://identitytoolkit.googleapis.com/v1"
var _token_url := "https://securetoken.googleapis.com/v1"
var _db_url := "https://firestore.googleapis.com/v1"

# The account (empty when signed out).
var uid := ""
var email := ""
var account_name := ""
var confirmed := false          ## the email address was confirmed (needed to upload)
var consented := false          ## accepted the current Terms and Privacy Policy (OnlineConfig.POLICY_VERSION)
var _id_token := ""
var _refresh_token := ""
var _expires_at := 0.0          ## when _id_token runs out (unix time)
var _session_file := SESSION_FILE

## The room you're building in with other players, or null (see BuildRoom).
## It hangs under this autoload so it lives on while you test the level.
var room: BuildRoom

## Tests only: skip the game's own checks before an upload (cleared, email
## confirmed, 3 an hour), to prove the SERVER refuses what they'd stop.
var skip_local_checks := false


func _ready() -> void:
	_load_session()
	if configured() and signed_in():
		clean_rooms.call_deferred()


## Filled in OnlineConfig?
func configured() -> bool:
	return project_id != "" and api_key != ""


func signed_in() -> bool:
	return _refresh_token != ""


## For the tests: talk to the Firebase emulators on this computer instead (a
## local stand-in for Firebase that applies the same rules, with a made-up
## "demo-" project: no account, nothing sent to the internet).
func use_emulator(project: String, host := "127.0.0.1", auth_port := 9099, db_port := 8080) -> void:
	project_id = project
	api_key = "demo-key"
	_auth_url = "http://%s:%d/identitytoolkit.googleapis.com/v1" % [host, auth_port]
	_token_url = "http://%s:%d/securetoken.googleapis.com/v1" % [host, auth_port]
	_db_url = "http://%s:%d/v1" % [host, db_port]
	# Its own file for the session: test accounts must never replace the
	# player's real sign-in.
	_session_file = "user://online_session_emulator.cfg"
	_forget(false)


# ================================================================= accounts

## `agreed`: the player ticked "I accept the Terms of Use and the Privacy
## Policy" (and the age line). No account without it; the agreement is then
## recorded in the database (record_consent).
func sign_up(address: String, password: String, display_name: String, agreed := false) -> Dictionary:
	if not configured():
		return _not_set_up()
	if not agreed:
		return _fail("Tick the box to accept the Terms of Use and the Privacy Policy")
	display_name = display_name.strip_edges()
	if display_name.length() < 3 or display_name.length() > 20:
		return _fail("Pick a name of 3 to 20 letters")
	var r := await _post(_auth_url + "/accounts:signUp?key=" + api_key,
			{"email": address.strip_edges(), "password": password, "returnSecureToken": true})
	if not r.ok:
		return r
	_take(r.data)
	# The name goes on the account, so it's inside the ID token, where the rules
	# check it (an upload's author must be the uploader's own name).
	var named := await _post(_auth_url + "/accounts:update?key=" + api_key,
			{"idToken": _id_token, "displayName": display_name, "returnSecureToken": true})
	if not named.ok:
		return named
	_take(named.data)
	await record_consent()
	await send_confirmation()
	return await refresh_account()


func sign_in(address: String, password: String) -> Dictionary:
	if not configured():
		return _not_set_up()
	var r := await _post(_auth_url + "/accounts:signInWithPassword?key=" + api_key,
			{"email": address.strip_edges(), "password": password, "returnSecureToken": true})
	if not r.ok:
		return r
	_take(r.data)
	r = await refresh_account()
	clean_rooms()           # not awaited: it happens in the background
	return r


func sign_out() -> void:
	_forget(true)


## Send (again) the email with the link that confirms the address.
func send_confirmation() -> Dictionary:
	var token := await _token()
	if token == "":
		return _fail("Sign in first")
	return await _post(_auth_url + "/accounts:sendOobCode?key=" + api_key,
			{"requestType": "VERIFY_EMAIL", "idToken": token})


## Send an email to set a new password.
func reset_password(address: String) -> Dictionary:
	if not configured():
		return _not_set_up()
	return await _post(_auth_url + "/accounts:sendOobCode?key=" + api_key,
			{"requestType": "PASSWORD_RESET", "email": address.strip_edges()})


## Ask Google for the account as it is now (name, email, confirmed yet?), and
## get a fresh ID token: after the email is confirmed, only a NEW token says so.
func refresh_account() -> Dictionary:
	var fresh := await _renew()
	if not fresh.ok:
		return fresh
	var r := await _post(_auth_url + "/accounts:lookup?key=" + api_key, {"idToken": _id_token})
	if not r.ok:
		return r
	var users: Array = r.data.get("users", [])
	if users.is_empty():
		_forget(true)
		return _fail("That account doesn't exist any more")
	var u: Dictionary = users[0]
	email = str(u.get("email", ""))
	account_name = str(u.get("displayName", ""))
	confirmed = bool(u.get("emailVerified", false))
	await check_consent()
	_save_session()
	account_changed.emit()
	return {"ok": true}


# ================================================================= the policies

## Record that you accepted the current Terms of Use and Privacy Policy
## (consents/{your account}: which version, and the server's time), so it can
## be shown later what each player agreed to.
func record_consent() -> Dictionary:
	var token := await _token()
	if token == "":
		return _fail("Sign in first")
	var write := {
		"update": {"name": _doc_name("consents/" + uid),
			"fields": {"version": {"stringValue": OnlineConfig.POLICY_VERSION}}},
		"updateTransforms": [{"fieldPath": "at", "setToServerValue": "REQUEST_TIME"}],
	}
	var r := await _request(HTTPClient.METHOD_POST, _db_root() + ":commit", {"writes": [write]}, token)
	if r.ok:
		consented = true
		_save_session()
		account_changed.emit()
	return r


## Has this account accepted the CURRENT version? (After the policies change,
## OnlineConfig.POLICY_VERSION changes, and the answer becomes no.)
func check_consent() -> void:
	var token := await _token()
	if token == "":
		return
	var r := await _request(HTTPClient.METHOD_GET, _doc_url("consents/" + uid), null, token)
	if r.ok:
		consented = _read_fields(r.data.get("fields", {})).get("version", "") == OnlineConfig.POLICY_VERSION
	elif r.get("code", 0) == 404:
		consented = false
	# Anything else (no connection...): keep what we knew.


## Delete your account and everything linked to it: your uploaded levels,
## your reports, your upload record, your agreement record, then the account
## itself. Asks for the password again: deleting needs a fresh sign-in
## (Firebase refuses it with an old one), and it proves it's really you.
func delete_account(password: String) -> Dictionary:
	if not signed_in():
		return _fail("Sign in first")
	var again := await sign_in(email, password)
	if not again.ok:
		return again
	if room != null:
		await room.leave()
		room.queue_free()
		room = null
	await clean_rooms(true)
	var token := await _token()
	var deletes := []
	for collection in [["levels", "owner"], ["reports", "by"]]:
		var found := await _ids_where(collection[0], collection[1], uid, token)
		if not found.ok:
			return found
		for id in found.ids:
			deletes.append({"delete": _doc_name("%s/%s" % [collection[0], id])})
	deletes.append({"delete": _doc_name("consents/" + uid)})
	var r := await _request(HTTPClient.METHOD_POST, _db_root() + ":commit", {"writes": deletes}, token)
	if not r.ok:
		return r
	# The upload record on its own: the rules only let it go once your last
	# upload is over an hour old (or deleting it would reset the 3-an-hour
	# limit). If it's refused, its three times stay, linked to an account
	# that no longer exists.
	await _request(HTTPClient.METHOD_DELETE, _doc_url("uploads/" + uid), null, token)
	r = await _post(_auth_url + "/accounts:delete?key=" + api_key, {"idToken": token})
	if not r.ok:
		return r
	# Your own levels stay on your computer, just no longer marked as online.
	for data in CustomLevels.list():
		if data.has("online_id"):
			data.erase("online_id")
			CustomLevels.save(data)
	var gone_uid := uid
	_forget(true)
	_rooms_file_set(gone_uid, {})      # nothing left to clean up for it
	return {"ok": true}


## The ids of the documents in `collection` whose `field` is `value`.
func _ids_where(collection: String, field: String, value: String, token: String) -> Dictionary:
	var query := {"structuredQuery": {
		"from": [{"collectionId": collection}],
		"where": {"fieldFilter": {"field": {"fieldPath": field}, "op": "EQUAL", "value": {"stringValue": value}}},
		"select": {"fields": [{"fieldPath": "__name__"}]},
		"limit": 400,
	}}
	var r := await _request(HTTPClient.METHOD_POST, _db_root() + ":runQuery", query, token)
	if not r.ok:
		return r
	var ids := []
	for row in (r.data if r.data is Array else []):
		if row is Dictionary and row.has("document"):
			ids.append(String(row.document.name).get_file())
	return {"ok": true, "ids": ids}


# ================================================================= cleaning up rooms

## Rooms are cleaned up by the games themselves (Firestore's automatic
## clean-up, "TTL", needs the paid plan). Each game remembers, on this
## computer, the rooms its account was in, and when it starts:
## - deletes rooms it hosted that are no longer open in it (the game was
##   closed without closing the room);
## - deletes any of them nobody has used for a day (`expires` has passed), so
##   a room is gone as soon as anyone who was in it comes back.
## The rules make sure only those rooms can be deleted (firestore.rules).

const ROOM_MEMORY_DAYS := 30     ## after that, a room is forgotten even if it couldn't be cleaned

var _cleaning := false


## Remember a room this account is in (BuildRoom.create and join).
func remember_room(code: String) -> void:
	var rooms := _rooms_file_get(uid)
	rooms[code] = int(Time.get_unix_time_from_system())
	_rooms_file_set(uid, rooms)


func forget_room(code: String) -> void:
	var rooms := _rooms_file_get(uid)
	rooms.erase(code)
	_rooms_file_set(uid, rooms)


## Go through the remembered rooms and delete the forgotten ones.
## `leaving_all` (deleting the account): also take yourself out of the rooms
## still in use.
func clean_rooms(leaving_all := false) -> void:
	if _cleaning or not signed_in():
		return
	_cleaning = true
	var me := uid
	var now := int(Time.get_unix_time_from_system())
	for code in _rooms_file_get(me):
		if room != null and room.active and room.code == code:
			continue                                   # you're in it right now
		var token := await _token()
		var done := false
		var got := await _request(HTTPClient.METHOD_GET, _doc_url("rooms/" + code), null, token)
		if got.ok:
			var f := _read_fields(got.data.get("fields", {}))
			var expired := _unix(str(f.get("expires", ""))) < now
			if f.get("host", "") == me or expired:
				done = (await BuildRoom.clean_up(self, code)).ok
			elif leaving_all:
				var write := {
					"update": {"name": _doc_name("rooms/" + code), "fields": {"members": {"mapValue": {"fields": {}}}}},
					"updateMask": {"fieldPaths": ["members.`%s`" % me]},
					"currentDocument": {"exists": true},
				}
				done = (await _request(HTTPClient.METHOD_POST, _db_root() + ":commit", {"writes": [write]}, token)).ok
		elif got.get("code", 0) == 404:
			done = true                                # already gone
		elif got.get("code", 0) == 403:
			# You left or were removed: you can't read it any more, but you may
			# still delete it once it's forgotten (the rules check that).
			done = (await BuildRoom.clean_up(self, code)).ok
		if uid != me:
			break                                      # signed out meanwhile
		var rooms := _rooms_file_get(me)
		if done or now - int(rooms.get(code, now)) > ROOM_MEMORY_DAYS * 86400:
			rooms.erase(code)
			_rooms_file_set(me, rooms)
	_cleaning = false


## A Firestore time as unix seconds (0 if it isn't one).
static func _unix(time: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(time.left(19))) if time.length() >= 19 else 0


## The rooms to clean are kept next to the session, one list per account:
## {code: when it was last opened (unix time)}.
func _rooms_file() -> String:
	return _session_file.replace("session", "rooms")


func _rooms_file_get(account: String) -> Dictionary:
	var cfg := ConfigFile.new()
	cfg.load(_rooms_file())
	var rooms = cfg.get_value("rooms", account, {})
	return rooms if rooms is Dictionary else {}


func _rooms_file_set(account: String, rooms: Dictionary) -> void:
	if account == "":
		return
	var cfg := ConfigFile.new()
	cfg.load(_rooms_file())
	if rooms.is_empty():
		if cfg.has_section_key("rooms", account):
			cfg.erase_section_key("rooms", account)
	else:
		cfg.set_value("rooms", account, rooms)
	if cfg.has_section("rooms"):
		cfg.save(_rooms_file())
	elif FileAccess.file_exists(_rooms_file()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_rooms_file()))   # nothing left to remember


# ================================================================= levels

## Upload one of your levels. Only a level finished in exactly this version can
## go (CustomLevels.is_cleared); the rules check the rest (a confirmed account,
## your own name, at most 3 uploads an hour).
func upload(data: Dictionary) -> Dictionary:
	if not configured():
		return _not_set_up()
	if not signed_in():
		return _fail("Sign in first")
	if not CustomLevels.is_cleared(data) and not skip_local_checks:
		return _fail("Finish a test run of this version of the level first")
	if not consented:
		return _fail("Accept the Terms of Use and the Privacy Policy first (on the Account page)")
	if not confirmed and not skip_local_checks:
		await refresh_account()
		if not confirmed:
			return _fail("Confirm your email address first: open the link in the email we sent")
	var token := await _token()
	if token == "":
		return _fail("Sign in again")

	# Your upload record: the times of your last three uploads.
	var record := await _request(HTTPClient.METHOD_GET, _doc_url("uploads/" + uid), null, token)
	var exists: bool = record.ok
	if not record.ok and record.get("code", 0) != 404:
		return record
	var times := {}
	if exists:
		times = record.data.get("fields", {})
		var oldest := _time_of(times.get("a", {}))
		var wait := oldest + 3600.0 - Time.get_unix_time_from_system()
		if wait > 0.0 and not skip_local_checks:
			return _fail(tr("You can upload %d levels an hour. The next one in %d min") % [UPLOADS_PER_HOUR, ceili(wait / 60.0)])

	# One request with both writes (a "commit"): the level, and the new entry in
	# your upload record. The rules only accept the level together with it.
	var level_id := _new_id()
	var level := {
		"owner": {"stringValue": uid},
		"author": {"stringValue": account_name},
		"name": {"stringValue": String(data.name).left(40)},
		"world": {"integerValue": str(clampi(int(data.get("world", 0)), 0, 5))},
		"data": {"stringValue": CustomLevels.payload(data)},
		"clear_time": {"doubleValue": CustomLevels.clear_time(data)},
	}
	var long_ago := {"timestampValue": "1970-01-01T00:00:00Z"}
	var record_fields := {"a": times.get("b", long_ago), "b": times.get("c", long_ago)} if exists \
			else {"a": long_ago, "b": long_ago}
	var writes := [
		{
			"update": {"name": _doc_name("levels/" + level_id), "fields": level},
			# "created" and "c" are set by the server to the time of this request
			# (the rules check they're the same moment).
			"updateTransforms": [{"fieldPath": "created", "setToServerValue": "REQUEST_TIME"}],
			"currentDocument": {"exists": false},
		},
		{
			"update": {"name": _doc_name("uploads/" + uid), "fields": record_fields},
			"updateTransforms": [{"fieldPath": "c", "setToServerValue": "REQUEST_TIME"}],
			# Only if nobody changed the record since we read it.
			"currentDocument": {"updateTime": record.data.updateTime} if exists else {"exists": false},
		},
	]
	var r := await _request(HTTPClient.METHOD_POST, _db_root() + ":commit", {"writes": writes}, token)
	if not r.ok:
		if r.get("code", 0) == 403:
			return {"ok": false, "code": 403,
				"error": tr("The server refused the upload (the limit is %d an hour, and the email must be confirmed)") % UPLOADS_PER_HOUR}
		return r
	data["online_id"] = level_id
	CustomLevels.save(data)
	return {"ok": true, "id": level_id}


## The newest uploaded levels (without the levels themselves, to keep it small):
## [{id, name, author, world, clear_time, owner}, ...]
func list_levels() -> Dictionary:
	if not configured():
		return _not_set_up()
	var fields := []
	for f in ["name", "author", "world", "clear_time", "owner", "created"]:
		fields.append({"fieldPath": f})
	var query := {"structuredQuery": {
		"from": [{"collectionId": "levels"}],
		"select": {"fields": fields},
		"orderBy": [{"field": {"fieldPath": "created"}, "direction": "DESCENDING"}],
		"limit": LIST_SIZE,
	}}
	var r := await _request(HTTPClient.METHOD_POST, _db_root() + ":runQuery", query, await _token_or_none())
	if not r.ok:
		return r
	var levels := []
	for row in (r.data if r.data is Array else []):
		if not row is Dictionary or not row.has("document"):
			continue
		var doc: Dictionary = row.document
		var f := _read_fields(doc.get("fields", {}))
		levels.append({"id": String(doc.name).get_file(), "name": str(f.get("name", "?")).left(40),
			"author": str(f.get("author", "?")).left(20), "world": clampi(int(f.get("world", 0)), 0, 5),
			"clear_time": float(f.get("clear_time", 0.0)), "owner": str(f.get("owner", ""))})
	return {"ok": true, "levels": levels}


## Download one level, checked (CustomLevels.sanitize) and ready to play.
func get_level(id: String) -> Dictionary:
	if not configured():
		return _not_set_up()
	if not _safe_id(id):
		return _fail("That level doesn't exist")
	var r := await _request(HTTPClient.METHOD_GET, _doc_url("levels/" + id), null, await _token_or_none())
	if not r.ok:
		return r if r.get("code", 0) != 404 else _fail("That level isn't online any more")
	var f := _read_fields(r.data.get("fields", {}))
	var raw = JSON.parse_string(str(f.get("data", "")))
	if raw is Dictionary:
		raw["name"] = f.get("name", "Level")
		raw["world"] = f.get("world", 0)
	var level := CustomLevels.sanitize(raw)
	if level.is_empty():
		return _fail("That level is broken and can't be played")
	level.id = "online_" + id
	return {"ok": true, "level": level}


## Take one of your levels off the internet.
func delete_level(id: String) -> Dictionary:
	if not _safe_id(id):
		return _fail("That level doesn't exist")
	var token := await _token()
	if token == "":
		return _fail("Sign in first")
	var r := await _request(HTTPClient.METHOD_DELETE, _doc_url("levels/" + id), null, token)
	if r.ok:
		for data in CustomLevels.list():
			if data.get("online_id", "") == id:
				data.erase("online_id")
				CustomLevels.save(data)
	return r


## "This level is broken" (once per account per level). You read reports in
## the Firebase console.
func report(id: String) -> Dictionary:
	if not _safe_id(id):
		return _fail("That level doesn't exist")
	var token := await _token()
	if token == "":
		return _fail("Sign in first")
	var write := {
		"update": {"name": _doc_name("reports/%s_%s" % [id, uid]),
			"fields": {"level": {"stringValue": id}, "by": {"stringValue": uid}}},
		"updateTransforms": [{"fieldPath": "at", "setToServerValue": "REQUEST_TIME"}],
		"currentDocument": {"exists": false},
	}
	var r := await _request(HTTPClient.METHOD_POST, _db_root() + ":commit", {"writes": [write]}, token)
	if not r.ok and r.get("code", 0) in [400, 409]:
		return _fail("You've already reported this level")
	return r


# ================================================================= tokens

## A valid ID token ("" if signed out): renewed when it's about to run out.
func _token() -> String:
	if not signed_in():
		return ""
	if Time.get_unix_time_from_system() > _expires_at - 60.0:
		var r := await _renew()
		if not r.ok:
			return ""
	return _id_token


## Reading needs no account, but a signed-in request is fine too.
func _token_or_none() -> String:
	return await _token() if signed_in() else ""


## Swap the refresh token for a new ID token.
func _renew() -> Dictionary:
	if not signed_in():
		return _fail("Sign in first")
	var asked_for := _refresh_token
	var body := "grant_type=refresh_token&refresh_token=" + asked_for.uri_encode()
	var r := await _request(HTTPClient.METHOD_POST, _token_url + "/token?key=" + api_key, body, "", true)
	# The answer takes a moment. If the sign-in changed meanwhile (signed out,
	# another account, or the tests switching to the emulator), this answer is
	# about an old sign-in: keeping it would sign that one back in.
	if _refresh_token != asked_for:
		return _fail("Sign in first")
	if not r.ok:
		if r.get("code", 0) == 400:
			_forget(true)            # the account was deleted or its password changed
			return _fail("Please sign in again")
		return r
	_id_token = str(r.data.get("id_token", ""))
	_refresh_token = str(r.data.get("refresh_token", _refresh_token))
	uid = str(r.data.get("user_id", uid))
	_expires_at = Time.get_unix_time_from_system() + float(r.data.get("expires_in", "3600"))
	return {"ok": true}


## Keep what a sign-in answer gives.
func _take(d: Dictionary) -> void:
	_id_token = str(d.get("idToken", _id_token))
	_refresh_token = str(d.get("refreshToken", _refresh_token))
	uid = str(d.get("localId", uid))
	_expires_at = Time.get_unix_time_from_system() + float(d.get("expiresIn", "3600"))


func _save_session() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("account", "project", project_id)
	cfg.set_value("account", "refresh_token", _refresh_token)
	cfg.set_value("account", "uid", uid)
	cfg.set_value("account", "email", email)
	cfg.set_value("account", "name", account_name)
	cfg.set_value("account", "confirmed", confirmed)
	cfg.set_value("account", "consented", consented)
	cfg.save(_session_file)


func _load_session() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_session_file) != OK or cfg.get_value("account", "project", "") != project_id:
		return
	_refresh_token = cfg.get_value("account", "refresh_token", "")
	uid = cfg.get_value("account", "uid", "")
	email = cfg.get_value("account", "email", "")
	account_name = cfg.get_value("account", "name", "")
	confirmed = cfg.get_value("account", "confirmed", false)
	consented = cfg.get_value("account", "consented", false)


func _forget(delete_file: bool) -> void:
	uid = ""
	email = ""
	account_name = ""
	confirmed = false
	consented = false
	_id_token = ""
	_refresh_token = ""
	_expires_at = 0.0
	if delete_file and FileAccess.file_exists(_session_file):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_session_file))
	account_changed.emit()


# ================================================================= requests

func _post(url: String, body: Dictionary) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, url, body)


## One HTTP request: JSON in, JSON out. A new HTTPRequest node each time (it
## does one request at a time), freed when the answer arrives.
func _request(method: int, url: String, body: Variant = null, token := "", form := false) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 20.0
	add_child(http)
	var headers := PackedStringArray()
	if token != "":
		headers.append("Authorization: Bearer " + token)
	var text := ""
	if body != null:
		headers.append("Content-Type: " + ("application/x-www-form-urlencoded" if form else "application/json"))
		text = body if form else JSON.stringify(body)
	if http.request(url, headers, method, text) != OK:
		http.queue_free()
		return _fail("Couldn't reach the server")
	var answer: Array = await http.request_completed
	http.queue_free()
	if answer[0] != HTTPRequest.RESULT_SUCCESS:
		return _fail("No connection to the server. Are you online?")
	var code: int = answer[1]
	var raw: String = (answer[3] as PackedByteArray).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(raw) if raw != "" else {}
	if code >= 200 and code < 300:
		return {"ok": true, "data": parsed if parsed != null else {}}
	return {"ok": false, "code": code, "error": _explain(parsed, code)}


## Firebase's error codes, as sentences.
func _explain(answer: Variant, code: int) -> String:
	var message := ""
	if answer is Dictionary and answer.get("error") is Dictionary:
		message = str(answer.error.get("message", ""))
	var known := {
		"EMAIL_EXISTS": "There's already an account with that email",
		"INVALID_EMAIL": "That email address doesn't look right",
		"WEAK_PASSWORD": "The password needs at least 6 characters",
		"MISSING_PASSWORD": "Type a password",
		"INVALID_LOGIN_CREDENTIALS": "Wrong email or password",
		"INVALID_PASSWORD": "Wrong email or password",
		"EMAIL_NOT_FOUND": "Wrong email or password",
		"USER_DISABLED": "This account has been switched off",
		"TOO_MANY_ATTEMPTS_TRY_LATER": "Too many tries. Wait a few minutes",
		"OPERATION_NOT_ALLOWED": "Email accounts aren't switched on in the Firebase project",
	}
	for k in known:
		if message.begins_with(k):
			return known[k]
	if code == 429 or message.begins_with("RESOURCE_EXHAUSTED") or message.begins_with("Quota"):
		# The free plan's daily allowance (reads and writes) is used up.
		return "Today's free online allowance is used up. It comes back tomorrow"
	if code == 403:
		return "Not allowed"
	if code == 404:
		return "Not found"
	return tr("The server said no (%d)") % code if message == "" else message.left(120)


func _db_root() -> String:
	return "%s/projects/%s/databases/(default)/documents" % [_db_url, project_id]


func _doc_url(path: String) -> String:
	return _db_root() + "/" + path


func _doc_name(path: String) -> String:
	return "projects/%s/databases/(default)/documents/%s" % [project_id, path]


## Firestore sends every value wrapped in its type ({"stringValue": "Bob"});
## this unwraps them.
static func _read_fields(fields: Dictionary) -> Dictionary:
	var out := {}
	for k in fields:
		var v: Dictionary = fields[k]
		if v.has("stringValue"):
			out[k] = str(v.stringValue)
		elif v.has("integerValue"):
			out[k] = int(v.integerValue)
		elif v.has("doubleValue"):
			out[k] = float(v.doubleValue)
		elif v.has("booleanValue"):
			out[k] = bool(v.booleanValue)
		elif v.has("timestampValue"):
			out[k] = _time_of(v)
	return out


## A Firestore time ("2026-12-10T14:03:22.123456Z") as unix seconds.
static func _time_of(v: Variant) -> float:
	if not v is Dictionary or not v.has("timestampValue"):
		return 0.0
	var s := str(v.timestampValue).trim_suffix("Z")
	var whole := s.get_slice(".", 0)
	return float(Time.get_unix_time_from_datetime_string(whole))


const ID_CHARS := "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"


## A random id for a new level (20 letters and digits, like Firestore's own).
static func _new_id() -> String:
	var id := ""
	for i in 20:
		id += ID_CHARS[randi() % ID_CHARS.length()]
	return id


## Only letters and digits: an id goes into a web address, so nothing like
## "../" or "?" may get in.
static func _safe_id(id: String) -> bool:
	if id.is_empty() or id.length() > 40:
		return false
	for c in id:
		if not c in ID_CHARS:
			return false
	return true


func _fail(text: String) -> Dictionary:
	return {"ok": false, "error": text}


func _not_set_up() -> Dictionary:
	return _fail("Online levels aren't set up in this copy of the game (see FIREBASE_SETUP.md)")
