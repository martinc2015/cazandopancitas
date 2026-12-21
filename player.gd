extends CharacterBody3D

var head: Node3D
var camera: Camera3D
var pitch := -0.015
var bob := 0.0
var locked := false
var wants_control := false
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

func set_locked(value: bool) -> void:
	wants_control = value
	_apply_mouse_capture(value and (DisplayServer.get_name() == "headless" or get_window().has_focus()))

func _apply_mouse_capture(value: bool) -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE
	if locked != value:
		locked = value
		state_changed.emit(value)

func _on_focus_entered() -> void:
	if wants_control:
		_apply_mouse_capture(true)

func _on_focus_exited() -> void:
	if locked:
		_apply_mouse_capture(false)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		set_locked(false)
		get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not locked:
		set_locked(true)
	elif event is InputEventMouseMotion and locked:
		var d: Vector2 = event.screen_relative
		rotate_y(-d.x * 0.0022)
		pitch = clampf(pitch - d.y * 0.0022, -1.45, 1.45)
		head.rotation.x = pitch

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 16.0 * delta
	var axis := Vector2.ZERO
	if locked:
		axis = Vector2(
			float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
		).limit_length(1.0)
	var desired := transform.basis * Vector3(axis.x, 0.0, axis.y)
	var speed := 6.4 if Input.is_physical_key_pressed(KEY_SHIFT) else 4.1
	velocity.x = move_toward(velocity.x, desired.x * speed, delta * 20.0)
	velocity.z = move_toward(velocity.z, desired.z * speed, delta * 20.0)
	move_and_slide()
	var moving := Vector2(velocity.x, velocity.z).length()
	bob += delta * (5.0 + moving * 1.0)
	var blend := minf(moving / 4.1, 1.0) if is_on_floor() else 0.0
	camera.position.y = lerpf(camera.position.y, sin(bob) * 0.032 * blend, delta * 9.0)
