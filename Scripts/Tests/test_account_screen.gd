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

	# Use the project's standard primary Button theme, rather than a custom
	# flat-button variation; this is intentionally easy to style in the scene.
	assert_false(screen._switch.flat, "Account link uses the standard primary button style")
	assert_true(screen._switch.theme_type_variation.is_empty(), "Account link has no custom theme variation")
	var normal_box: StyleBoxFlat = screen._switch.get_theme_stylebox("normal") as StyleBoxFlat
	assert_true(normal_box != null and normal_box.bg_color.get_luminance() > 0.5, "Account link inherits the gold primary button background")

	# Back closes the screen.
	screen._back.emit_signal("pressed")
	await get_tree().process_frame
	assert_true(not is_instance_valid(screen) or not screen.is_inside_tree(), "Back closes the account screen")
