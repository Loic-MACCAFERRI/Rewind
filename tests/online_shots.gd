extends Node
## Screenshots of the community pages, against the Firebase emulators (like
## tests/online_test.gd): a few sample uploads, then the community page, the
## account page and the list of your levels, saved as PNGs in <dir>.
##   cd firebase
##   firebase emulators:exec --only auth,firestore --project demo-rewind
##       "<godot> --path .. res://tests/online_shots.tscn -- <dir>"

const PROJECT := "demo-rewind"
var _ids: Array[String] = []


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
	for i in GameState.LEVELS.size():
		GameState.best_times[i] = 60.0
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	Online.use_emulator(PROJECT)
	await Online._request(HTTPClient.METHOD_DELETE, "http://127.0.0.1:9099/emulator/v1/projects/%s/accounts" % PROJECT)
	await Online._request(HTTPClient.METHOD_DELETE, "http://127.0.0.1:8080/emulator/v1/projects/%s/databases/(default)/documents" % PROJECT)
	for who in [["mira@example.com", "Mira", ["Spring Garden", "Gear Gauntlet"], [1, 3]],
			["tom@example.com", "Tomasz", ["Lift Off"], [4]]]:
		await Online.sign_up(who[0], "password1", who[1], true)
		await _confirm(who[0])
		await Online.refresh_account()
		for i in who[2].size():
			await Online.upload(_level(who[2][i], who[3][i], 14.2 + i * 9.7))
		Online.sign_out()
	await Online.sign_in("mira@example.com", "password1")
	var mine := _level("Work in progress", 0, 0.0)
	mine.erase("cleared")
	CustomLevels.save(mine)

	tree.change_scene_to_file(GameState.TITLE_SCENE)
	await _seconds(2.0)
	tree.current_scene._open_community()
	await _seconds(3.0)
	_shot("community")
	var community: CommunityPage = tree.current_scene.find_children("*", "CommunityPage", true, false)[0]
	community._open_account()
	await _seconds(1.0)
	_shot("account")
	var account: AccountPage = community.find_children("*", "AccountPage", true, false)[0]
	Online.sign_out()
	account._creating = true
	account._show()
	await _seconds(0.5)
	_shot("account_create")
	account._creating = false
	account._show()
	await _seconds(0.5)
	_shot("account_sign_in")
	account.queue_free()
	await Online.sign_in("mira@example.com", "password1")
	community.queue_free()
	tree.current_scene._open_levels()
	await _seconds(1.5)
	_shot("my_levels")
	for id in _ids:
		CustomLevels.delete(id)
	Online.sign_out()
	tree.quit()


func _shot(name: String) -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		get_viewport().get_texture().get_image().save_png(args[0].path_join(name + ".png"))


func _level(title: String, world: int, time: float) -> Dictionary:
	var d := CustomLevels.new_level()
	d.id = "shots_%d" % _ids.size()
	d.name = title
	d.world = world
	d.blocks.append({"pos": [0.0, -0.5, -12.0], "size": [6.0, 1.0, 6.0], "mat": "ground"})
	d.items.append({"type": "exit", "pos": [0.0, 0.0, -12.0], "dir": 0})
	if time > 0.0:
		CustomLevels.mark_cleared(d, time)
	_ids.append(d.id)
	return d


func _confirm(address: String) -> void:
	var r := await Online._request(HTTPClient.METHOD_GET, "http://127.0.0.1:9099/emulator/v1/projects/%s/oobCodes" % PROJECT)
	for code in r.data.get("oobCodes", []):
		if code.email == address and code.requestType == "VERIFY_EMAIL":
			await Online._post(Online._auth_url + "/accounts:update?key=" + Online.api_key, {"oobCode": code.oobCode})


func _seconds(t: float) -> void:
	await get_tree().create_timer(t).timeout
