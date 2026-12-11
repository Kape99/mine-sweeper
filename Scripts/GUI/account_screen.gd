class_name AccountScreen
extends Control

## Account screen: log in, register, or log out (Talo player auth).
## The layout lives in Scenes/Menu/AccountScreen.tscn.

@onready var _title: Label = %Title
@onready var _identifier: LineEdit = %Identifier
@onready var _password_row: HBoxContainer = %PasswordRow
@onready var _password: LineEdit = %Password
@onready var _show_password: Button = %ShowPasswordButton
@onready var _confirm_password: LineEdit = %ConfirmPassword
@onready var _message: Label = %Message
@onready var _submit: Button = %SubmitButton
@onready var _switch: Button = %SwitchButton
@onready var _back: Button = %BackButton

var _busy := false
enum Mode { LOGIN, REGISTER }
var _mode := Mode.LOGIN


func _ready() -> void:
	WebTextInput.attach(_identifier, "Username")
	WebTextInput.attach(_password, "Password")
	WebTextInput.attach(_confirm_password, "Confirm password")
	_submit.pressed.connect(_on_submit)
	_switch.pressed.connect(_toggle_mode)
	_back.pressed.connect(_close)
	_show_password.toggled.connect(_on_show_password_toggled)
	_identifier.text_submitted.connect(func(_t: String) -> void: _password.grab_focus())
	_password.text_submitted.connect(_on_password_submitted)
	_confirm_password.text_submitted.connect(func(_t: String) -> void: _on_submit())
	$Background.gui_input.connect(_on_background_gui_input)
	Talo.players.identified.connect(_on_identified)
	_refresh_state()
	$CenterContainer/Panel.modulate.a = 0.0
	create_tween().tween_property($CenterContainer/Panel, "modulate:a", 1.0, 0.16)


func _exit_tree() -> void:
	if Talo.players.identified.is_connected(_on_identified):
		Talo.players.identified.disconnect(_on_identified)


## True when the current Talo identity is an authenticated account
## (guest/nickname identities use other services).
static func is_signed_in() -> bool:
	return Talo.current_alias != null and Talo.current_alias.service == "talo"


func _on_background_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventGesture:
		accept_event()


func _on_show_password_toggled(shown: bool) -> void:
	_password.secret = not shown
	_confirm_password.secret = not shown
	_show_password.text = "Hide" if shown else "Show"


func _on_password_submitted(_text: String) -> void:
	if _mode == Mode.REGISTER:
		_confirm_password.grab_focus()
	else:
		_on_submit()


func _refresh_state() -> void:
	var signed_in := is_signed_in()
	_identifier.visible = not signed_in
	_password_row.visible = not signed_in
	_confirm_password.visible = not signed_in and _mode == Mode.REGISTER
	_submit.text = "Log out" if signed_in else ("Register" if _mode == Mode.REGISTER else "Log in")
	_switch.visible = not signed_in
	_switch.text = "Already have an account? Log in" if _mode == Mode.REGISTER else "Create an account"
	if signed_in:
		_title.text = "Account"
		_message.text = "Signed in as %s" % Talo.current_alias.identifier
	else:
		_title.text = "Create account" if _mode == Mode.REGISTER else "Log in"
		_message.text = ""


func _toggle_mode() -> void:
	if _busy:
		return
	_mode = Mode.REGISTER if _mode == Mode.LOGIN else Mode.LOGIN
	_confirm_password.text = ""
	_message.text = ""
	_refresh_state()


func _set_busy(busy: bool, status_text: String = "") -> void:
	_busy = busy
	_submit.disabled = busy
	_switch.disabled = busy
	_show_password.disabled = busy
	_identifier.editable = not busy
	_password.editable = not busy
	_confirm_password.editable = not busy
	if not status_text.is_empty():
		_message.text = status_text


func _on_submit() -> void:
	if _busy:
		return
	_message.text = ""

	if is_signed_in():
		_set_busy(true, "Signing out…")
		await Talo.player_auth.logout()
		if not is_inside_tree():
			return
		_set_busy(false)
		_mode = Mode.LOGIN
		_close()
		return

	var identifier := _identifier.text.strip_edges()
	if identifier.is_empty() or _password.text.is_empty():
		_message.text = "Username and password are required."
		return

	var is_register := _mode == Mode.REGISTER
	if is_register and _password.text != _confirm_password.text:
		_message.text = "Passwords do not match."
		return

	_set_busy(true, "Creating account…" if is_register else "Signing in…")
	var result
	if is_register:
		result = await Talo.player_auth.register(identifier, _password.text)
	else:
		result = await Talo.player_auth.login(identifier, _password.text)
	if not is_inside_tree():
		return
	_set_busy(false)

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
