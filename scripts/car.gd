extends CharacterBody3D
class_name RallyCar

@export var paint: Color = Color(0.08, 0.22, 0.85)
@export var player_id: int = 1
@export var vehicle_id: int = 1

const ACCELERATION := 25.0
const MAX_SPEED := 42.0
const REVERSE_SPEED := 12.0
const STEER_RATE := 1.65
const GRIP := 7.5
const HANDBRAKE_GRIP := 1.2
const WHEEL_RADIUS := 0.43
const SUBARU_MODEL: PackedScene = preload("res://art/vehicles/subaru_gc8.glb")
const EVO_MODEL: PackedScene = preload("res://art/vehicles/evo_vi_marlboro.glb")

var throttle := 0.0
var steering := 0.0
var handbrake := false
var camera_yaw := 0.0
var camera_pitch := -0.18
var first_person := false
var sync_timer := 0.0
var body_mesh: MeshInstance3D
var camera_pivot: Node3D
var camera: Camera3D
var wheel_nodes: Array[Node3D] = []
var front_wheel_nodes: Array[Node3D] = []
var remote_target_position := Vector3.ZERO
var remote_target_rotation := Vector3.ZERO
var remote_target_velocity := Vector3.ZERO

func _ready() -> void:
    _build_car()
    _build_camera()
    if is_multiplayer_authority():
        camera.current = true
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    else:
        camera.current = false

func _build_car() -> void:
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(1.95, 0.95, 4.55)
    collision.shape = shape
    collision.position.y = 0.5
    add_child(collision)

    var model_scene: PackedScene = SUBARU_MODEL if vehicle_id == 1 else EVO_MODEL
    if model_scene != null:
        var vehicle_model := model_scene.instantiate()
        vehicle_model.name = "VehicleModel"
        vehicle_model.position.y = -0.18
        vehicle_model.rotation.y = PI
        add_child(vehicle_model)
        _collect_wheels(vehicle_model)
        return

    body_mesh = MeshInstance3D.new()
    var body := BoxMesh.new()
    body.size = Vector3(1.85, 0.58, 4.0)
    body_mesh.mesh = body
    body_mesh.position.y = 0.72
    body_mesh.material_override = _material(paint, 0.28, 0.25)
    add_child(body_mesh)

    var cabin := MeshInstance3D.new()
    var cabin_mesh := BoxMesh.new()
    cabin_mesh.size = Vector3(1.48, 0.62, 1.85)
    cabin.mesh = cabin_mesh
    cabin.position = Vector3(0, 1.27, -0.12)
    cabin.material_override = _material(Color(0.055, 0.075, 0.09), 0.12, 0.05)
    add_child(cabin)

    for x in [-0.98, 0.98]:
        for z in [-1.35, 1.35]:
            var wheel := MeshInstance3D.new()
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.39
            wheel_mesh.bottom_radius = 0.39
            wheel_mesh.height = 0.24
            wheel.mesh = wheel_mesh
            wheel.rotation.z = PI / 2.0
            wheel.position = Vector3(x, 0.4, z)
            wheel.material_override = _material(Color(0.025, 0.028, 0.032), 0.9, 0.0)
            add_child(wheel)
            wheel_nodes.append(wheel)

    var front := MeshInstance3D.new()
    var front_mesh := BoxMesh.new()
    front_mesh.size = Vector3(1.5, 0.13, 0.12)
    front.mesh = front_mesh
    front.position = Vector3(0, 0.8, -2.02)
    front.material_override = _material(Color(0.85, 0.9, 1.0), 0.18, 0.2)
    add_child(front)

func _collect_wheels(node: Node) -> void:
    if node is Node3D and node.name.begins_with("Wheel_"):
        wheel_nodes.append(node)
        if node.name.begins_with("Wheel_Front"):
            front_wheel_nodes.append(node)
    for child in node.get_children():
        _collect_wheels(child)

func _build_camera() -> void:
    camera_pivot = Node3D.new()
    camera_pivot.position = Vector3(0, 1.35, 0)
    add_child(camera_pivot)
    camera = Camera3D.new()
    camera.position = Vector3(0, 4.2, 10.5)
    camera.fov = 76.0
    camera_pivot.add_child(camera)
    camera.look_at(camera_pivot.to_global(Vector3(0, 0.55, -8.0)), Vector3.UP)

func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = roughness
    mat.metallic = metallic
    return mat

func _unhandled_input(event: InputEvent) -> void:
    if not is_multiplayer_authority():
        return
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        camera_yaw -= event.relative.x * 0.0035
        camera_pitch = clamp(camera_pitch - event.relative.y * 0.0028, -0.75, 0.22)
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_C:
            first_person = not first_person
            camera.position = Vector3(0, 1.25, 0.15) if first_person else Vector3(0, 4.2, 10.5)
            camera.fov = 88.0 if first_person else 76.0
        elif event.keycode == KEY_ESCAPE:
            Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    if event is InputEventMouseButton and event.pressed:
        if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
            Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _physics_process(delta: float) -> void:
    if is_multiplayer_authority():
        _read_controls()
        _drive(delta)
    else:
        global_position = global_position.lerp(remote_target_position, clamp(delta * 12.0, 0.0, 1.0))
        global_rotation = global_rotation.lerp(remote_target_rotation, clamp(delta * 12.0, 0.0, 1.0))
        velocity = remote_target_velocity
    if camera_pivot:
        camera_pivot.rotation.y = camera_yaw
        camera_pivot.rotation.x = camera_pitch
    var forward_speed := velocity.dot(-global_transform.basis.z)
    for wheel in wheel_nodes:
        wheel.rotate_x(-forward_speed * delta / WHEEL_RADIUS)
    for wheel in front_wheel_nodes:
        wheel.rotation.y = -steering * 0.34

func _read_controls() -> void:
    throttle = Input.get_axis("brake", "accelerate")
    steering = Input.get_axis("steer_right", "steer_left")
    handbrake = Input.is_action_pressed("handbrake")

func _drive(delta: float) -> void:
    var forward := -global_transform.basis.z
    var right := global_transform.basis.x
    var forward_speed := velocity.dot(forward)
    var target_speed := MAX_SPEED if throttle >= 0.0 else REVERSE_SPEED
    if abs(throttle) > 0.01:
        velocity += forward * throttle * ACCELERATION * delta
    else:
        velocity = velocity.move_toward(Vector3.ZERO, 4.0 * delta)
    var lateral_speed := velocity.dot(right)
    var grip := HANDBRAKE_GRIP if handbrake else GRIP
    velocity -= right * lateral_speed * clamp(grip * delta, 0.0, 1.0)
    var speed_factor: float = clampf(abs(forward_speed) / 8.0, 0.0, 1.0)
    rotate_y(steering * STEER_RATE * speed_factor * delta * sign(forward_speed if abs(forward_speed) > 0.2 else 1.0))
    if velocity.length() > target_speed and throttle != 0.0:
        velocity = velocity.normalized() * target_speed
    velocity.y -= 22.0 * delta
    move_and_slide()

func apply_remote_state(pos: Vector3, rot: Vector3, vel: Vector3) -> void:
    if is_multiplayer_authority():
        return
    remote_target_position = pos
    remote_target_rotation = rot
    remote_target_velocity = vel
