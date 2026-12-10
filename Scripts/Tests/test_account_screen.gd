## The account screen is built from Scenes/Menu/AccountScreen.tscn (no code
## layout): opening the scene shows the login form, the switch button flips
## between login and register, and back closes it. No network is involved.
extends TestCase

const SCENE: String = "res://Scenes/Menu/AccountScreen.tscn"


func _ready() -> void:
	print("\n=== test_account_screen ===")
	await run()
	_report()


func run() -> void:
	# Deterministic signed-out state regardless of any cached session.
	Talo.current_alias = null

	var screen: AccountScreen = load(SCENE).instantiate()
	add_child(screen)
	await get_tree().process_frame

	assert_true(screen._identifier.visible, "Login form shows the username field")
	assert_true(screen._password.visible and screen._password.secret, "Login form shows a masked password field")
	assert_eq(screen._submit.text, "Log in", "Submit starts as Log in")
	assert_eq(screen._switch.text, "Create an account", "Switch offers registration")
	assert_false(screen.is_signed_in(), "No account is signed in")

	screen._toggle_mode()
	assert_eq(screen._submit.text, "Register", "Switch flips submit to Register")
	assert_eq(screen._switch.text, "Already have an account? Log in", "Switch flips back to login")
	assert_eq(screen._title.text, "Create account", "Title follows the mode")

	screen._toggle_mode()
	assert_eq(screen._submit.text, "Log in", "Switching again returns to login")

	# Enter on username moves focus to password; Enter on password submits.
	screen._identifier.text_submitted.emit("luca")
	assert_true(screen._password.has_focus(), "Enter on username focuses password field")
	screen._identifier.text = ""
	screen._password.text = ""
	screen._password.text_submitted.emit("")
	assert_eq(screen._message.text, "Username and password are required.", "Enter on password triggers form validation")

	# Busy state shows loading status and locks inputs/buttons.
	screen._set_busy(true, "Logging in…")
	assert_true(screen._submit.disabled and screen._switch.disabled, "Busy state disables submit and switch buttons")
	assert_false(screen._identifier.editable or screen._password.editable, "Busy state locks text inputs")
	assert_eq(screen._message.text, "Logging in…", "Busy state displays loading status")
	screen._toggle_mode()
	assert_eq(screen._mode, AccountScreen.Mode.LOGIN, "Mode toggle is ignored while busy")
	screen._set_busy(false)
	assert_false(screen._submit.disabled or screen._switch.disabled, "Clearing busy re-enables buttons")
	assert_true(screen._identifier.editable and screen._password.editable, "Clearing busy unlocks text inputs")

	# Use the project's standard primary Button theme, rather than a custom
	# flat-button variation; this is intentionally easy to style in the scene.
	assert_false(screen._switch.flat, "Account link uses the standard primary button style")
	assert_true(screen._switch.theme_type_variation.is_empty(), "Account link has no custom theme variation")
	var normal_box: StyleBoxFlat = screen._switch.get_theme_stylebox("normal") as StyleBoxFlat
	assert_true(normal_box != null and normal_box.bg_color.get_luminance() > 0.5, "Account link inherits the gold primary button background")

	assert_false(WebTextInput.is_needed(), "WebTextInput DOM overlay is inactive off mobile web")
	assert_true(screen._identifier.virtual_keyboard_enabled, "Username LineEdit keeps native input enabled")
	assert_true(WebTextInput.is_control_interactive(screen._identifier), "Visible editable LineEdit is interactive")
	screen._identifier.visible = false
	assert_false(WebTextInput.is_control_interactive(screen._identifier), "Hidden LineEdit is not interactive")
	screen._identifier.visible = true
	screen.modulate = Color(1, 1, 1, 0)
	assert_false(WebTextInput.is_control_interactive(screen._identifier), "Transparent ancestor disables overlay interactivity")
	screen.modulate = Color.WHITE
	assert_eq(
		WebTextInput.compute_css_rect(Rect2(48, 80, 240, 40), Vector2(480, 800), Rect2(100, 20, 240, 400)),
		Rect2(124, 60, 120, 20),
		"compute_css_rect maps Godot viewport coordinates into CSS canvas pixels"
	)

	# Back closes the screen.
	screen._back.emit_signal("pressed")
	await get_tree().process_frame
	assert_true(not is_instance_valid(screen) or not screen.is_inside_tree(), "Back closes the account screen")
