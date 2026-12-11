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


## Sign in (or, after "Create an account", the same form with a name too).
func _show_form() -> void:
	var address := _field("Email", false)
	var password := _field("Password", true)
	var name_box: LineEdit = null
	if _creating:
		name_box = _field("Name others will see (3 to 20 letters)", false)
		name_box.max_length = 20
	var go := func():
		if _creating:
			_run(func(): return await Online.sign_up(address.text, password.text, name_box.text),
					"Account made. Check your email for the link that confirms it.")
		else:
			_run(func(): return await Online.sign_in(address.text, password.text), "Signed in")
	password.text_submitted.connect(func(_t): go.call())
	if name_box:
		name_box.text_submitted.connect(func(_t): go.call())
	_body.add_child(_button("Create account" if _creating else "Sign in", go))
	var other := UIStyle.back_link(func():
		_creating = not _creating
		_say("", UIStyle.MUTED)
		_show())
	other.text = "I already have an account" if _creating else "Create an account"
	_body.add_child(other)
	if not _creating:
		var forgot := UIStyle.back_link(func():
			_run(func(): return await Online.reset_password(address.text),
					"If that email has an account, a link to set a new password is on its way"))
		forgot.text = "Forgot your password?"
		_body.add_child(forgot)
	address.grab_focus.call_deferred()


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
