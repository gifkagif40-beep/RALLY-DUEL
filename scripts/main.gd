extends Node3D

const CAR_SCRIPT = preload("res://scripts/car.gd")
const SERVER_URL := "https://rally-duel.gifkagif40.workers.dev"
const MAX_PLAYERS := 2

var cars: Dictionary = {}
var local_car: RallyCar
var local_driver_id := 1
var remote_driver_id := 2
var status_label: Label
var code_input: LineEdit
var lobby_panel: PanelContainer
var track_root: Node3D
var http: HTTPRequest
var socket := WebSocketPeer.new()
var socket_active := false
var send_timer := 0.0
var request_action := ""

func _ready() -> void:
    randomize()
    _setup_environment()
    _build_winter_track()
    _build_ui()
    _setup_input()
    http = HTTPRequest.new()
    add_child(http)
    http.request_completed.connect(_on_http_completed)
    _spawn_player(1)

func _setup_input() -> void:
    _add_key("accelerate", KEY_W)
    _add_key("brake", KEY_S)
    _add_key("steer_left", KEY_A)
    _add_key("steer_right", KEY_D)
    _add_key("handbrake", KEY_SPACE)

func _add_key(action: String, key: Key) -> void:
    if not InputMap.has_action(action):
        InputMap.add_action(action)
    var event := InputEventKey.new()
    event.physical_keycode = key
    InputMap.action_add_event(action, event)

func _setup_environment() -> void:
    var world := WorldEnvironment.new()
    var env := Environment.new()
    env.background_mode = Environment.BG_SKY
    env.sky = Sky.new()
    var sky_mat := ProceduralSkyMaterial.new()
    sky_mat.sky_top_color = Color(0.13, 0.2, 0.32)
    sky_mat.sky_horizon_color = Color(0.66, 0.76, 0.88)
    sky_mat.ground_bottom_color = Color(0.42, 0.49, 0.58)
    sky_mat.ground_horizon_color = Color(0.75, 0.82, 0.9)
    env.sky.sky_material = sky_mat
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.63, 0.72, 0.86)
    env.ambient_light_energy = 0.85
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.fog_enabled = true
    env.fog_light_color = Color(0.72, 0.8, 0.9)
    env.fog_density = 0.0018
    world.environment = env
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-42, -28, 0)
    sun.light_energy = 1.35
    sun.shadow_enabled = true
    add_child(sun)

func _build_winter_track() -> void:
    track_root = Node3D.new()
    track_root.name = "WinterForestRally"
    add_child(track_root)

    var ground := StaticBody3D.new()
    var ground_mesh := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(320, 320)
    ground_mesh.mesh = plane
    var snow := StandardMaterial3D.new()
    snow.albedo_color = Color(0.78, 0.85, 0.92)
    snow.roughness = 0.96
    snow.uv1_scale = Vector3(24, 24, 1)
    ground_mesh.material_override = snow
    ground.add_child(ground_mesh)
    var ground_shape := CollisionShape3D.new()
    var ground_box := BoxShape3D.new()
    ground_box.size = Vector3(320, 0.6, 320)
    ground_shape.shape = ground_box
    ground_shape.position.y = -0.35
    ground.add_child(ground_shape)
    track_root.add_child(ground)

    var points := _track_points()
    for i in range(points.size() - 1):
        var a: Vector3 = points[i]
        var b: Vector3 = points[i + 1]
        var center := (a + b) * 0.5
        var length := a.distance_to(b) + 1.0
        var yaw := atan2(-(b.x - a.x), -(b.z - a.z))
        _add_track_segment(center, length, yaw)
        _add_snow_edge(center, length, yaw, -6.5)
        _add_snow_edge(center, length, yaw, 6.5)
        if i % 2 == 0:
            _add_rally_marker(center, yaw)

    _scatter_pines(points, 125)
    _add_start_gate(points[points.size() - 1])
    _add_finish_gate(points[0])

func _track_points() -> Array[Vector3]:
    var result: Array[Vector3] = []
    for i in range(81):
        var t := float(i) / 80.0
        var z := 128.0 - t * 256.0
        var x := sin(t * PI * 2.8) * 25.0 + sin(t * PI * 6.0) * 7.0 + sin(t * PI * 11.0) * 2.2
        result.append(Vector3(x, 0.0, z))
    return result

func _add_track_segment(center: Vector3, length: float, yaw: float) -> void:
    var road := StaticBody3D.new()
    road.position = center + Vector3(0, 0.06, 0)
    road.rotation.y = yaw
    var mesh := MeshInstance3D.new()
    var road_mesh := BoxMesh.new()
    road_mesh.size = Vector3(11.5, 0.16, length)
    mesh.mesh = road_mesh
    var asphalt := StandardMaterial3D.new()
    asphalt.albedo_color = Color(0.31, 0.38, 0.45)
    asphalt.roughness = 0.88
    asphalt.metallic = 0.02
    mesh.material_override = asphalt
    road.add_child(mesh)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(11.5, 0.22, length)
    collision.shape = shape
    road.add_child(collision)
    track_root.add_child(road)

    for side in [-1.0, 1.0]:
        var track := MeshInstance3D.new()
        var track_mesh := BoxMesh.new()
        track_mesh.size = Vector3(0.58, 0.012, length * 0.88)
        track.mesh = track_mesh
        track.position = Vector3(side * 1.55, 0.095, 0)
        var tire_snow := StandardMaterial3D.new()
        tire_snow.albedo_color = Color(0.22, 0.29, 0.36)
        tire_snow.roughness = 1.0
        track.material_override = tire_snow
        road.add_child(track)

func _add_snow_edge(center: Vector3, length: float, yaw: float, offset: float) -> void:
    var bank := StaticBody3D.new()
    bank.position = center + Vector3(cos(yaw) * offset, 0.48, -sin(yaw) * offset)
    bank.rotation.y = yaw
    var mesh := MeshInstance3D.new()
    var mound := BoxMesh.new()
    mound.size = Vector3(1.7, 0.95, length + 0.5)
    mesh.mesh = mound
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.88, 0.93, 0.98)
    mat.roughness = 1.0
    mesh.material_override = mat
    bank.add_child(mesh)
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = mound.size
    collision.shape = shape
    bank.add_child(collision)
    track_root.add_child(bank)

func _scatter_pines(points: Array[Vector3], count: int) -> void:
    var wood := _mat(Color(0.2, 0.15, 0.12), 0.95)
    var pine_a := _mat(Color(0.035, 0.12, 0.14), 0.95)
    var pine_b := _mat(Color(0.055, 0.18, 0.2), 0.95)
    var snow_mat := _mat(Color(0.88, 0.94, 1.0), 0.9)
    for i in range(count):
        var x := randf_range(-135, 135)
        var z := randf_range(-145, 145)
        var pos := Vector3(x, 0, z)
        if _near_road(pos, points, 14.0):
            continue
        var trunk := MeshInstance3D.new()
        var trunk_mesh := CylinderMesh.new()
        trunk_mesh.top_radius = 0.18
        trunk_mesh.bottom_radius = 0.3
        trunk_mesh.height = randf_range(3.0, 5.0)
        trunk.mesh = trunk_mesh
        trunk.position = Vector3(x, trunk_mesh.height * 0.5, z)
        trunk.material_override = wood
        track_root.add_child(trunk)
        var h := randf_range(5.5, 8.5)
        for tier in range(3):
            var crown := MeshInstance3D.new()
            var cone := CylinderMesh.new()
            cone.top_radius = 0.0
            cone.bottom_radius = 2.3 - tier * 0.42
            cone.height = h * 0.56
            crown.mesh = cone
            crown.position = Vector3(x, trunk_mesh.height + tier * h * 0.23 + h * 0.18, z)
            crown.material_override = pine_a if tier % 2 == 0 else pine_b
            track_root.add_child(crown)
            var cap := MeshInstance3D.new()
            var snow_cone := CylinderMesh.new()
            snow_cone.top_radius = 0.0
            snow_cone.bottom_radius = 1.45 - tier * 0.25
            snow_cone.height = h * 0.24
            cap.mesh = snow_cone
            cap.position = crown.position + Vector3(0, h * 0.12, 0)
            cap.material_override = snow_mat
            track_root.add_child(cap)

func _near_road(p: Vector3, points: Array[Vector3], radius: float) -> bool:
    for point in points:
        if Vector2(p.x - point.x, p.z - point.z).length() < radius:
            return true
    return false

func _add_rally_marker(center: Vector3, yaw: float) -> void:
    var post := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = Vector3(0.16, 1.2, 0.16)
    post.mesh = mesh
    post.position = center + Vector3(cos(yaw) * 6.2, 0.6, -sin(yaw) * 6.2)
    post.material_override = _mat(Color(0.92, 0.22, 0.12), 0.55)
    track_root.add_child(post)

func _add_start_gate(pos: Vector3) -> void:
    _add_gate(pos, "START", Color(0.08, 0.42, 0.72))

func _add_finish_gate(pos: Vector3) -> void:
    _add_gate(pos, "FINISH", Color(0.82, 0.16, 0.12))

func _add_gate(pos: Vector3, label_text: String, color: Color) -> void:
    var gate := Node3D.new()
    gate.position = pos + Vector3(0, 0.1, 0)
    var left := MeshInstance3D.new()
    var post := BoxMesh.new()
    post.size = Vector3(0.35, 4.0, 0.35)
    left.mesh = post
    left.position = Vector3(-5.4, 2, 0)
    left.material_override = _mat(color, 0.5)
    gate.add_child(left)
    var right := MeshInstance3D.new()
    right.mesh = post
    right.position = Vector3(5.4, 2, 0)
    right.material_override = _mat(color, 0.5)
    gate.add_child(right)
    var top := MeshInstance3D.new()
    var beam := BoxMesh.new()
    beam.size = Vector3(11.2, 0.35, 0.35)
    top.mesh = beam
    top.position = Vector3(0, 4, 0)
    top.material_override = _mat(color, 0.5)
    gate.add_child(top)
    var label := Label3D.new()
    label.text = label_text
    label.position = Vector3(0, 4.6, 0)
    label.font_size = 64
    label.modulate = Color(1, 1, 1)
    gate.add_child(label)
    track_root.add_child(gate)

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    return material

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(root)

    var title := Label.new()
    title.text = "RALLY DUEL  /  WINTER STAGE"
    title.position = Vector2(34, 24)
    title.add_theme_font_size_override("font_size", 30)
    title.add_theme_color_override("font_color", Color(0.93, 0.97, 1))
    root.add_child(title)

    var help := Label.new()
    help.text = "WASD — DRIVE     SPACE — HANDBRAKE     C — CAMERA     MOUSE — LOOK"
    help.position = Vector2(36, 68)
    help.add_theme_font_size_override("font_size", 14)
    help.add_theme_color_override("font_color", Color(0.78, 0.87, 0.96))
    root.add_child(help)

    lobby_panel = PanelContainer.new()
    lobby_panel.position = Vector2(34, 120)
    lobby_panel.custom_minimum_size = Vector2(320, 235)
    root.add_child(lobby_panel)
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 10)
    lobby_panel.add_child(vbox)

    var lobby_title := Label.new()
    lobby_title.text = "ONLINE RACE  •  2 DRIVERS"
    lobby_title.add_theme_font_size_override("font_size", 17)
    vbox.add_child(lobby_title)

    code_input = LineEdit.new()
    code_input.placeholder_text = "ROOM CODE"
    code_input.max_length = 6
    vbox.add_child(code_input)

    var host_button := Button.new()
    host_button.text = "CREATE ROOM"
    host_button.custom_minimum_size.y = 42
    host_button.pressed.connect(_create_room)
    vbox.add_child(host_button)

    var join_button := Button.new()
    join_button.text = "JOIN WITH CODE"
    join_button.custom_minimum_size.y = 42
    join_button.pressed.connect(_join_room)
    vbox.add_child(join_button)

    status_label = Label.new()
    status_label.text = "Winter practice • Cloud room service ready"
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    vbox.add_child(status_label)

func _create_room() -> void:
    if http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
        return
    request_action = "create"
    status_label.text = "Creating private room..."
    var error := http.request(SERVER_URL + "/api/rooms/create", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, "{}")
    if error != OK:
        status_label.text = "Could not contact the room server."

func _join_room() -> void:
    if http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
        return
    var code := code_input.text.strip_edges().to_upper()
    if code.length() != 6:
        status_label.text = "Enter the 6-character room code."
        return
    request_action = "join"
    status_label.text = "Joining room " + code + "..."
    var body := JSON.stringify({"code": code})
    var error := http.request(SERVER_URL + "/api/rooms/join", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, body)
    if error != OK:
        status_label.text = "Could not contact the room server."

func _on_http_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
    if result != HTTPRequest.RESULT_SUCCESS:
        status_label.text = "Network request failed."
        return
    var parsed = JSON.parse_string(body.get_string_from_utf8())
    if typeof(parsed) != TYPE_DICTIONARY or not parsed.get("ok", false):
        status_label.text = parsed.get("error", "Room request failed.") if typeof(parsed) == TYPE_DICTIONARY else "Invalid server response."
        return
    code_input.text = str(parsed.get("code", ""))
    status_label.text = "Room code: " + code_input.text + " • Connecting..."
    _connect_room(str(parsed.get("websocket", "")))

func _connect_room(url: String) -> void:
    socket = WebSocketPeer.new()
    var error := socket.connect_to_url(url)
    if error != OK:
        status_label.text = "Could not open multiplayer connection."
        return
    socket_active = true

func _process(delta: float) -> void:
    if socket_active:
        socket.poll()
        var state := socket.get_ready_state()
        if state == WebSocketPeer.STATE_OPEN:
            while socket.get_available_packet_count() > 0:
                var packet_text := socket.get_packet().get_string_from_utf8()
                var packet = JSON.parse_string(packet_text)
                if typeof(packet) == TYPE_DICTIONARY:
                    _handle_network_packet(packet)
            send_timer += delta
            if send_timer >= 0.05 and local_car != null:
                send_timer = 0.0
                var state_packet := {
                    "type": "state",
                    "position": [local_car.global_position.x, local_car.global_position.y, local_car.global_position.z],
                    "rotation": [local_car.global_rotation.x, local_car.global_rotation.y, local_car.global_rotation.z],
                    "velocity": [local_car.velocity.x, local_car.velocity.y, local_car.velocity.z]
                }
                socket.send_text(JSON.stringify(state_packet))
        elif state == WebSocketPeer.STATE_CLOSED:
            socket_active = false
            status_label.text = "Disconnected from online room."

func _handle_network_packet(packet: Dictionary) -> void:
    var kind := str(packet.get("type", ""))
    if kind == "welcome":
        for existing in cars.values():
            existing.queue_free()
        cars.clear()
        local_car = null
        local_driver_id = int(packet.get("player", 1))
        remote_driver_id = 2 if local_driver_id == 1 else 1
        _spawn_player(local_driver_id)
        _spawn_player(remote_driver_id)
        status_label.text = "ROOM " + code_input.text + " • You are DRIVER " + str(local_driver_id) + " • Waiting for friend"
    elif kind == "player_joined":
        status_label.text = "Friend connected • Race ready!"
        _spawn_player(remote_driver_id)
    elif kind == "player_left":
        status_label.text = "Friend disconnected."
    elif kind == "state":
        var p: Array = packet.get("position", [0, 1, 0])
        var r: Array = packet.get("rotation", [0, 0, 0])
        var v: Array = packet.get("velocity", [0, 0, 0])
        if not cars.has(remote_driver_id):
            _spawn_player(remote_driver_id)
        var remote: RallyCar = cars[remote_driver_id]
        remote.apply_remote_state(Vector3(p[0], p[1], p[2]), Vector3(r[0], r[1], r[2]), Vector3(v[0], v[1], v[2]))

func _spawn_player(id: int) -> void:
    if cars.has(id):
        return
    var car := CAR_SCRIPT.new() as RallyCar
    car.name = "Driver_%d" % id
    car.player_id = id
    car.paint = Color(0.035, 0.22, 0.9) if id == 1 else Color(0.88, 0.045, 0.025)
    car.position = Vector3(-2.0 if id == 1 else 2.0, 1.2, 116.0)
    car.set_multiplayer_authority(multiplayer.get_unique_id() if id == local_driver_id else 999999)
    add_child(car)
    cars[id] = car
    if id == local_driver_id:
        local_car = car
        car.camera.current = true
    else:
        car.camera.current = false
