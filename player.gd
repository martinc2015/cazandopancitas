extends CharacterBody3D

var head: Node3D
var camera: Camera3D
var pitch := -0.015
var bob := 0.0
var crouching := false
var touch_mode := preload("res://touch_controls.gd").enabled()
var touch_controls: Control
var arcade_mode := false
const TOUCH_SPEED := 0.616
var jump_queued := false
var options_open := false
var locked := false
var wants_control := false
var web_lock_wait := 0.0
var web_free_look := false
var window_mouse := OS.get_name() == "Windows" and DisplayServer.get_name() != "headless"
var mouse_anchor := Vector2.ZERO
signal pause_requested
signal state_changed(locked: bool)

func _ready() -> void:
	floor_snap_length = 0.25
	var body := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.36
	capsule.height = 1.75
	body.shape = capsule
	body.position.y = 0.88
	add_child(body)
	head = Node3D.new()
	head.position.y = 1.68
	add_child(head)
	camera = Camera3D.new()
	camera.fov = 78.0
	camera.near = 0.055
	camera.far = 300.0
	head.add_child(camera)
	camera.current = true
	get_window().focus_entered.connect(_on_focus_entered)
	get_window().focus_exited.connect(_on_focus_exited)
	head.rotation.x = pitch

func set_locked(value: bool, resuming := false) -> void:
	wants_control = value
	if not value:
		jump_queued = false
	if touch_mode:
		_set_locked_state(value)
		return
	if OS.has_feature("web"):
		if value:
			# Escape can resume play even when the browser requires a fresh click
			# for unlimited mouse travel. Keep using relative motion on the canvas.
			if resuming:
				web_free_look = true
				_set_locked_state(true)
				var activation = JavaScriptBridge.get_interface("navigator").userActivation
				if activation and not activation.isActive:
					Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
					return
			web_lock_wait = 1.0
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		else:
			web_free_look = false
			web_lock_wait = 0.0
			_apply_mouse_capture(false)
		return
	_apply_mouse_capture(value and (DisplayServer.get_name() == "headless" or get_window().has_focus()))

func _apply_mouse_capture(value: bool) -> void:
	if DisplayServer.get_name() != "headless":
		if value and window_mouse:
			# Captured mode can get no mouse deltas from some Windows desktop
			# connections. Keep normal window motion, confine and hide the pointer.
			Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN
			_center_window_mouse()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE
	_set_locked_state(value)

func _set_locked_state(value: bool) -> void:
	if locked != value:
		locked = value
		state_changed.emit(value)

func _center_window_mouse() -> void:
	# This must be our focused window, not another app or a hidden/minimized game.
	if not get_window().has_focus():
		return
	mouse_anchor = get_viewport().get_visible_rect().get_center()
	get_viewport().warp_mouse(mouse_anchor)

func _on_focus_entered() -> void:
	if wants_control and touch_mode:
		_set_locked_state(true)
	elif wants_control and not OS.has_feature("web"):
		_apply_mouse_capture(true)

func _on_focus_exited() -> void:
	if locked:
		jump_queued = false
		web_free_look = false
		web_lock_wait = 0.0
		_apply_mouse_capture(false)

func _input(event: InputEvent) -> void:
	if options_open:
		return
	if not touch_mode and event is InputEventKey and event.physical_keycode == KEY_SPACE and event.pressed and not event.echo and locked:
		queue_jump()
		get_viewport().set_input_as_handled()
		return
	if touch_mode:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and (not locked or web_free_look):
		set_locked(true)
	elif event is InputEventMouseMotion and locked:
		_look_with_mouse(event)
		get_viewport().set_input_as_handled()

func _look_with_mouse(event: InputEventMouseMotion) -> void:
	var d: Vector2 = event.screen_relative if not event.screen_relative.is_zero_approx() else event.relative
	if window_mouse:
		# Absolute window positions also work when captured Raw Input isn't
		# delivered. Update the anchor before each recenter so warp adds no turn.
		var view := get_viewport().get_visible_rect()
		d = get_viewport().get_final_transform().basis_xform(event.position - mouse_anchor)
		mouse_anchor = event.position
		var edge := view.size * 0.22
		var central := Rect2(view.position+edge,view.size-edge*2.0)
		if not central.has_point(mouse_anchor):
			_center_window_mouse()
	if d.is_zero_approx():
		return
	_rotate_view(d)

func _rotate_view(d: Vector2) -> void:
	rotate_y(-d.x * 0.0022)
	pitch = clampf(pitch - d.y * 0.0022, -1.45, 1.45)
	head.rotation.x = pitch

func queue_jump() -> void:
	if locked and not options_open:
		jump_queued = true

func _physics_process(delta: float) -> void:
	if OS.has_feature("web") and not touch_mode:
		# Use the browser's observed state, not the frame when capture was requested.
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		if web_lock_wait > 0.0:
			if captured:
				web_lock_wait = 0.0
				var restore_hint := web_free_look
				web_free_look = false
				if restore_hint:
					state_changed.emit(true)
				else:
					_set_locked_state(true)
			else:
				web_lock_wait = maxf(0.0, web_lock_wait - delta)
		elif locked and not captured and not web_free_look:
			# Escape may be consumed by the browser.
			pause_requested.emit()
			return
	if not is_on_floor():
		velocity.y -= 16.0 * delta
	elif jump_queued and locked:
		velocity.y = 5.25
	jump_queued = false
	var axis := Vector2.ZERO
	if locked and touch_mode and is_instance_valid(touch_controls):
		axis = Vector2.UP
		_rotate_view(touch_controls.take_look())
	elif locked:
		axis = Vector2(
			float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
		).limit_length(1.0)
	var desired := transform.basis * Vector3(axis.x, 0.0, axis.y)
	crouching = locked and not touch_mode and (Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_C))
	var speed := walking_speed()
	head.position.y = lerpf(head.position.y, 1.12 if crouching else 1.68, 1.0 - exp(-delta * 14.0))
	velocity.x = move_toward(velocity.x, desired.x * speed, delta * 20.0)
	velocity.z = move_toward(velocity.z, desired.z * speed, delta * 20.0)
	move_and_slide()
	var moving := Vector2(velocity.x, velocity.z).length()
	bob += delta * (5.0 + moving * 1.0)
	var blend := minf(moving / 4.1, 1.0) if is_on_floor() else 0.0
	camera.position.y = lerpf(camera.position.y, sin(bob) * (0.014 if crouching else 0.032) * blend, delta * 9.0)

func walking_speed() -> float:
	if touch_mode:
		return TOUCH_SPEED*1.18 if arcade_mode else TOUCH_SPEED
	return 2.4 if crouching else (6.4 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.1)
