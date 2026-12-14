class_name BuildRoom
extends Node
## Building one level together, online: a ROOM. One player (the host) shares
## one of their levels; up to three others join with the room's code; everyone
## edits it in the normal editor and sees the others' changes a second or two
## later. Lives in Online.room while you're in one.
##
## Everything goes through Cloud Firestore (see firebase/firestore.rules):
##   rooms/{code}           who's in (members), the host, and a SNAPSHOT of
##                          the level (so someone joining late can catch up)
##   rooms/{code}/ops/{id}  one entry per change: "piece X is now ..." or
##                          "piece X was removed"
## There's no server of ours in the middle: every player writes their changes
## there and every 1.5 seconds asks for the ones written since last time.
##
## How everyone ends up with the same level (worth understanding: it's the
## heart of it):
##   - Every piece (block, thing, and "meta" = the name and world) gets an id,
##     its "pid", kept in the level data. A change always says which piece,
##     and carries the WHOLE piece (its position, size, settings...), never
##     "move it 1 m left": so applying the same change twice, or late, is fine.
##   - Firestore stamps each change with the time it ARRIVED (the server's
##     clock, the same for everyone). For each piece, the change with the
##     latest stamp wins, on every screen, whatever order they reach you in.
##     So if two people move the same block at the same moment, they both end
##     up seeing the same one of the two moves. (This is called
##     "last writer wins".)
##   - Your own change shows at once on your screen. If someone else's later
##     change to the same piece comes back, theirs replaces it.
##
## Each player's level is also saved in their own list ("everyone keeps a
## copy"); the host's is simply their own level, edited in place.

signal changed(by: Dictionary)     ## pieces others changed: {pid: their account id}
signal members_changed             ## someone joined, left or was removed
signal ended(reason: String)       ## the room closed, or you were removed
signal trouble(text: String)       ## a request failed (shown, then retried)

const CODE_CHARS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"   ## no I/1 or O/0: easy to read out
const CODE_LENGTH := 6             ## 32^6 = a billion codes: too many to guess
const MAX_PLAYERS := 4             ## the same number as in the rules
const POLL_FAST := 1.5             ## seconds between asking for changes, while people are building
const POLL_SLOW := 4.0             ## ...and when nobody has changed anything for a while
const QUIET_AFTER := 30.0          ## "a while"
const CHECK_EVERY := 8.0           ## seconds between looking at who's in the room
const SNAPSHOT_EVERY := 30.0       ## the host saves the whole level this often (if it changed)
const KEEP_ALIVE_EVERY := 1800.0   ## ...and at least this often anyway (seconds), pushing back
                                   ## `expires`: a room in use never counts as forgotten
const SEND_EVERY := 0.3            ## your changes go out in batches, this often at most
const BATCH := 10                  ## changes in one batch, at most (the rules read the room once per change)
const MAX_PIECE := 4000            ## characters in one piece's text, at most (also in the rules)
const COLOURS := [Color("5cc8ff"), Color("f5b942"), Color("4fd9a0"), Color("ff8fc8")]

var net: Node                      ## the account to use: Online (tests give each player their own)
var code := ""
var host := ""                     ## the host's account id
var members := {}                  ## account id -> name
var level: Dictionary              ## the level being built (also GameState.editor_level)
var active := false                ## in the room (false once it ended)

var _known := {}                   ## pid -> [stamp, piece or null, by]: the latest change seen from the server
var _base := {}                    ## pid -> [text, piece]: each piece as it is in `level` now
var _outbox := {}                  ## pid -> piece or null: your changes, waiting to be sent
var _pending := {}                 ## pid -> how many of your changes to it are on their way
var _seen := {}                    ## change id -> stamp: already applied (each is fetched more than once)
var _undo: Array[Dictionary] = []  ## your changes, newest last: {pid: what it was before}
var _changes := {}                 ## pids others changed since `changed` was last sent
var _cursor := ""                  ## fetch changes stamped from this time on
var _last_activity := 0.0          ## when anyone last changed something (unix time)
var _since_snapshot := 0           ## changes since the host's last snapshot
var _snapshot_at := 0.0            ## when the host last saved one (unix time)

var _poll_in := 0.0
var _check_in := CHECK_EVERY
var _snapshot_in := SNAPSHOT_EVERY
var _send_in := 0.0
var _busy := {}                    ## "poll", "send", "check", "snapshot": a request is out


func _init(account: Node = null) -> void:
	net = account
	process_mode = Node.PROCESS_MODE_ALWAYS     # keeps going while the game is paused (testing the level)


func _ready() -> void:
	if net == null:
		net = Online


func is_host() -> bool:
	return host == net.uid


## A player's colour: the host first, then the others in a fixed order, so
## everyone sees the same colours.
func colour_of(uid: String) -> Color:
	var order := members.keys()
	order.sort()
	order.erase(host)
	order.push_front(host)
	var i := order.find(uid)
	return COLOURS[i % COLOURS.size()] if i >= 0 else UIStyle.MUTED


# ================================================================= opening

## Open a room for one of your levels. Its pieces get their ids, and the
## whole level goes in the room as the first snapshot.
func create(data: Dictionary) -> Dictionary:
	var allowed: Dictionary = await _can_go_online()
	if not allowed.ok:
		return allowed
	level = data
	_reset()
	var pieces := pieces_of(level)
	for pid in pieces:
		_known[pid] = ["", pieces[pid], net.uid]
		_base[pid] = [_text(pieces[pid]), pieces[pid]]
	var snapshot := _snapshot_text()
	if snapshot.length() > 900000:
		return _fail("This level is too big to share")
	var token: String = await net._token()
	# A code nobody is using: if it's taken (very unlikely), try another.
	for attempt in 5:
		code = new_code()
		var fields := {
			"host": {"stringValue": net.uid},
			"members": {"mapValue": {"fields": {net.uid: {"stringValue": net.account_name}}}},
			"level": {"stringValue": snapshot},
			"expires": {"timestampValue": _in_a_day()},
		}
		var write := {
			"update": {"name": net._doc_name("rooms/" + code), "fields": fields},
			"updateTransforms": [
				{"fieldPath": "created", "setToServerValue": "REQUEST_TIME"},
				{"fieldPath": "snap_at", "setToServerValue": "REQUEST_TIME"},
			],
			"currentDocument": {"exists": false},
		}
		var r: Dictionary = await net._request(HTTPClient.METHOD_POST, net._db_root() + ":commit", {"writes": [write]}, token)
		if r.ok:
			host = net.uid
			members = {net.uid: net.account_name}
			_cursor = _minus(_written_time(r.data, 0), 1)
			_snapshot_at = Time.get_unix_time_from_system()
			net.remember_room(code)
			_start()
			return {"ok": true}
		if r.get("code", 0) not in [400, 409]:        # anything but "that code is taken"
			return _explain_refusal(r)
	return _fail("Couldn't open a room. Try again")


## Join a room by its code: add yourself to its members (the rules check
## there's room, and that it's really you), then load its snapshot.
func join(room_code: String) -> Dictionary:
	var allowed: Dictionary = await _can_go_online()
	if not allowed.ok:
		return allowed
	room_code = room_code.strip_edges().to_upper()
	if not valid_code(room_code):
		return _fail(tr("A room code is %d letters and digits") % CODE_LENGTH)
	code = room_code
	_reset()
	var token: String = await net._token()
	var write := {
		"update": {"name": net._doc_name("rooms/" + code), "fields": {
			"members": {"mapValue": {"fields": {net.uid: {"stringValue": net.account_name}}}}}},
		"updateMask": {"fieldPaths": ["members.`%s`" % net.uid]},     # only add yourself
		"currentDocument": {"exists": true},
	}
	var r: Dictionary = await net._request(HTTPClient.METHOD_POST, net._db_root() + ":commit", {"writes": [write]}, token)
	if not r.ok:
		if r.get("code", 0) in [403, 404]:
			return _fail(tr("No room with that code, or it's full (%d players at most)") % MAX_PLAYERS)
		return r
	var got: Dictionary = await net._request(HTTPClient.METHOD_GET, net._doc_url("rooms/" + code), null, token)
	if not got.ok:
		return got
	var fields: Dictionary = got.data.get("fields", {})
	_read_members(fields)
	level = {"id": "room_" + code, "name": tr("Shared level"), "world": 0, "blocks": [], "items": []}
	var old := CustomLevels.load_level(level.id)
	if old.has("cleared"):
		level["cleared"] = old.cleared        # a clear you got here before still counts if nothing changed
	var snap = JSON.parse_string(str(fields.get("level", {}).get("stringValue", "")))
	if snap is Dictionary:
		for pid in snap:
			var entry = snap[pid]
			if not entry is Array or entry.size() != 2 or not valid_pid(str(pid)):
				continue
			var piece = clean_piece(entry[1]) if entry[1] != null else null
			if entry[1] != null and piece == null:
				continue
			_known[str(pid)] = [str(entry[0]), piece, host]
			_show(str(pid), piece, host)
	_changes.clear()
	# Catch up with everything since the snapshot (a second early, to be safe).
	_cursor = _minus(str(fields.get("snap_at", {}).get("timestampValue", "1970-01-01T00:00:00Z")), 1)
	net.remember_room(code)
	_start()
	CustomLevels.save(level)
	return {"ok": true}


## Leave the room. The host leaving closes it for everyone: the room and all
## its changes are deleted (clean_up).
func leave() -> void:
	if not active:
		return
	active = false
	var token: String = await net._token()
	if is_host():
		if (await clean_up(net, code)).ok:
			net.forget_room(code)
		# If that failed (no connection...), the room stays in the list of
		# rooms to clean, and the game tries again when it next starts.
	elif (await _set_member(net.uid, false, token)).ok:
		net.forget_room(code)
	CustomLevels.save(level)


## Delete a room: all its changes first, then the room itself. (In that
## order: the rules for deleting a change look at the room.) The rules allow
## it for the host, or for anyone once the room is forgotten: `expires` has
## passed, so nobody has saved it for a day.
##
## No paid TTL policy is needed this way: the games clean up after themselves.
static func clean_up(online: Node, room_code: String) -> Dictionary:
	var token: String = await online._token()
	var url: String = online._doc_url("rooms/" + room_code) + ":runQuery"
	var query := {"structuredQuery": {
		"from": [{"collectionId": "ops"}],
		"select": {"fields": [{"fieldPath": "__name__"}]},    # just the ids
		"limit": 300,
	}}
	while true:
		var r: Dictionary = await online._request(HTTPClient.METHOD_POST, url, query, token)
		if not r.ok:
			return r
		var deletes := []
		for row in (r.data if r.data is Array else []):
			if row is Dictionary and row.has("document"):
				deletes.append({"delete": row.document.name})
		if deletes.is_empty():
			break
		r = await online._request(HTTPClient.METHOD_POST, online._db_root() + ":commit", {"writes": deletes}, token)
		if not r.ok:
			return r
	var gone: Dictionary = await online._request(HTTPClient.METHOD_DELETE, online._doc_url("rooms/" + room_code), null, token)
	return gone if not gone.ok else {"ok": true}


## The host removes a player.
func remove_player(uid: String) -> Dictionary:
	if not is_host() or uid == host:
		return _fail("Only the host can remove players")
	var r := await _set_member(uid, false, await net._token())
	if r.ok:
		members.erase(uid)
		members_changed.emit()
	return r


func _set_member(uid: String, add: bool, token: String) -> Dictionary:
	var fields := {"members": {"mapValue": {"fields": {uid: {"stringValue": net.account_name}} if add else {}}}}
	var write := {
		"update": {"name": net._doc_name("rooms/" + code), "fields": fields},
		"updateMask": {"fieldPaths": ["members.`%s`" % uid]},    # in the mask but not in fields: removed
		"currentDocument": {"exists": true},
	}
	return await net._request(HTTPClient.METHOD_POST, net._db_root() + ":commit", {"writes": [write]}, token)


func _can_go_online() -> Dictionary:
	if not net.configured():
		return net._not_set_up()
	if not net.signed_in():
		return _fail("Sign in first")
	if not net.confirmed:
		await net.refresh_account()
		if not net.confirmed:
			return _fail("Confirm your email address first: open the link in the email we sent")
	if not net.consented:
		return _fail("Accept the Terms of Use and the Privacy Policy first (on the Account page)")
	return {"ok": true}


func _reset() -> void:
	_known.clear()
	_base.clear()
	_outbox.clear()
	_pending.clear()
	_seen.clear()
	_undo.clear()
	_changes.clear()
	_busy.clear()


func _start() -> void:
	active = true
	_last_activity = Time.get_unix_time_from_system()
	_poll_in = 0.0


# ================================================================= your changes

## Call after every change made in the editor: finds what's different from
## last time, piece by piece, and sends those pieces. `undoable`: it's one
## step of Undo (typing the name isn't).
func local_changed(undoable := true) -> void:
	if not active:
		return
	var now := pieces_of(level)
	var step := {}
	for pid in now:
		var text := _text(now[pid])
		var was = _base.get(pid)
		if was == null or was[0] != text:
			step[pid] = was[1] if was != null else null
			_base[pid] = [text, now[pid]]
			_outbox[pid] = now[pid]
	for pid in _base.keys():
		if not now.has(pid):
			step[pid] = _base[pid][1]
			_base.erase(pid)
			_outbox[pid] = null
	if step.is_empty():
		return
	_last_activity = Time.get_unix_time_from_system()
	if undoable:
		_undo.append(step)
		if _undo.size() > 100:
			_undo.pop_front()


## Undo your last change (only yours: what others did stays). Each piece goes
## back to how it was before it, and that goes out as a new change. Returns
## false if there's nothing to undo.
func undo() -> bool:
	if _undo.is_empty():
		return false
	var step: Dictionary = _undo.pop_back()
	for pid in step:
		_put(pid, step[pid])
	local_changed(false)
	return true


func _send() -> void:
	var batch := {}
	for pid in _outbox.keys().slice(0, BATCH):
		batch[pid] = _outbox[pid]
		_outbox.erase(pid)
		_pending[pid] = _pending.get(pid, 0) + 1
	_busy.send = true
	var writes := []
	var op_ids := []
	for pid in batch:
		var op_id: String = net._new_id()
		op_ids.append(op_id)
		var text := "" if batch[pid] == null else _text(batch[pid])
		writes.append({
			"update": {"name": net._doc_name("rooms/%s/ops/%s" % [code, op_id]), "fields": {
				"o": {"stringValue": pid},
				"v": {"stringValue": text},          # "" = removed
				"by": {"stringValue": net.uid},
				"expires": {"timestampValue": _in_a_day()},
			}},
			"updateTransforms": [{"fieldPath": "at", "setToServerValue": "REQUEST_TIME"}],
			"currentDocument": {"exists": false},
		})
	var r: Dictionary = await net._request(HTTPClient.METHOD_POST, net._db_root() + ":commit",
			{"writes": writes}, await net._token())
	_busy.erase("send")
	var pids := batch.keys()
	for i in pids.size():
		var pid: String = pids[i]
		_pending[pid] -= 1
		if r.ok:
			var stamp := _stamp(_written_time(r.data, i), op_ids[i])
			_seen[op_ids[i]] = stamp
			_consider(pid, stamp, batch[pid], net.uid)
		elif not _outbox.has(pid):
			# Didn't go: send it again (as it is now).
			_outbox[pid] = _base[pid][1] if _base.has(pid) else null
		if _pending[pid] <= 0:
			_pending.erase(pid)
			if not _outbox.has(pid) and _known.has(pid):
				_show(pid, _known[pid][1], _known[pid][2])   # someone's later change may have won
	if not r.ok:
		_send_in = 3.0
		if r.get("code", 0) == 403:
			_check_in = 0.0                      # refused: are we still in the room?
		else:
			trouble.emit(r.error)
	_flush()


# ================================================================= their changes

## Ask for the changes stamped since last time.
func _poll() -> void:
	_busy.poll = true
	var query := {"structuredQuery": {
		"from": [{"collectionId": "ops"}],
		"where": {"fieldFilter": {"field": {"fieldPath": "at"}, "op": "GREATER_THAN_OR_EQUAL",
			"value": {"timestampValue": _cursor}}},
		"orderBy": [{"field": {"fieldPath": "at"}, "direction": "ASCENDING"}],
		"limit": 300,
	}}
	var r: Dictionary = await net._request(HTTPClient.METHOD_POST, net._doc_url("rooms/" + code) + ":runQuery",
			query, await net._token())
	_busy.erase("poll")
	if not active:
		return
	if not r.ok:
		if r.get("code", 0) == 403:
			_check_in = 0.0
		else:
			trouble.emit(r.error)
		return
	var rows: Array = r.data if r.data is Array else []
	var read_time := ""
	var last_at := ""
	var count := 0
	for row in rows:
		if not row is Dictionary:
			continue
		read_time = str(row.get("readTime", read_time))
		if not row.has("document"):
			continue
		count += 1
		var doc: Dictionary = row.document
		var op_id := String(doc.name).get_file()
		var f: Dictionary = doc.get("fields", {})
		last_at = str(f.get("at", {}).get("timestampValue", last_at))
		if _seen.has(op_id):
			continue
		var stamp := _stamp(last_at, op_id)
		_seen[op_id] = stamp
		var pid := str(f.get("o", {}).get("stringValue", ""))
		var text := str(f.get("v", {}).get("stringValue", ""))
		var by := str(f.get("by", {}).get("stringValue", ""))
		if not valid_pid(pid):
			continue
		var piece = null
		if text != "":
			piece = clean_piece(JSON.parse_string(text))
			if piece == null:
				continue                         # not something the editor could make: ignored
		_since_snapshot += 1
		if by != net.uid:
			_last_activity = Time.get_unix_time_from_system()
		_consider(pid, stamp, piece, by)
	# Next time, start from where this answer ended. Everything stamped before
	# the moment Firestore read (readTime) was in this answer; a second earlier,
	# to be safe (what's fetched twice is skipped: _seen).
	if count >= 300 and last_at != "":
		_cursor = last_at
	elif read_time != "":
		_cursor = _minus(read_time, 1)
	_forget_old_seen()
	_flush()


## A change from the server: keep it if it's the newest for its piece, and
## show it unless you've changed that piece yourself since (yours is on its way).
func _consider(pid: String, stamp: String, piece: Variant, by: String) -> void:
	var known = _known.get(pid)
	if known != null and known[0] >= stamp:
		return
	_known[pid] = [stamp, piece, by]
	if _outbox.has(pid) or _pending.has(pid):
		return
	_show(pid, piece, by)


## Make the level match `piece` (null: removed), if it doesn't already.
func _show(pid: String, piece: Variant, by: String) -> void:
	var text := "" if piece == null else _text(piece)
	var was = _base.get(pid)
	if (was == null and piece == null) or (was != null and was[0] == text):
		return
	_put(pid, piece)
	if piece == null:
		_base.erase(pid)
	else:
		_base[pid] = [text, piece]
	if by != net.uid:
		_changes[pid] = by


## After a batch: tell the editor, and save your copy.
func _flush() -> void:
	if _changes.is_empty():
		return
	var by := _changes.duplicate()
	_changes.clear()
	CustomLevels.save(level)
	changed.emit(by)


func _forget_old_seen() -> void:
	if _seen.size() < 2000:
		return
	var keep := _stamp(_minus(_cursor, 60), "")
	for op_id in _seen.keys():
		if _seen[op_id] < keep:
			_seen.erase(op_id)


# ================================================================= the room itself

## Who's in? Also how you find out the room closed or you were removed: the
## rules stop letting you read it.
func _check() -> void:
	_busy.check = true
	var r: Dictionary = await net._request(HTTPClient.METHOD_GET, net._doc_url("rooms/" + code), null, await net._token())
	_busy.erase("check")
	if not active:
		return
	if not r.ok:
		if r.get("code", 0) in [403, 404]:
			_end("The room was closed, or the host removed you")
		else:
			trouble.emit(r.error)
		return
	var before := members.duplicate()
	_read_members(r.data.get("fields", {}))
	if not members.has(net.uid):
		_end("The host removed you from the room")
	elif members != before:
		members_changed.emit()


func _read_members(fields: Dictionary) -> void:
	host = str(fields.get("host", {}).get("stringValue", ""))
	members.clear()
	var m: Dictionary = fields.get("members", {}).get("mapValue", {}).get("fields", {})
	for uid in m:
		members[str(uid)] = str(m[uid].get("stringValue", "?")).left(20)


## The host saves the whole level in the room every so often, with each
## piece's stamp: someone joining starts from it, then fetches only the
## changes since (snap_at).
func _snapshot() -> void:
	_busy.snapshot = true
	var count := _since_snapshot
	var write := {
		"update": {"name": net._doc_name("rooms/" + code), "fields": {
			"level": {"stringValue": _snapshot_text()},
			"snap_at": {"timestampValue": _cursor},
			"expires": {"timestampValue": _in_a_day()},
		}},
		"updateMask": {"fieldPaths": ["level", "snap_at", "expires"]},
		"currentDocument": {"exists": true},
	}
	var r: Dictionary = await net._request(HTTPClient.METHOD_POST, net._db_root() + ":commit",
			{"writes": [write]}, await net._token())
	_busy.erase("snapshot")
	if r.ok:
		_since_snapshot -= count
		_snapshot_at = Time.get_unix_time_from_system()


## The level as the server knows it: {pid: [stamp, piece or null]}. (Removed
## pieces are kept, so an older change can't bring them back.)
func _snapshot_text() -> String:
	var snap := {}
	for pid in _known:
		snap[pid] = [_known[pid][0], _known[pid][1]]
	return JSON.stringify(snap)


func _end(reason: String) -> void:
	active = false
	CustomLevels.save(level)
	ended.emit(reason)


# ================================================================= every frame

func _process(delta: float) -> void:
	if not active:
		return
	_poll_in -= delta
	_check_in -= delta
	_send_in -= delta
	_snapshot_in -= delta
	if _send_in <= 0.0 and not _outbox.is_empty() and not _busy.has("send"):
		_send_in = SEND_EVERY
		_send()
	if _poll_in <= 0.0 and not _busy.has("poll"):
		var quiet := Time.get_unix_time_from_system() - _last_activity > QUIET_AFTER
		_poll_in = POLL_SLOW if quiet else POLL_FAST
		_poll()
	if _check_in <= 0.0 and not _busy.has("check"):
		_check_in = CHECK_EVERY
		_check()
	if _snapshot_in <= 0.0 and not _busy.has("snapshot"):
		_snapshot_in = SNAPSHOT_EVERY
		var stale := Time.get_unix_time_from_system() - _snapshot_at > KEEP_ALIVE_EVERY
		if is_host() and (_since_snapshot > 0 or stale):
			_snapshot()


# ================================================================= pieces

## Every piece of a level by its id: "meta" (name and world), and each block
## and thing as {"l": "b" or "i", "d": its data}. Gives an id to any piece
## that has none, or has another's (a copy made with Ctrl+D starts with the
## id of what it copied).
static func pieces_of(data: Dictionary) -> Dictionary:
	var out := {"meta": {"l": "m", "d": {"name": str(data.get("name", "Untitled")).left(40),
		"world": clampi(int(data.get("world", 0)), 0, 5)}}}
	var seen := {}
	for list in ["blocks", "items"]:
		for e in data[list]:
			var pid := str(e.get("pid", ""))
			if not valid_pid(pid) or seen.has(pid):
				pid = new_pid()
				e["pid"] = pid
			seen[pid] = true
			var d: Dictionary = e.duplicate(true)
			d.erase("pid")
			out[pid] = {"l": "b" if list == "blocks" else "i", "d": d}
	return out


## Put one piece into the level as `piece` says (null: take it out).
func _put(pid: String, piece: Variant) -> void:
	if pid == "meta":
		if piece != null:
			level.name = piece.d.name
			level.world = piece.d.world
		return
	var list := "" if piece == null else ("blocks" if piece.l == "b" else "items")
	for list_name in ["blocks", "items"]:
		var entries: Array = level[list_name]
		for i in entries.size():
			if str(entries[i].get("pid", "")) != pid:
				continue
			if list_name == list:
				var e: Dictionary = entries[i]
				e.clear()                        # the same Dictionary: the editor may hold it
				e.merge(piece.d.duplicate(true))
				e["pid"] = pid
			else:
				entries.remove_at(i)
				if piece != null:
					_append(list, pid, piece)
			return
	if piece != null:
		_append(list, pid, piece)


func _append(list: String, pid: String, piece: Dictionary) -> void:
	var e: Dictionary = piece.d.duplicate(true)
	e["pid"] = pid
	(level[list] as Array).append(e)


## A piece from someone else, checked like a downloaded level
## (CustomLevels.clean_block / clean_item): null if it's no good.
static func clean_piece(raw: Variant) -> Variant:
	if not raw is Dictionary or not raw.get("d") is Dictionary:
		return null
	match str(raw.get("l", "")):
		"m":
			var title := str(raw.d.get("name", "")).strip_edges().left(40)
			return {"l": "m", "d": {"name": title if title != "" else "Untitled",
				"world": clampi(int(CustomLevels._num(raw.d.get("world"), 0.0)), 0, 5)}}
		"b":
			var b := CustomLevels.clean_block(raw.d)
			return {"l": "b", "d": b} if not b.is_empty() else null
		"i":
			var it := CustomLevels.clean_item(raw.d)
			return {"l": "i", "d": it} if not it.is_empty() else null
	return null


## The same piece always gives the same text (keys sorted): that's how
## "changed or not" is decided.
static func _text(piece: Variant) -> String:
	return JSON.stringify(piece, "", true)


static func new_pid() -> String:
	var id := ""
	for i in 12:
		id += Online.ID_CHARS[randi() % Online.ID_CHARS.length()]
	return id


static func valid_pid(pid: String) -> bool:
	return pid == "meta" or (pid.length() == 12 and Online._safe_id(pid))


static func new_code() -> String:
	var c := ""
	for i in CODE_LENGTH:
		c += CODE_CHARS[randi() % CODE_CHARS.length()]
	return c


static func valid_code(c: String) -> bool:
	if c.length() != CODE_LENGTH:
		return false
	for ch in c:
		if not ch in CODE_CHARS:
			return false
	return true


# ================================================================= times

## Firestore times look like "2026-12-11T10:00:00.123456Z", with as many
## digits after the dot as it likes. Padded to 9, they sort as text in time
## order; the change's id after them breaks ties.
static func _stamp(time: String, op_id: String) -> String:
	return _padded(time) + "|" + op_id


static func _padded(time: String) -> String:
	var t := time.trim_suffix("Z")
	var whole := t.get_slice(".", 0)
	var frac := t.get_slice(".", 1) if "." in t else ""
	return whole + "." + (frac + "000000000").left(9) + "Z"


## `seconds` before a Firestore time, as a Firestore time.
static func _minus(time: String, seconds: int) -> String:
	var p := _padded(time)
	var whole := p.get_slice(".", 0)
	var unix := Time.get_unix_time_from_datetime_string(whole) - seconds
	return Time.get_datetime_string_from_unix_time(unix) + "." + p.get_slice(".", 1)


## A day from now (when Firestore may delete a forgotten room: see the setup).
static func _in_a_day() -> String:
	return Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) + 86400) + "Z"


## The server time a write in a commit got (its REQUEST_TIME field).
static func _written_time(commit: Dictionary, i: int) -> String:
	var results: Array = commit.get("writeResults", [])
	if i < results.size():
		var t: Array = results[i].get("transformResults", [])
		if not t.is_empty():
			return str(t[0].get("timestampValue", commit.get("commitTime", "")))
	return str(commit.get("commitTime", ""))


func _explain_refusal(r: Dictionary) -> Dictionary:
	if r.get("code", 0) == 403:
		return _fail("The server refused (the email must be confirmed)")
	return r


func _fail(text: String) -> Dictionary:
	return {"ok": false, "error": text}
