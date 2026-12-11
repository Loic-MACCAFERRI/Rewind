extends Node
## Test for the community levels, against the Firebase EMULATORS: a local
## stand-in for Firebase that runs the real security rules
## (firebase/firestore.rules). Nothing is sent to the internet. Start it with:
##   cd firebase
##   firebase emulators:exec --project demo-rewind "<godot> --headless --path .. res://tests/online_test.tscn"
## ("demo-" projects need no Firebase account.) Without the emulators running,
## the test says so and stops.
##
## Checks: accounts (sign up, confirm the email, sign in), uploading (only a
## cleared level, only a confirmed account, at most 3 an hour, never under
## someone else's name: the server refuses even when the game's own checks
## are skipped), browsing and downloading (also signed out), removing (only
## your own), reporting (once).

const PROJECT := "demo-rewind"
const AUTH := "http://127.0.0.1:9099"

var _fails := 0
var _ids: Array[String] = []        ## local test levels, deleted at the end


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
	_run.call_deferred()


func _run() -> void:
	Online.use_emulator(PROJECT)
	var up := await Online._request(HTTPClient.METHOD_GET, AUTH + "/emulator/v1/projects/%s/config" % PROJECT)
	if not up.ok:
		print("ONLINE TEST: the Firebase emulators aren't running (see the top of tests/online_test.gd)")
		get_tree().quit(1)
		return
	# A clean start: no accounts, no data.
	await Online._request(HTTPClient.METHOD_DELETE, AUTH + "/emulator/v1/projects/%s/accounts" % PROJECT)
	await Online._request(HTTPClient.METHOD_DELETE, "http://127.0.0.1:8080/emulator/v1/projects/%s/databases/(default)/documents" % PROJECT)

	# --- Accounts ---
	var r := await Online.sign_up("alice@example.com", "password1", "Alice")
	_check("no account without accepting the Terms and the Privacy Policy", not r.ok and "Terms" in r.error
			and not Online.signed_in(), str(r))
	r = await Online.sign_up("alice@example.com", "password1", "Alice", true)
	_check("signing up works", r.ok and Online.signed_in() and Online.account_name == "Alice", str(r))
	_check("...and the agreement is recorded (this version)", Online.consented)
	var consent := await Online._request(HTTPClient.METHOD_GET, Online._doc_url("consents/" + Online.uid), null, await Online._token())
	_check("...in the database, with the version and the server's time", consent.ok
			and consent.data.fields.version.stringValue == OnlineConfig.POLICY_VERSION and consent.data.fields.has("at"), str(consent))
	var alice_uid := Online.uid
	_check("...and the email isn't confirmed yet", not Online.confirmed)
	r = await Online.sign_up("alice@example.com", "password2", "Alice2", true)
	_check("the same email can't sign up twice", not r.ok and "already" in r.error, str(r))
	Online.sign_out()
	r = await Online.sign_in("alice@example.com", "wrong-password")
	_check("a wrong password is refused", not r.ok and not Online.signed_in(), str(r))
	r = await Online.sign_in("alice@example.com", "password1")
	_check("signing in works", r.ok and Online.account_name == "Alice")

	# --- Uploading before the email is confirmed ---
	var level := _level("Alice's first")
	r = await Online.upload(level)
	_check("an unconfirmed account can't upload (the game says so)", not r.ok and "Confirm" in r.error, str(r))
	Online.skip_local_checks = true
	r = await Online.upload(level)
	Online.skip_local_checks = false
	_check("...and the SERVER refuses it too", not r.ok and r.get("code", 0) == 403, str(r))

	await _confirm_email("alice@example.com")
	r = await Online.refresh_account()
	_check("after the link in the email, it's confirmed", r.ok and Online.confirmed)

	# --- Only cleared levels ---
	var uncleared := _level("Not finished")
	uncleared.erase("cleared")
	r = await Online.upload(uncleared)
	_check("a level that wasn't finished can't be uploaded", not r.ok and "Finish" in r.error, str(r))

	# --- Three an hour ---
	var ok_count := 0
	for i in 3:
		r = await Online.upload(_level("Alice %d" % (i + 1)))
		ok_count += 1 if r.ok else 0
	_check("three uploads go through", ok_count == 3)
	r = await Online.upload(_level("Alice 4"))
	_check("the fourth in the hour is refused (the game says when)", not r.ok and "hour" in r.error, str(r))
	Online.skip_local_checks = true
	r = await Online.upload(_level("Alice 4"))
	Online.skip_local_checks = false
	_check("...and the SERVER refuses it too", not r.ok and r.get("code", 0) == 403, str(r))

	# --- Browsing and downloading ---
	r = await Online.list_levels()
	_check("the list shows the three levels, newest first", r.ok and r.levels.size() == 3
			and r.levels[0].name == "Alice 3" and r.levels[0].author == "Alice", str(r))
	var first_id: String = r.levels[0].id if r.ok and not r.levels.is_empty() else ""
	var got := await Online.get_level(first_id)
	_check("a level downloads, checked and playable", got.ok and CustomLevels.problem(got.level) == ""
			and got.level.blocks.size() == 2)
	got = await Online.get_level("../../uploads/x")
	_check("a strange id is refused before anything is sent", not got.ok)

	# --- Someone else ---
	Online.sign_out()
	r = await Online.list_levels()
	_check("signed out, you can still browse", r.ok and r.levels.size() == 3)
	r = await Online.sign_up("bob@example.com", "password3", "Bob", true)
	await _confirm_email("bob@example.com")
	await Online.refresh_account()
	_check("a second account", r.ok and Online.confirmed and Online.account_name == "Bob")
	r = await Online.delete_level(first_id)
	_check("Bob can't remove Alice's level", not r.ok and r.get("code", 0) == 403, str(r))
	r = await _forged_upload({"author": "Alice"})
	_check("Bob can't upload under Alice's name", not r.ok and r.get("code", 0) == 403, str(r))
	r = await _forged_upload({"owner": "someone-else"})
	_check("...nor as someone else's account", not r.ok and r.get("code", 0) == 403, str(r))
	r = await _forged_upload({}, false)
	_check("...nor skip the upload record (the 3-an-hour count)", not r.ok and r.get("code", 0) == 403, str(r))
	r = await _forged_upload({})
	_check("(the same upload, done properly, goes through)", r.ok, str(r))
	r = await Online.report(first_id)
	_check("Bob can report Alice's level", r.ok, str(r))
	r = await Online.report(first_id)
	_check("...but only once", not r.ok, str(r))
	consent = await Online._request(HTTPClient.METHOD_GET, Online._doc_url("consents/" + alice_uid), null, await Online._token())
	_check("Bob can't read Alice's agreement record", not consent.ok and consent.get("code", 0) == 403, str(consent))

	# --- The policies change: everyone must accept again ---
	await Online._request(HTTPClient.METHOD_POST, Online._db_root() + ":commit", {"writes": [{
		"update": {"name": Online._doc_name("consents/" + Online.uid), "fields": {"version": {"stringValue": "2000-01-01"}}},
		"updateTransforms": [{"fieldPath": "at", "setToServerValue": "REQUEST_TIME"}]}]}, await Online._token())
	await Online.refresh_account()
	_check("an agreement to an older version doesn't count", not Online.consented)
	r = await Online.upload(_level("Bob after the change"))
	_check("...and uploading waits until the new one is accepted", not r.ok and "Terms" in r.error, str(r))
	r = await Online.record_consent()
	_check("accepting it again works", r.ok and Online.consented, str(r))

	# --- Deleting an account ---
	var bob_uid := Online.uid
	r = await Online.delete_account("wrong-password")
	_check("deleting needs the right password", not r.ok and Online.signed_in(), str(r))
	r = await Online.delete_account("password3")
	_check("Bob deletes his account", r.ok and not Online.signed_in(), str(r))
	r = await Online.sign_in("bob@example.com", "password3")
	_check("...it's gone: he can't sign in", not r.ok, str(r))
	Online.sign_out()
	r = await Online.list_levels()
	var bobs := 0
	for info in (r.levels if r.ok else []):
		bobs += 1 if info.owner == bob_uid else 0
	_check("...his uploaded level is gone, Alice's stay", r.ok and bobs == 0 and r.levels.size() == 3, str(r))

	# --- Removing your own ---
	await Online.sign_in("alice@example.com", "password1")
	# (The emulator lets the test look as the owner, past the rules: "Bearer owner".)
	var report := await Online._request(HTTPClient.METHOD_GET, Online._doc_url("reports/%s_%s" % [first_id, bob_uid]), null, "owner")
	_check("...and his report went with it", not report.ok and report.get("code", 0) == 404, str(report))
	r = await Online.delete_level(first_id)
	_check("Alice can remove her own level", r.ok, str(r))
	got = await Online.get_level(first_id)
	_check("...and it's gone", not got.ok)

	Online.sign_out()
	for id in _ids:
		CustomLevels.delete(id)
	print("ONLINE TEST: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(_fails)


## A small finished level (cleared, so it can be uploaded).
func _level(title: String) -> Dictionary:
	var d := CustomLevels.new_level()
	d.id = "online_test_%d_%d" % [_ids.size(), randi() % 100000]
	d.name = title
	d.blocks.append({"pos": [0.0, -0.5, -12.0], "size": [6.0, 1.0, 6.0], "mat": "ground"})
	d.items.append({"type": "exit", "pos": [0.0, 0.0, -12.0], "dir": 0})
	CustomLevels.mark_cleared(d, 9.5)
	_ids.append(d.id)
	return d


## The emulator keeps the emails it "sent": open the confirmation link.
func _confirm_email(address: String) -> void:
	var r := await Online._request(HTTPClient.METHOD_GET, AUTH + "/emulator/v1/projects/%s/oobCodes" % PROJECT)
	for code in r.data.get("oobCodes", []):
		if code.email == address and code.requestType == "VERIFY_EMAIL":
			await Online._post(Online._auth_url + "/accounts:update?key=" + Online.api_key, {"oobCode": code.oobCode})


## An upload written by hand, the way a modified game could send it, with
## some fields changed (`change`), and with or without the upload record.
func _forged_upload(change: Dictionary, with_record := true) -> Dictionary:
	var token := await Online._token()
	var fields := {
		"owner": {"stringValue": change.get("owner", Online.uid)},
		"author": {"stringValue": change.get("author", Online.account_name)},
		"name": {"stringValue": "Forged"},
		"world": {"integerValue": "0"},
		"data": {"stringValue": CustomLevels.payload(_level("Forged"))},
		"clear_time": {"doubleValue": 5.0},
	}
	var writes := [{
		"update": {"name": Online._doc_name("levels/" + Online._new_id()), "fields": fields},
		"updateTransforms": [{"fieldPath": "created", "setToServerValue": "REQUEST_TIME"}],
		"currentDocument": {"exists": false},
	}]
	if with_record:
		var record := await Online._request(HTTPClient.METHOD_GET, Online._doc_url("uploads/" + Online.uid), null, token)
		var long_ago := {"timestampValue": "1970-01-01T00:00:00Z"}
		var f: Dictionary = record.data.get("fields", {}) if record.ok else {}
		writes.append({
			"update": {"name": Online._doc_name("uploads/" + Online.uid),
				"fields": {"a": f.get("b", long_ago), "b": f.get("c", long_ago)}},
			"updateTransforms": [{"fieldPath": "c", "setToServerValue": "REQUEST_TIME"}],
			"currentDocument": {"updateTime": record.data.updateTime} if record.ok else {"exists": false},
		})
	return await Online._request(HTTPClient.METHOD_POST, Online._db_root() + ":commit", {"writes": writes}, token)


func _check(what: String, ok: bool, detail := "") -> void:
	if not ok:
		_fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", what, detail if not ok else ""])
