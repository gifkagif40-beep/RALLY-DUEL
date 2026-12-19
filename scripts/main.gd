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
var selected_vehicle_id := 1
var track_points: Array[Vector3] = []
var menu_root: Control
var car_select: OptionButton
var invite_button: Button
var race_hud: PanelContainer
var room_code_label: Label
var race_timer_label: Label
var race_result_label: Label
var race_started := false
var race_finished := false
var race_elapsed := 0.0
var opponent_finish_time := -1.0
var pending_race_start := false
var pending_race_finish := false

func _ready() -> void:
    randomize()
    _setup_environment()
    _build_winter_track()
    _build_ui()
    _setup_input()
    http = HTTPRequest.new()
    add_child(http)
    http.request_completed.connect(_on_http_completed)
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _setup_input() -> void:
    _add_key("accelerate", KEY_W)
    _add_key("brake", KEY_S)
    _add_key("steer_left", KEY_A)
    _add_key("steer_right", KEY_D)
    _add_key("handbrake", KEY_SPACE)
    _add_key("reset_car", KEY_R)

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
    sky_mat.sky_top_color = Color(0.22, 0.34, 0.48)
    sky_mat.sky_horizon_color = Color(0.68, 0.78, 0.88)
    sky_mat.ground_bottom_color = Color(0.48, 0.57, 0.68)
    sky_mat.ground_horizon_color = Color(0.82, 0.88, 0.95)
    env.sky.sky_material = sky_mat
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.78, 0.85, 0.96)
    env.ambient_light_energy = 1.25
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.fog_enabled = true
    env.fog_light_color = Color(0.78, 0.85, 0.93)
    env.fog_density = 0.00055
    world.environment = env
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-42, -28, 0)
    sun.light_color = Color(0.86, 0.92, 1.0)
    sun.light_energy = 1.75
    sun.shadow_enabled = true
    add_child(sun)

func _build_winter_track(seed: int = -1) -> void:
    track_root = Node3D.new()
    track_root.name = "LongForestGravelStage"
    add_child(track_root)

    var ground := StaticBody3D.new()
    var ground_mesh := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(600, 3400)
    ground_mesh.mesh = plane
    ground_mesh.position.y = -0.55
    var forest_floor := StandardMaterial3D.new()
    forest_floor.albedo_color = Color(0.78, 0.85, 0.93)
    forest_floor.roughness = 1.0
    forest_floor.uv1_scale = Vector3(90, 90, 1)
    ground_mesh.material_override = forest_floor
    ground.add_child(ground_mesh)
    var ground_shape := CollisionShape3D.new()
    var ground_box := BoxShape3D.new()
    ground_box.size = Vector3(600, 1.0, 3400)
    ground_shape.shape = ground_box
    ground_shape.position.y = -0.55
    ground.add_child(ground_shape)
    track_root.add_child(ground)

    track_points = _track_points(seed)
    for i in range(track_points.size() - 1):
        var a: Vector3 = track_points[i]
        var b: Vector3 = track_points[i + 1]
        var center := (a + b) * 0.5
        var length := a.distance_to(b) + 0.35
        var direction := (b - a).normalized()
        var yaw := atan2(-direction.x, -direction.z)
        _add_track_segment(center, length, yaw)
        _add_snow_edge(center, length, yaw, -5.7)
        _add_snow_edge(center, length, yaw, 5.7)

    _scatter_pines(track_points, 760)
    _add_start_gate(track_points[0])
    _add_finish_gate(track_points[track_points.size() - 1])

func _track_points(seed: int = -1) -> Array[Vector3]:
    var result: Array[Vector3] = []
    var rng := RandomNumberGenerator.new()
    if seed == -1:
        rng.randomize()
    else:
        rng.seed = seed
    var phase_a := rng.randf_range(-0.55, 0.55)
    var phase_b := rng.randf_range(-PI, PI)
    var phase_c := rng.randf_range(-PI, PI)
    var amplitude_a := rng.randf_range(48.0, 68.0)
    var amplitude_b := rng.randf_range(14.0, 29.0)
    var amplitude_c := rng.randf_range(5.0, 12.0)
    var frequency_a := rng.randf_range(2.2, 3.5)
    var frequency_b := rng.randf_range(7.0, 10.5)
    var frequency_c := rng.randf_range(16.0, 22.0)
    for i in range(281):
        var t := float(i) / 280.0
        var z := 1400.0 - t * 2800.0
        var envelope := sin(PI * t)
        var x := (sin(t * PI * frequency_a + phase_a) * amplitude_a
            + sin(t * PI * frequency_b + phase_b) * amplitude_b
            + sin(t * PI * frequency_c + phase_c) * amplitude_c) * envelope
        result.append(Vector3(x, 0.0, z))
    return result

func _add_track_segment(center: Vector3, length: float, yaw: float) -> void:
    var road := StaticBody3D.new()
    road.position = center + Vector3(0, 0.02, 0)
    road.rotation.y = yaw

    var mesh := MeshInstance3D.new()
    var road_mesh := BoxMesh.new()
    road_mesh.size = Vector3(9.2, 0.18, length)
    mesh.mesh = road_mesh
    var dirt := StandardMaterial3D.new()
    dirt.albedo_color = Color(0.48, 0.55, 0.64)
    dirt.roughness = 1.0
    dirt.uv1_scale = Vector3(0.7, 0.7, 1)
    mesh.material_override = dirt
    road.add_child(mesh)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(9.2, 0.22, length)
    collision.shape = shape
    road.add_child(collision)

    for side in [-1.0, 1.0]:
        var rut := MeshInstance3D.new()
        var rut_mesh := BoxMesh.new()
        rut_mesh.size = Vector3(0.48, 0.014, length * 0.9)
        rut.mesh = rut_mesh
        rut.position = Vector3(side * 1.35, 0.101, 0)
        var rut_material := StandardMaterial3D.new()
        rut_material.albedo_color = Color(0.25, 0.31, 0.39)
        rut_material.roughness = 1.0
        rut.material_override = rut_material
        road.add_child(rut)
    track_root.add_child(road)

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
        var z := randf_range(-1450, 1450)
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
    menu_root = Control.new()
    menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(menu_root)

    var background := ColorRect.new()
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    background.color = Color(0.025, 0.035, 0.03, 0.94)
    menu_root.add_child(background)

    lobby_panel = PanelContainer.new()
    lobby_panel.set_anchors_preset(Control.PRESET_CENTER)
    lobby_panel.offset_left = -320
    lobby_panel.offset_top = -285
    lobby_panel.offset_right = 320
    lobby_panel.offset_bottom = 285
    lobby_panel.custom_minimum_size = Vector2(640, 570)
    menu_root.add_child(lobby_panel)

    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 13)
    lobby_panel.add_child(vbox)

    var title := Label.new()
    title.text = "RALLY DUEL"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 42)
    title.add_theme_color_override("font_color", Color(0.93, 0.96, 0.88))
    vbox.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "WINTER RALLY  /  TWO-PLAYER TIME TRIAL"
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_font_size_override("font_size", 15)
    subtitle.add_theme_color_override("font_color", Color(0.67, 0.76, 0.65))
    vbox.add_child(subtitle)

    var select_label := Label.new()
    select_label.text = "CHOOSE YOUR CAR"
    select_label.add_theme_font_size_override("font_size", 17)
    vbox.add_child(select_label)

    car_select = OptionButton.new()
    car_select.custom_minimum_size.y = 46
    car_select.add_item("SUBARU IMPREZA WRX STI GC8", 1)
    car_select.add_item("MITSUBISHI LANCER EVOLUTION VI WRC", 2)
    car_select.select(0)
    car_select.item_selected.connect(_on_vehicle_selected)
    vbox.add_child(car_select)

    var solo_button := Button.new()
    solo_button.text = "START SOLO RACE"
    solo_button.custom_minimum_size.y = 52
    solo_button.pressed.connect(_start_solo)
    vbox.add_child(solo_button)

    var divider_label := Label.new()
    divider_label.text = "— INVITE A FRIEND —"
    divider_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    divider_label.add_theme_color_override("font_color", Color(0.72, 0.78, 0.68))
    vbox.add_child(divider_label)

    var host_button := Button.new()
    host_button.text = "CREATE PRIVATE ROOM"
    host_button.custom_minimum_size.y = 46
    host_button.pressed.connect(_create_room)
    vbox.add_child(host_button)

    code_input = LineEdit.new()
    code_input.placeholder_text = "ENTER FRIEND'S 6-CHARACTER CODE"
    code_input.max_length = 6
    code_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
    vbox.add_child(code_input)

    var join_button := Button.new()
    join_button.text = "JOIN FRIEND'S ROOM"
    join_button.custom_minimum_size.y = 46
    join_button.pressed.connect(_join_room)
    vbox.add_child(join_button)

    invite_button = Button.new()
    invite_button.text = "COPY INVITE CODE"
    invite_button.custom_minimum_size.y = 40
    invite_button.disabled = true
    invite_button.pressed.connect(_copy_invite_code)
    vbox.add_child(invite_button)

    status_label = Label.new()
    status_label.text = "WASD — DRIVE   •   MOUSE — CAMERA   •   SPACE — HANDBRAKE"
    status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    status_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.75))
    vbox.add_child(status_label)
    _build_race_hud()

func _build_race_hud() -> void:
    race_hud = PanelContainer.new()
    race_hud.set_anchors_preset(Control.PRESET_TOP_LEFT)
    race_hud.offset_left = 22
    race_hud.offset_top = 22
    race_hud.offset_right = 350
    race_hud.offset_bottom = 190
    race_hud.visible = false
    menu_root.add_child(race_hud)
    var panel := VBoxContainer.new()
    panel.add_theme_constant_override("separation", 7)
    race_hud.add_child(panel)
    room_code_label = Label.new()
    room_code_label.text = "ROOM: ------"
    room_code_label.add_theme_font_size_override("font_size", 22)
    panel.add_child(room_code_label)
    var copy_button := Button.new()
    copy_button.text = "COPY ROOM CODE"
    copy_button.custom_minimum_size.y = 34
    copy_button.pressed.connect(_copy_invite_code)
    panel.add_child(copy_button)
    race_timer_label = Label.new()
    race_timer_label.text = "WAITING FOR OPPONENT"
    race_timer_label.add_theme_font_size_override("font_size", 20)
    panel.add_child(race_timer_label)
    race_result_label = Label.new()
    race_result_label.text = "TIME TRIAL DUEL"
    race_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    panel.add_child(race_result_label)
    var reset_button := Button.new()
    reset_button.text = "RETURN TO TRACK  [R]"
    reset_button.custom_minimum_size.y = 36
    reset_button.pressed.connect(_return_to_track)
    panel.add_child(reset_button)

func _format_race_time(seconds: float) -> String:
    var total_ms := int(round(seconds * 1000.0))
    var minutes := total_ms / 60000
    var secs := (total_ms / 1000) % 60
    var millis := total_ms % 1000
    return "%02d:%02d.%03d" % [minutes, secs, millis]

func _return_to_track() -> void:
    if local_car == null or track_points.is_empty():
        return
    var nearest_index := 0
    var nearest_distance := INF
    for i in range(track_points.size()):
        var distance := Vector2(local_car.global_position.x - track_points[i].x, local_car.global_position.z - track_points[i].z).length_squared()
        if distance < nearest_distance:
            nearest_distance = distance
            nearest_index = i
    var next_index := mini(nearest_index + 1, track_points.size() - 1)
    var direction := (track_points[next_index] - track_points[nearest_index]).normalized()
    var yaw := atan2(-direction.x, -direction.z)
    var right := Vector3(cos(yaw), 0.0, -sin(yaw))
    var offset := -1.8 if local_driver_id == 1 else 1.8
    local_car.global_position = track_points[nearest_index] + right * offset + Vector3(0.0, 1.3, 0.0)
    local_car.global_rotation = Vector3(0.0, yaw, 0.0)
    local_car.velocity = Vector3.ZERO

func _on_vehicle_selected(index: int) -> void:
    selected_vehicle_id = car_select.get_item_id(index)

func _start_solo() -> void:
    if local_car != null:
        return
    local_driver_id = 1
    remote_driver_id = 2
    _spawn_player(local_driver_id, selected_vehicle_id)
    lobby_panel.visible = false
    race_hud.visible = true
    room_code_label.text = "SOLO PRACTICE"
    race_timer_label.text = "FREE DRIVE"
    race_result_label.text = "R — RETURN TO TRACK"
    status_label.text = "SOLO PRACTICE  •  WASD DRIVE  •  MOUSE LOOK"

func _copy_invite_code() -> void:
    if code_input.text.length() == 6:
        DisplayServer.clipboard_set("RALLY DUEL room code: " + code_input.text)
        status_label.text = "Invite code copied. Send it to your friend!"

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
    if response_code < 200 or response_code >= 300 or typeof(parsed) != TYPE_DICTIONARY or not parsed.get("ok", false):
        status_label.text = parsed.get("error", "Room request failed.") if typeof(parsed) == TYPE_DICTIONARY else "Invalid server response."
        return
    code_input.text = str(parsed.get("code", ""))
    _rebuild_track_for_room(code_input.text.hash())
    invite_button.disabled = request_action != "create"
    if request_action == "create":
        DisplayServer.clipboard_set("RALLY DUEL room code: " + code_input.text)
        status_label.text = "Invite code copied: " + code_input.text + " • Send it to your friend."
    else:
        status_label.text = "Joining room " + code_input.text + "..."
    _connect_room(str(parsed.get("websocket", "")))

func _rebuild_track_for_room(seed: int) -> void:
    if track_root != null:
        remove_child(track_root)
        track_root.queue_free()
    _build_winter_track(seed)

func _connect_room(url: String) -> void:
    socket = WebSocketPeer.new()
    var error := socket.connect_to_url(url)
    if error != OK:
        status_label.text = "Could not open multiplayer connection."
        return
    socket_active = true

func _process(delta: float) -> void:
    if local_car != null and Input.is_action_just_pressed("reset_car"):
        _return_to_track()
    if race_started and not race_finished:
        race_elapsed += delta
        race_timer_label.text = _format_race_time(race_elapsed)
        if local_car != null and local_car.global_position.distance_to(track_points[track_points.size() - 1]) < 12.0:
            race_finished = true
            pending_race_finish = true
            race_result_label.text = "FINISHED — WAITING FOR OPPONENT"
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
                    "velocity": [local_car.velocity.x, local_car.velocity.y, local_car.velocity.z],
                    "vehicle": local_car.vehicle_id
                }
                if pending_race_start:
                    state_packet["race_event"] = "start"
                    pending_race_start = false
                elif pending_race_finish:
                    state_packet["race_event"] = "finish"
                    state_packet["time"] = race_elapsed
                    pending_race_finish = false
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
        _spawn_player(local_driver_id, selected_vehicle_id)
        _spawn_player(remote_driver_id, 2 if selected_vehicle_id == 1 else 1)
        lobby_panel.visible = false
        race_hud.visible = true
        room_code_label.text = "ROOM: " + code_input.text
        race_timer_label.text = "WAITING FOR OPPONENT"
        race_result_label.text = "TIME TRIAL DUEL • R TO RESET"
        race_started = false
        race_finished = false
        race_elapsed = 0.0
        opponent_finish_time = -1.0
        socket.send_text(JSON.stringify({"type": "ready"}))
        status_label.text = "ROOM " + code_input.text + " • You are DRIVER " + str(local_driver_id) + " • Waiting for friend"
    elif kind == "player_joined":
        status_label.text = "Friend connected • Time trial ready!"
        _spawn_player(remote_driver_id)
        socket.send_text(JSON.stringify({"type": "ready"}))
    elif kind == "ready":
        if local_driver_id == 1 and not race_started:
            race_started = true
            race_elapsed = 0.0
            pending_race_start = true
            race_timer_label.text = "00:00.000"
            race_result_label.text = "GO! REACH THE FINISH"
    elif kind == "player_left":
        status_label.text = "Friend disconnected."
    elif kind == "state":
        var race_event := str(packet.get("race_event", ""))
        if race_event == "start" and not race_started:
            race_started = true
            race_elapsed = 0.0
            race_timer_label.text = "00:00.000"
            race_result_label.text = "GO! REACH THE FINISH"
        elif race_event == "finish":
            opponent_finish_time = float(packet.get("time", 0.0))
            var opponent_text := _format_race_time(opponent_finish_time)
            if race_finished:
                race_result_label.text = "YOU: " + _format_race_time(race_elapsed) + "  •  OPPONENT: " + opponent_text
            else:
                race_result_label.text = "OPPONENT FINISHED: " + opponent_text
        var p: Array = packet.get("position", [0, 1, 0])
        var r: Array = packet.get("rotation", [0, 0, 0])
        var v: Array = packet.get("velocity", [0, 0, 0])
        if not cars.has(remote_driver_id):
            _spawn_player(remote_driver_id)
        var remote_vehicle := int(packet.get("vehicle", 2 if remote_driver_id == 2 else 1))
        var remote: RallyCar = cars[remote_driver_id]
        if remote.vehicle_id != remote_vehicle:
            remote.queue_free()
            cars.erase(remote_driver_id)
            _spawn_player(remote_driver_id, remote_vehicle)
            remote = cars[remote_driver_id]
        remote.apply_remote_state(Vector3(p[0], p[1], p[2]), Vector3(r[0], r[1], r[2]), Vector3(v[0], v[1], v[2]))

func _spawn_player(id: int, chosen_vehicle_id: int = -1) -> void:
    if cars.has(id):
        return
    var car := CAR_SCRIPT.new() as RallyCar
    car.name = "Driver_%d" % id
    car.player_id = id
    car.vehicle_id = chosen_vehicle_id if chosen_vehicle_id > 0 else (1 if id == 1 else 2)
    car.paint = Color(0.035, 0.22, 0.9) if car.vehicle_id == 1 else Color(0.88, 0.045, 0.025)

    var direction := (track_points[1] - track_points[0]).normalized()
    var yaw := atan2(-direction.x, -direction.z)
    var right := Vector3(cos(yaw), 0, -sin(yaw))
    var lateral_offset := -1.8 if id == 1 else 1.8
    car.position = track_points[0] + right * lateral_offset + Vector3(0, 1.25, 0)
    car.rotation.y = yaw
    car.set_multiplayer_authority(multiplayer.get_unique_id() if id == local_driver_id else 999999)
    add_child(car)
    cars[id] = car
    if id == local_driver_id:
        local_car = car
        car.camera.current = true
    else:
        car.camera.current = false
