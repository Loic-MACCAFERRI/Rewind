extends Node
## Test for building together (BuildRoom), against the Firebase EMULATORS (see
## tests/online_test.gd for how to start them). Several players at once: each
## has their own account object (a copy of the Online script), so they can all
## be signed in together in this one test.
##
## Checks: opening and joining rooms (a confirmed account, the right code, 4
## players at most), what the rules refuse (outsiders, forged changes, adding
## someone else, a guest touching the snapshot), everyone ending up with the
## same level after changes made AT THE SAME TIME (even to the same piece),
## Undo taking back only your own change, joining late (snapshot + catch-up),
## a strange piece being ignored, removing a player, closing the room.

const PROJECT := "demo-rewind"
const AUTH := "http://127.0.0.1:9099"
const ONLINE_SCRIPT := preload("res://scripts/online/online.gd")

var _fails := 0
var _files: Array[String] = []     ## local levels the test made, deleted at the end


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
	_run.call_deferred()


func _run() -> void:
	Online.use_emulator(PROJECT)
	var up := await Online._request(HTTPClient.METHOD_GET, AUTH + "/emulator/v1/projects/%s/config" % PROJECT)
	if not up.ok:
		print("ROOM TEST: the Firebase emulators aren't running (see the top of tests/online_test.gd)")
		get_tree().quit(1)
		return
	await Online._request(HTTPClient.METHOD_DELETE, AUTH + "/emulator/v1/projects/%s/accounts" % PROJECT)
	await Online._request(HTTPClient.METHOD_DELETE, "http://127.0.0.1:8080/emulator/v1/projects/%s/databases/(default)/documents" % PROJECT)

	var ann := await _player("ann@example.com", "Ann")
	var ben := await _player("ben@example.com", "Ben")
	var cat := await _player("cat@example.com", "Cat")
	var dan := await _player("dan@example.com", "Dan")
	var eve := await _player("eve@example.com", "Eve")
	var una := await _player("una@example.com", "Una", false)     # never confirms her email
	_check("six accounts", ann.confirmed and eve.confirmed and not una.confirmed)

	# --- Opening and joining ---
	var level := _level()
	var host := _room(ann)
	var r := await host.create(level)
	_check("Ann opens a room for her level", r.ok and BuildRoom.valid_code(host.code) and host.is_host(), str(r))
	var code := host.code
	_files.append("room_" + code)
	var b := _room(ben)
	r = await b.join(code.to_lower())
	_check("Ben joins with the code (lower case is fine)", r.ok and b.members.size() == 2, str(r))
	_check("...and gets Ann's level", _same([host, b]) and b.level.blocks.size() == 2 and b.level.name == "Together")
	var c := _room(cat)
	r = await c.join(code)
	_check("Cat joins", r.ok, str(r))
	r = await _room(una).join(code)
	_check("an unconfirmed account can't join", not r.ok and "Confirm" in r.error, str(r))
	r = await _room(dan).join("ZZZZZZ")
	_check("a wrong code finds nothing", not r.ok and "No room" in r.error, str(r))
	r = await _room(dan).join("AB")
	_check("a code of the wrong length isn't even sent", not r.ok and "letters" in r.error, str(r))
	var d := _room(dan)
	r = await d.join(code)
	_check("Dan joins (4 players)", r.ok and d.members.size() == 4, str(r))
	r = await _room(eve).join(code)
	_check("a 5th player is refused: the room is full", not r.ok and "full" in r.error, str(r))

	# --- What the rules refuse ---
	var token: String = await eve._token()
	r = await eve._request(HTTPClient.METHOD_GET, eve._doc_url("rooms/" + code), null, token)
	_check("an outsider can't read the room", not r.ok and r.get("code", 0) == 403, str(r))
	r = await _op(eve, code, eve.uid)
	_check("...nor write a change to it", not r.ok and r.get("code", 0) == 403, str(r))
	r = await _op(ben, code, ann.uid)
	_check("Ben can't sign a change with Ann's name", not r.ok and r.get("code", 0) == 403, str(r))
	r = await eve._request(HTTPClient.METHOD_POST, eve._db_root() + ":runQuery",
			{"structuredQuery": {"from": [{"collectionId": "rooms"}]}}, token)
	_check("nobody can list the rooms (codes stay secret)", not r.ok and r.get("code", 0) == 403, str(r))
	r = await _write_room(ben, code, {"members": {"mapValue": {"fields": {eve.uid: {"stringValue": "Eve"}}}}},
			["members.`%s`" % eve.uid])
	_check("Ben can't add someone else", not r.ok and r.get("code", 0) == 403, str(r))
	r = await _write_room(ben, code, {"level": {"stringValue": "{}"}}, ["level"])
	_check("Ben can't replace the snapshot (only the host)", not r.ok and r.get("code", 0) == 403, str(r))
	r = await _write_room(ann, code, {"members": {"mapValue": {"fields": {eve.uid: {"stringValue": "Eve"}}}}},
			["members.`%s`" % eve.uid])
	_check("even the host can't add people (they join themselves)", not r.ok and r.get("code", 0) == 403, str(r))

	# --- Changes at the same time ---
	var rooms: Array[BuildRoom] = [host, b, c, d]
	var start := CustomLevels.find_item(host.level, "start")
	var start_b := CustomLevels.find_item(b.level, "start")
	host.level.blocks[0].pos = [3.0, -0.5, 0.0]                 # Ann moves a block
	start.pos = [1.0, 0.0, 0.0]                                 # ...and the start
	host.local_changed()
	start_b.pos = [-1.0, 0.0, 0.0]                              # Ben moves the start too, at once
	b.level.items.append({"type": "checkpoint", "pos": [0.0, 0.0, -4.0], "dir": 0})   # and adds a checkpoint
	b.local_changed()
	# Cat removes the OTHER block (found by its id: the lists aren't in the
	# same order on every screen).
	var moved_pid: String = host.level.blocks[0].pid
	for i in c.level.blocks.size():
		if c.level.blocks[i].pid != moved_pid:
			(c.level.blocks as Array).remove_at(i)
			break
	c.level.name = "Together 2"
	c.local_changed()
	var same := await _until(func(): return _same(rooms), 20.0)
	_check("all four end up with the same level", same, _diff(rooms))
	_check("...with Ann's block move, Ben's checkpoint and Cat's removal and new name",
			_has_block_at(d.level, Vector3(3, -0.5, 0)) and d.level.blocks.size() == 1
			and CustomLevels.find_item(d.level, "checkpoint").size() > 0 and d.level.name == "Together 2")
	var x := float(CustomLevels.find_item(d.level, "start").pos[0])
	_check("...and ONE of the two start moves, the same on every screen", x == 1.0 or x == -1.0, str(x))

	# --- Undo: only your own ---
	_check("Ben undoes his last change", b.undo())
	same = await _until(func(): return _same(rooms) and CustomLevels.find_item(host.level, "checkpoint").is_empty(), 15.0)
	_check("...his checkpoint is gone everywhere, Ann's block move stays", same
			and _has_block_at(host.level, Vector3(3, -0.5, 0)), _diff(rooms))

	# --- A piece the editor couldn't make is ignored ---
	r = await _op(ben, code, ben.uid, "{\"l\":\"i\",\"d\":{\"type\":\"nuke\",\"pos\":[0,0,0]}}")
	_check("(a strange piece is accepted by the server, it's just text)", r.ok, str(r))
	await _wait(4.0)
	_check("...but nobody's game builds it", _same(rooms) and host.level.items.size() == 2)

	# --- Joining late ---
	d.leave()
	await _until(func(): return host.members.size() == 3, 15.0)
	_check("Dan leaves: 3 players", host.members.size() == 3 and not d.active)
	host._snapshot_in = 0.0                                     # the host saves a snapshot now
	await _until(func(): return host._since_snapshot == 0, 10.0)
	host.level.items.append({"type": "checkpoint", "pos": [2.0, 0.0, -6.0], "dir": 0})
	host.local_changed()                                        # one change after the snapshot
	await _wait(1.0)
	var e := _room(eve)
	r = await e.join(code)
	_check("Eve joins late (there's room again)", r.ok, str(r))
	rooms = [host, b, c, e]
	same = await _until(func(): return _same(rooms), 15.0)
	_check("...and catches up: snapshot plus the change after it", same and e.level.items.size() == 3, _diff(rooms))

	# --- Removing a player ---
	var c_ended := [""]
	c.ended.connect(func(why): c_ended[0] = why)
	r = await host.remove_player(cat.uid)
	_check("Ann removes Cat", r.ok and not host.members.has(cat.uid), str(r))
	c._check_in = 0.0
	await _until(func(): return c_ended[0] != "", 10.0)
	_check("...Cat's game finds out", c_ended[0] != "" and not c.active, c_ended[0])
	r = await _op(cat, code, cat.uid)
	_check("...and the server takes no more changes from her", not r.ok and r.get("code", 0) == 403, str(r))

	# --- Closing ---
	var b_ended := [""]
	b.ended.connect(func(why): b_ended[0] = why)
	await host.leave()
	b._check_in = 0.0
	await _until(func(): return b_ended[0] != "", 10.0)
	_check("Ann closes the room: Ben's game finds out", b_ended[0] != "", b_ended[0])
	_check("...and Ben keeps his copy", CustomLevels.load_level("room_" + code).get("name", "") == "Together 2")
	_check("...and the room AND all its changes are deleted", await _room_gone(code), code)
	_check("...and Ann's game forgets it (nothing left to clean)", not ann._rooms_file_get(ann.uid).has(code))

	# --- Cleaning up forgotten rooms (no paid TTL: the games do it) ---
	var host2 := _room(ann)
	r = await host2.create(_level())
	var code2 := host2.code
	var b2 := _room(ben)
	await b2.join(code2)
	await _op(ben, code2, ben.uid)
	_files.append("room_" + code2)
	r = await BuildRoom.clean_up(eve, code2)
	_check("a stranger can't delete a room in use", not r.ok and r.get("code", 0) == 403, str(r))
	r = await BuildRoom.clean_up(ben, code2)
	_check("...nor can a guest", not r.ok and r.get("code", 0) == 403, str(r))
	# The host's game closes without closing the room (a crash, the power...).
	host2.active = false
	b2.active = false
	await ben.clean_rooms()
	_check("Ben's game leaves a room that's still fresh alone", not await _room_gone(code2))
	# A day goes by with nobody in it: make it expired, as the owner can.
	await net_owner_expire(code2)
	await ben.clean_rooms()
	_check("once forgotten for a day, Ben's game deletes it and its changes", await _room_gone(code2))
	_check("...and stops remembering it", not ben._rooms_file_get(ben.uid).has(code2))
	var host3 := _room(ann)
	await host3.create(_level())
	var code3 := host3.code
	_files.append("room_" + code3)
	host3.active = false                      # the game closed with the room open
	await ann.clean_rooms()
	_check("a room the host left open is deleted when the host's game starts again", await _room_gone(code3))

	for id in _files:
		CustomLevels.delete(id)
	for p in [ann, ben, cat, dan, eve, una]:
		p.sign_out()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Online._rooms_file()))
	print("ROOM TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


## A player: their own account object, signed up (and confirmed).
func _player(address: String, player_name: String, confirm := true) -> Node:
	var net: Node = ONLINE_SCRIPT.new()
	add_child(net)
	net.use_emulator(PROJECT)
	var r: Dictionary = await net.sign_up(address, "password1", player_name, true)
	if not r.ok:
		print("sign up failed: ", r)
	if confirm:
		var codes: Dictionary = await net._request(HTTPClient.METHOD_GET, AUTH + "/emulator/v1/projects/%s/oobCodes" % PROJECT)
		for oob in codes.data.get("oobCodes", []):
			if oob.email == address and oob.requestType == "VERIFY_EMAIL":
				await net._post(net._auth_url + "/accounts:update?key=" + net.api_key, {"oobCode": oob.oobCode})
		await net.refresh_account()
	return net


func _room(net: Node) -> BuildRoom:
	var room := BuildRoom.new(net)
	add_child(room)
	return room


func _level() -> Dictionary:
	var d := CustomLevels.new_level()
	d.id = "room_test_%d" % (randi() % 100000)
	d.name = "Together"
	d.blocks.append({"pos": [0.0, -0.5, -12.0], "size": [6.0, 1.0, 6.0], "mat": "ground"})
	d.items.append({"type": "exit", "pos": [0.0, 0.0, -12.0], "dir": 0})
	_files.append(d.id)
	return d


## Everyone's level, piece by piece, the same?
func _same(rooms: Array) -> bool:
	var first := _pieces_text(rooms[0].level)
	for room in rooms:
		if _pieces_text(room.level) != first:
			return false
	return true


func _pieces_text(data: Dictionary) -> String:
	var pieces := BuildRoom.pieces_of(data)
	var keys := pieces.keys()
	keys.sort()
	var out := ""
	for k in keys:
		out += k + BuildRoom._text(pieces[k]) + "\n"
	return out


func _diff(rooms: Array) -> String:
	var lines := []
	for room in rooms:
		lines.append("%d blocks %d items %s" % [room.level.blocks.size(), room.level.items.size(), room.level.name])
	return " / ".join(lines)


func _has_block_at(data: Dictionary, at: Vector3) -> bool:
	for bl in data.blocks:
		if CustomLevels.vec(bl.pos).is_equal_approx(at):
			return true
	return false


## Is the room deleted, with all its changes? (Looked at as the owner, past
## the rules: the emulator accepts "Bearer owner".)
func _room_gone(code: String) -> bool:
	var room: Dictionary = await Online._request(HTTPClient.METHOD_GET, Online._doc_url("rooms/" + code), null, "owner")
	var ops: Dictionary = await Online._request(HTTPClient.METHOD_POST, Online._doc_url("rooms/" + code) + ":runQuery",
			{"structuredQuery": {"from": [{"collectionId": "ops"}], "limit": 5}}, "owner")
	var left := 0
	for row in (ops.data if ops.ok and ops.data is Array else []):
		left += 1 if row is Dictionary and row.has("document") else 0
	return room.get("code", 0) == 404 and ops.ok and left == 0


## Make a room's `expires` an hour ago (as if nobody had used it for a day).
func net_owner_expire(code: String) -> void:
	var past := Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) - 3600) + "Z"
	var write := {
		"update": {"name": Online._doc_name("rooms/" + code), "fields": {"expires": {"timestampValue": past}}},
		"updateMask": {"fieldPaths": ["expires"]},
	}
	var r: Dictionary = await Online._request(HTTPClient.METHOD_POST, Online._db_root() + ":commit", {"writes": [write]}, "owner")
	if not r.ok:
		print("couldn't expire the room: ", r)


## A change written by hand, signed `by` (maybe someone else's id).
func _op(net: Node, code: String, by: String, text := "") -> Dictionary:
	var write := {
		"update": {"name": net._doc_name("rooms/%s/ops/%s" % [code, net._new_id()]), "fields": {
			"o": {"stringValue": "abcdefghijkl"}, "v": {"stringValue": text},
			"by": {"stringValue": by}, "expires": {"timestampValue": BuildRoom._in_a_day()}}},
		"updateTransforms": [{"fieldPath": "at", "setToServerValue": "REQUEST_TIME"}],
		"currentDocument": {"exists": false},
	}
	return await net._request(HTTPClient.METHOD_POST, net._db_root() + ":commit", {"writes": [write]}, await net._token())


func _write_room(net: Node, code: String, fields: Dictionary, mask: Array) -> Dictionary:
	var write := {
		"update": {"name": net._doc_name("rooms/" + code), "fields": fields},
		"updateMask": {"fieldPaths": mask},
		"currentDocument": {"exists": true},
	}
	return await net._request(HTTPClient.METHOD_POST, net._db_root() + ":commit", {"writes": [write]}, await net._token())


func _until(cond: Callable, seconds: float) -> bool:
	var waited := 0.0
	while waited < seconds:
		if cond.call():
			return true
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	return cond.call()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail if not ok else ""])
