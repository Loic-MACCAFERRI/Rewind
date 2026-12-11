class_name AccountPage
extends Control
## Your online account: sign in, create one, confirm your email, sign out.
## Opened over the community page or the list of your levels (it covers the
## whole screen and closes itself with `closed`, like the other pages).
##
## Accounts are Firebase Authentication accounts (email + password); see
## Online. A new account must confirm its email address (a link in an email
## from Firebase) before it can upload: that's checked by the server's rules.

signal closed

var _body: VBoxContainer
var _message: Label
var _creating := false            ## showing "Create account" instead of "Sign in"
var _busy := false                ## waiting for the server: buttons do nothing
var _delete_armed := false        ## "Delete my account" was pressed once


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP           # the page under it can't be clicked
	add_child(UIStyle.backdrop(true))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.custom_minimum_size.x = 460
	UIStyle.pin(col, Vector2(0, 0), Vector2(104, 96))
	add_child(col)
	col.add_child(UIStyle.caption("Community levels"))
	col.add_child(UIStyle.heading("Account", 44))
	var gap := Control.new()
	gap.custom_minimum_size.y = 24
	col.add_child(gap)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 12)
	col.add_child(_body)
	_message = UIStyle.label("", "body", 16, UIStyle.MUTED)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size = Vector2(460, 48)
	col.add_child(_message)

	var back := UIStyle.back_link(_close)
	UIStyle.pin(back, Vector2(0, 1), Vector2(104, -40), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	add_child(back)
	_show()


## Build the page for the state we're in: not set up, signed in, or not.
func _show() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	if not Online.configured():
		_say("Online levels aren't set up in this copy of the game yet. FIREBASE_SETUP.md explains how.", UIStyle.MUTED)
		return
	if Online.signed_in():
		_show_account()
	else:
		_show_form()


func _show_account() -> void:
	_body.add_child(UIStyle.label(Online.account_name, "heading", 28))
	_body.add_child(UIStyle.label(Online.email, "body", 16, UIStyle.MUTED))
	if not Online.consented:
		# An account from before the policies existed, or they've changed since.
		var note := UIStyle.label("The Terms of Use or the Privacy Policy are new or have changed. Accept them to use the online features.",
				"body", 16, UIStyle.GOLD)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = 460
		_body.add_child(note)
		var tick := _tick_box("I agree with the [url=terms]Terms of Use[/url] and the [url=privacy]Privacy Policy[/url]")
		_body.add_child(_button("Accept", func():
			if not tick.button_pressed:
				_say("Tick the box first", UIStyle.DANGER)
				return
			_run(Online.record_consent, "Thanks: accepted")))
	if Online.confirmed:
		_body.add_child(UIStyle.label("Email confirmed: you can upload levels", "body", 16, UIStyle.GREEN))
	else:
		var note := UIStyle.label("Confirm your email to upload: open the link in the email we sent you, then press the button below.",
				"body", 16, UIStyle.GOLD)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size.x = 460
		_body.add_child(note)
		_body.add_child(_button("I've confirmed it", _check_confirmed))
		_body.add_child(_button("Send the email again", _resend))
	_body.add_child(_button("Sign out", _sign_out))
	_add_delete()
	_add_policy_links()


## Sign in (or, after "Create an account", the same form with a name too).
func _show_form() -> void:
	var address := _field("Email", false)
	var password := _field("Password", true)
	var name_box: LineEdit = null
	var age: CheckBox = null
	var agree: CheckBox = null
	if _creating:
		name_box = _field("Name others will see (3 to 20 letters)", false)
		name_box.max_length = 20
		# Two boxes, both needed: the age, then accepting the two pages.
		age = _tick_box("I'm at least 15, or 13 with parental consent")
		agree = _tick_box("By creating an account, I agree with the [url=terms]Terms of Use[/url] and the [url=privacy]Privacy Policy[/url]")
	var go := func():
		if _creating:
			_run(func(): return await _create(address.text, password.text, name_box.text, age.button_pressed, agree.button_pressed),
					"Account made. Check your email for the link that confirms it.")
		else:
			_run(func(): return await Online.sign_in(address.text, password.text), "Signed in")
	password.text_submitted.connect(func(_t): go.call())
	if name_box:
		name_box.text_submitted.connect(func(_t): go.call())
	_body.add_child(_button("Create account" if _creating else "Sign in", go))
	# The other choices, in one row under the button, lined up with its left edge.
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation", 32)
	choices.add_child(_link("I already have an account" if _creating else "Create an account", func():
		_creating = not _creating
		_say("", UIStyle.MUTED)
		_show()))
	if not _creating:
		choices.add_child(_link("Forgot your password?", func():
			_run(func(): return await Online.reset_password(address.text),
					"If that email has an account, a link to set a new password is on its way")))
	_body.add_child(choices)
	_add_policy_links()
	address.grab_focus.call_deferred()


## A tick box with its text beside it. The text can hold links
## ([url=terms] / [url=privacy]) that open the pages in the browser.
func _tick_box(bbcode: String) -> CheckBox:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var tick := CheckBox.new()
	tick.focus_mode = Control.FOCUS_ALL
	tick.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(tick)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.custom_minimum_size.x = 420
	text.add_theme_font_size_override("normal_font_size", 15)
	text.add_theme_color_override("default_color", UIStyle.MUTED)
	text.text = bbcode
	text.meta_clicked.connect(func(which): _open_policy(str(which)))
	text.meta_underlined = true
	text.add_theme_color_override("font_selected_color", UIStyle.ACCENT)
	row.add_child(text)
	_body.add_child(row)
	return tick


## Create the account, once both boxes are ticked.
func _create(address: String, password: String, player_name: String, old_enough: bool, agreed: bool) -> Dictionary:
	if not old_enough:
		return {"ok": false, "error": "You must be at least 15, or 13 with parental consent"}
	return await Online.sign_up(address, password, player_name, agreed)


## Links to both pages, at the bottom of the form.
## Set apart from the form, smaller and quieter than its links: they're for
## reading, not part of signing in.
func _add_policy_links() -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 16
	_body.add_child(gap)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	for page in [["Terms of Use", "terms"], ["Privacy Policy", "privacy"]]:
		var link := _link(page[0], _open_policy.bind(page[1]))
		link.add_theme_font_override("font", UIStyle.font("body"))
		link.add_theme_font_size_override("font_size", 15)
		link.add_theme_color_override("font_color", UIStyle.DIM)
		row.add_child(link)
	_body.add_child(row)


## A text link (the style of the Back link), as wide as its text and
## starting at the left edge, so links line up with the fields above them.
func _link(text: String, on_press: Callable) -> Button:
	var link := UIStyle.back_link(on_press)
	link.text = text
	link.alignment = HORIZONTAL_ALIGNMENT_LEFT
	link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return link


func _open_policy(which: String) -> void:
	OS.shell_open(OnlineConfig.TERMS_URL if which == "terms" else OnlineConfig.PRIVACY_URL)


## "Delete my account": type the password, press twice. Removes the account
## and everything linked to it (Online.delete_account); your levels stay on
## this computer.
func _add_delete() -> void:
	var gap := Control.new()
	gap.custom_minimum_size.y = 12
	_body.add_child(gap)
	var password := _field("Password, to delete your account", true)
	var delete := _button("Press again: delete everything for good" if _delete_armed else "Delete my account", func():
		if password.text == "":
			_say("Type your password first", UIStyle.DANGER)
			return
		if not _delete_armed:
			_delete_armed = true
			_say("This deletes your account, your uploaded levels and your reports. It can't be undone. Your levels stay on this computer.", UIStyle.GOLD)
			_show_keeping(password.text)
			return
		_delete_armed = false
		_run(func(): return await Online.delete_account(password.text), "Your account and its data are deleted"))
	delete.add_theme_color_override("font_color", UIStyle.DANGER)
	_body.add_child(delete)


## Redraw the page (so the button says "Press again"), keeping the password typed.
func _show_keeping(password: String) -> void:
	var message := _message.text
	var colour := _message.get_theme_color("font_color")
	_show()
	_say(message, colour)
	for c in _body.find_children("*", "LineEdit", true, false):
		if (c as LineEdit).secret:
			(c as LineEdit).text = password


func _field(placeholder: String, secret: bool) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.secret = secret
	e.custom_minimum_size = Vector2(460, 44)
	_body.add_child(e)
	return e


func _button(text: String, on_press: Callable) -> Button:
	var b := UIMenuButton.make(text, on_press, "panel")
	b.custom_minimum_size.x = 460
	return b


## Wait for a call to the server, then say how it went and redraw. `call` is a
## function that talks to the server (a coroutine: it waits for the answer).
func _run(call: Callable, success: String) -> void:
	if _busy:
		return
	_busy = true
	_say("One moment…", UIStyle.MUTED)
	var r: Dictionary = await call.call()
	_busy = false
	if not is_inside_tree():
		return
	if r.ok:
		_say(success, UIStyle.GREEN)
	else:
		_say(r.error, UIStyle.DANGER)
	_show()


func _check_confirmed() -> void:
	await _run(Online.refresh_account, "")
	if Online.confirmed:
		_say("Email confirmed: you can upload levels", UIStyle.GREEN)
	elif _message.text == "":
		_say("Not confirmed yet. Open the link in the email (check the spam folder too)", UIStyle.GOLD)


func _resend() -> void:
	_run(Online.send_confirmation, "Sent. Check your email (and the spam folder)")


func _sign_out() -> void:
	Online.sign_out()
	_say("Signed out", UIStyle.MUTED)
	_show()


func _say(text: String, color: Color) -> void:
	_message.text = text
	_message.add_theme_color_override("font_color", color)


func _close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()
