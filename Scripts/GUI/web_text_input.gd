## Text entry overlay for touch-only mobile web builds.
##
## Godot draws its text fields on a canvas, and mobile browsers only open
## their on-screen keyboard for a focused HTML input. On iOS Safari and
## Android Chrome, focusing an input from inside Godot's frame loop is often
## blocked because it runs outside the DOM touch gesture; meanwhile, using
## [code]window.prompt()[/code] shows an intrusive browser popup and exposes
## passwords in plain text.
##
## Instead, on touch-only mobile web builds, [method attach] mounts a
## transparent HTML [code]<input>[/code] directly over the [LineEdit]'s
## canvas rect. Tapping the field focuses the real DOM input inside the
## browser's own touch gesture — opening the native keyboard reliably with
## proper [code]type="password"[/code] masking and autofill — while Godot's
## styled [LineEdit] remains visible underneath and stays synced live.
##
## Everywhere else (desktop web, Android native, desktop native) the field
## is left untouched.
##
## Note: [method DisplayServer.is_touchscreen_available] must NOT be used
## here — this project sets [code]pointing/emulate_touch_from_mouse=true[/code],
## which makes Godot report a touchscreen even on desktop browsers.
class_name WebTextInput
extends RefCounted

const _OVERLAY_NODE_NAME: String = "_WebTextInputOverlay"


## True when text fields need the mobile-browser DOM input overlay.
static func is_needed() -> bool:
	if not OS.has_feature("web"):
		return false
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	return bool(JavaScriptBridge.eval(
		"!!(window.matchMedia && window.matchMedia('(pointer: coarse) and (hover: none)').matches)",
		true
	))


## Projects a Control's Godot-viewport [param control_rect] into fixed CSS
## pixel coordinates over the HTML canvas's [param canvas_rect].
static func compute_css_rect(control_rect: Rect2, viewport_size: Vector2, canvas_rect: Rect2) -> Rect2:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return Rect2()
	if canvas_rect.size.x <= 0.0 or canvas_rect.size.y <= 0.0:
		return Rect2()
	var scale_x: float = canvas_rect.size.x / viewport_size.x
	var scale_y: float = canvas_rect.size.y / viewport_size.y
	return Rect2(
		Vector2(
			canvas_rect.position.x + control_rect.position.x * scale_x,
			canvas_rect.position.y + control_rect.position.y * scale_y,
		),
		Vector2(
			control_rect.size.x * scale_x,
			control_rect.size.y * scale_y,
		),
	)


## True when [param edit] is visible, editable, processing, and not hidden
## via transparent [member CanvasItem.modulate] on itself or an ancestor
## (e.g. a screen hidden in-place by [ScreenManager]).
static func is_control_interactive(edit: LineEdit) -> bool:
	if not is_instance_valid(edit) or not edit.is_inside_tree():
		return false
	if not edit.is_visible_in_tree() or not edit.editable or not edit.can_process():
		return false
	var node: Node = edit
	while node:
		if node is CanvasItem and (node as CanvasItem).modulate.a <= 0.01:
			return false
		node = node.get_parent()
	return edit.size.x > 0.0 and edit.size.y > 0.0


## Mounts a transparent HTML [code]<input>[/code] over [param edit] on
## touch-only mobile web builds. No-op on desktop web and native platforms.
static func attach(edit: LineEdit, title: String, autocomplete: String = "off") -> void:
	if not is_needed() or not is_instance_valid(edit):
		return
	if edit.has_node(_OVERLAY_NODE_NAME):
		return
	edit.virtual_keyboard_enabled = false
	var bridge: _OverlayBridge = _OverlayBridge.new(edit, title, autocomplete)
	bridge.name = _OVERLAY_NODE_NAME
	edit.add_child(bridge)


## Child node that owns one DOM [code]<input>[/code] element and its JS
## callbacks for the lifetime of the attached [LineEdit].
class _OverlayBridge:
	extends Node

	var _edit: LineEdit
	var _title: String
	var _autocomplete: String

	var _window: JavaScriptObject
	var _canvas: JavaScriptObject
	var _input: JavaScriptObject
	var _on_input_cb: JavaScriptObject
	var _on_focus_cb: JavaScriptObject
	var _on_keydown_cb: JavaScriptObject
	var _on_resize_cb: JavaScriptObject

	var _syncing_from_dom: bool = false
	var _last_visible: bool = false
	var _last_css_rect: Rect2 = Rect2()

	func _init(p_edit: LineEdit, p_title: String, p_autocomplete: String) -> void:
		_edit = p_edit
		_title = p_title
		_autocomplete = p_autocomplete

	func _ready() -> void:
		var document: JavaScriptObject = JavaScriptBridge.get_interface("document")
		_window = JavaScriptBridge.get_interface("window")
		if document == null or _window == null:
			return
		_canvas = document.querySelector("canvas")
		if _canvas == null:
			return

		_input = document.createElement("input")
		_input.type = "password" if _edit.secret else "text"
		_input.value = _edit.text
		_input.placeholder = _title
		_input.autocomplete = _autocomplete
		_input.autocapitalize = "none"
		_input.spellcheck = false
		_input.setAttribute("autocorrect", "off")
		_input.setAttribute("aria-label", _title)
		_input.setAttribute("enterkeyhint", "done")
		if _edit.max_length > 0:
			_input.maxLength = _edit.max_length

		var style: JavaScriptObject = _input.style
		style.position = "fixed"
		style.zIndex = "1000"
		style.boxSizing = "border-box"
		style.margin = "0"
		style.padding = "0"
		style.border = "none"
		style.outline = "none"
		style.background = "transparent"
		# >= 16px prevents iOS Safari from auto-zooming the viewport on focus.
		style.fontSize = "16px"
		# Small non-zero opacity keeps the input interactive/focusable in WebKit
		# and Blink while letting Godot's styled LineEdit show through cleanly.
		style.opacity = "0.001"
		style.display = "none"

		_on_input_cb = JavaScriptBridge.create_callback(_on_dom_input)
		_on_focus_cb = JavaScriptBridge.create_callback(_on_dom_focus)
		_on_keydown_cb = JavaScriptBridge.create_callback(_on_dom_keydown)
		_on_resize_cb = JavaScriptBridge.create_callback(_on_window_resize)

		_input.addEventListener("input", _on_input_cb)
		_input.addEventListener("focus", _on_focus_cb)
		_input.addEventListener("keydown", _on_keydown_cb)
		_window.addEventListener("resize", _on_resize_cb)
		document.body.appendChild(_input)

		_edit.resized.connect(_sync_dom)
		_edit.item_rect_changed.connect(_sync_dom)
		_edit.visibility_changed.connect(_sync_dom)
		_edit.text_changed.connect(_on_edit_text_changed)
		get_viewport().size_changed.connect(_sync_dom)

		call_deferred("_sync_dom")

	func _process(_delta: float) -> void:
		# Keeps overlay aligned during ScreenManager fade/layout transitions or
		# mobile virtual-keyboard viewport shifts. Only mutates DOM on change.
		_sync_dom()

	func _exit_tree() -> void:
		if _input != null:
			_input.removeEventListener("input", _on_input_cb)
			_input.removeEventListener("focus", _on_focus_cb)
			_input.removeEventListener("keydown", _on_keydown_cb)
			_input.blur()
			_input.remove()
		if _window != null and _on_resize_cb != null:
			_window.removeEventListener("resize", _on_resize_cb)
		_input = null
		_canvas = null
		_window = null
		_on_input_cb = null
		_on_focus_cb = null
		_on_keydown_cb = null
		_on_resize_cb = null

	func _on_dom_input(_args: Array) -> void:
		if _input == null or not is_instance_valid(_edit):
			return
		var text: String = str(_input.value)
		if _edit.max_length > 0 and text.length() > _edit.max_length:
			text = text.left(_edit.max_length)
			_input.value = text
		_syncing_from_dom = true
		_edit.text = text
		_edit.caret_column = text.length()
		_edit.text_changed.emit(text)
		_syncing_from_dom = false

	func _on_dom_focus(_args: Array) -> void:
		if _input == null or not is_instance_valid(_edit):
			return
		if str(_input.value) != _edit.text:
			_input.value = _edit.text

	func _on_dom_keydown(args: Array) -> void:
		if _input == null or not is_instance_valid(_edit) or args.is_empty():
			return
		if str(args[0].key) == "Enter":
			_input.blur()
			_edit.text_submitted.emit(_edit.text)

	func _on_window_resize(_args: Array) -> void:
		_sync_dom()

	func _on_edit_text_changed(new_text: String) -> void:
		if _syncing_from_dom or _input == null:
			return
		if str(_input.value) != new_text:
			_input.value = new_text

	func _sync_dom() -> void:
		if _input == null or _canvas == null or not is_instance_valid(_edit):
			return
		var should_show: bool = WebTextInput.is_control_interactive(_edit)
		if not should_show:
			if _last_visible:
				_input.blur()
				_input.style.display = "none"
				_last_visible = false
			return

		var control_rect: Rect2 = _edit.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, _edit.size)
		var vp_size: Vector2 = _edit.get_viewport().get_visible_rect().size
		var dom_rect: JavaScriptObject = _canvas.getBoundingClientRect()
		var canvas_rect: Rect2 = Rect2(
			Vector2(float(dom_rect.left), float(dom_rect.top)),
			Vector2(float(dom_rect.width), float(dom_rect.height)),
		)
		var css_rect: Rect2 = WebTextInput.compute_css_rect(control_rect, vp_size, canvas_rect)
		if css_rect.size.x <= 0.0 or css_rect.size.y <= 0.0:
			if _last_visible:
				_input.style.display = "none"
				_last_visible = false
			return

		var style: JavaScriptObject = _input.style
		if not _last_visible:
			style.display = "block"
			_last_visible = true
		if not _rects_close(_last_css_rect, css_rect):
			style.left = "%.1fpx" % css_rect.position.x
			style.top = "%.1fpx" % css_rect.position.y
			style.width = "%.1fpx" % css_rect.size.x
			style.height = "%.1fpx" % css_rect.size.y
			_last_css_rect = css_rect

	static func _rects_close(a: Rect2, b: Rect2) -> bool:
		return (
			absf(a.position.x - b.position.x) < 0.5
			and absf(a.position.y - b.position.y) < 0.5
			and absf(a.size.x - b.size.x) < 0.5
			and absf(a.size.y - b.size.y) < 0.5
		)
