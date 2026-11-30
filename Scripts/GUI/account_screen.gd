class_name AccountScreen
extends Control

var _title: Label
var _identifier: LineEdit
var _password: LineEdit
var _message: Label
var _submit: Button
var _switch: Button
var _busy := false


func _ready() -> void:
	_build_ui()
	_refresh_state()
	Talo.players.identified.connect(_on_identified)


func _exit_tree() -> void:
	if Talo.players.identified.is_connected(_on_identified):
		Talo.players.identified.disconnect(_on_identified)


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color(0, 0, 0, 0.65)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(320, 0)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)

	_identifier = LineEdit.new()
	_identifier.placeholder_text = "Username"
	_identifier.max_length = 40
	box.add_child(_identifier)
	WebTextInput.attach(_identifier, "Username")

	_password = LineEdit.new()
	_password.placeholder_text = "Password"
	_password.secret = true
	_password.max_length = 128
	box.add_child(_password)
	WebTextInput.attach(_password, "Password")

	_message = Label.new()
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_message)

	_submit = Button.new()
	_submit.pressed.connect(_on_submit)
	box.add_child(_submit)

	_switch = Button.new()
	_switch.pressed.connect(_toggle_mode)
	box.add_child(_switch)

	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(_close)
	box.add_child(back)


func _refresh_state() -> void:
	var signed_in := Talo.current_alias != null and Talo.current_alias.service == "talo"
	_identifier.visible = not signed_in
	_password.visible = not signed_in
	_submit.text = "Log out" if signed_in else "Log in"
	_switch.visible = not signed_in
	_switch.text = "Create an account" if _submit.text == "Log in" else "Already have an account? Log in"
	_title.text = "Account: %s" % Talo.current_alias.identifier if signed_in else ("Create account" if _submit.text == "Register" else "Log in")
	if signed_in:
		_message.text = "Signed in as %s" % Talo.current_alias.identifier


func _toggle_mode() -> void:
	_submit.text = "Register" if _submit.text == "Log in" else "Log in"
	_title.text = "Create account" if _submit.text == "Register" else "Log in"
	_switch.text = "Already have an account? Log in" if _submit.text == "Register" else "Create an account"
	_message.text = ""


func _on_submit() -> void:
	if _busy:
		return
	_message.text = ""
	if Talo.current_alias != null and Talo.current_alias.service == "talo":
		_busy = true
		_submit.disabled = true
		await Talo.player_auth.logout()
		_busy = false
		_close()
		return

	var identifier := _identifier.text.strip_edges()
	if identifier.is_empty() or _password.text.is_empty():
		_message.text = "Username and password are required."
		return
	_busy = true
	_submit.disabled = true
	var is_register := _submit.text == "Register"
	var result
	if is_register:
		result = await Talo.player_auth.register(identifier, _password.text)
	else:
		result = await Talo.player_auth.login(identifier, _password.text)
	_busy = false
	_submit.disabled = false
	if not is_register and result.verification_required:
		_message.text = "This account requires email verification, which is not supported yet."
	elif result.success:
		_close()
	else:
		_message.text = result.error.message if result.error else "Account request failed."


func _on_identified(_alias: TaloPlayerAlias) -> void:
	_refresh_state()


func _close() -> void:
	queue_free()
