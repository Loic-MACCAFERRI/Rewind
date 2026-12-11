extends Node
## Screenshots of building together, against the Firebase emulators (like
## tests/room_test.gd): the list of your levels (with Build together), the
## Build together page, and the editor in a room while two other players
## change things. Saved as PNGs in <dir>.
##   cd firebase
##   firebase emulators:exec --only auth,firestore --project demo-rewind
##       "<godot> --path .. res://tests/room_shots.tscn -- <dir>"

const PROJECT := "demo-rewind"
const ONLINE_SCRIPT := preload("res://scripts/online/online.gd")
var _ids: Array[String] = []


func _ready() -> void:
	GameState.save_enabled = false
	GameState.play_stories = false
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	var dummy := Node.new()
	tree.root.add_child(dummy)
	tree.current_scene = dummy
	Online.use_emulator(PROJECT)
	await Online._request(HTTPClient.METHOD_DELETE, "http://127.0.0.1:9099/emulator/v1/projects/%s/accounts" % PROJECT)
	await Online._request(HTTPClient.METHOD_DELETE, "http://127.0.0.1:8080/emulator/v1/projects/%s/databases/(default)/documents" % PROJECT)
	await _sign_up(Online, "mira@example.com", "Mira")
	var tom: Node = ONLINE_SCRIPT.new()
	add_child(tom)
	tom.use_emulator(PROJECT)
	await _sign_up(tom, "tom@example.com", "Tomasz")
	var lea: Node = ONLINE_SCRIPT.new()
	add_child(lea)
	lea.use_emulator(PROJECT)
	await _sign_up(lea, "lea@example.com", "Lea")
	CustomLevels.save(_level("Clockwork Canyon"))

	tree.change_scene_to_file(GameState.TITLE_SCENE)
	await _seconds(2.0)
	tree.current_scene._open_levels()
	await _seconds(1.0)
	_shot("room_levels")
	var list: LevelList = tree.current_scene.find_children("*", "LevelList", true, false)[0]
	list._build_together()
	await _seconds(1.0)
	_shot("room_page")
	var page: BuildTogetherPage = list.find_children("*", "BuildTogetherPage", true, false)[0]
	page._host()
	await _seconds(4.0)                               # the editor opens, in the room
	var code := Online.room.code
	var t := BuildRoom.new(tom)
	add_child(t)
	await t.join(code)
	var l := BuildRoom.new(lea)
	add_child(l)
	await l.join(code)
	Online.room._check_in = 0.0
	await _seconds(2.0)
	t.level.blocks.append({"pos": [5.0, 0.5, -8.0], "size": [4.0, 1.0, 4.0], "mat": "alt"})
	t.local_changed()
	l.level.items.append({"type": "spinner", "pos": [-3.0, 0.0, -6.0], "dir": 0})
	l.local_changed()
	await _until(func(): return Online.room.level.blocks.size() == 3 and Online.room.level.items.size() == 3, 10.0)
	await _seconds(0.3)
	_shot("room_editor")
	await Online.room.leave()
	for id in _ids + ["room_" + code]:
		CustomLevels.delete(id)
	Online.sign_out()
	tom.sign_out()
	lea.sign_out()
	tree.quit()


func _sign_up(net: Node, address: String, player_name: String) -> void:
	await net.sign_up(address, "password1", player_name, true)
	var codes: Dictionary = await net._request(HTTPClient.METHOD_GET, "http://127.0.0.1:9099/emulator/v1/projects/%s/oobCodes" % PROJECT)
	for oob in codes.data.get("oobCodes", []):
		if oob.email == address and oob.requestType == "VERIFY_EMAIL":
			await net._post(net._auth_url + "/accounts:update?key=" + net.api_key, {"oobCode": oob.oobCode})
	await net.refresh_account()


func _level(title: String) -> Dictionary:
	var d := CustomLevels.new_level()
	d.id = "shots_room_%d" % _ids.size()
	d.name = title
	d.world = 3
	d.blocks.append({"pos": [0.0, -0.5, -12.0], "size": [6.0, 1.0, 6.0], "mat": "ground"})
	d.items.append({"type": "exit", "pos": [0.0, 0.0, -12.0], "dir": 0})
	_ids.append(d.id)
	return d


func _shot(name: String) -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		get_viewport().get_texture().get_image().save_png(args[0].path_join(name + ".png"))


func _until(cond: Callable, seconds: float) -> bool:
	var waited := 0.0
	while waited < seconds:
		if cond.call():
			return true
		await _seconds(0.25)
		waited += 0.25
	return cond.call()


func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout
