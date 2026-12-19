extends Node3D

const CAR_SCRIPT = preload("res://scripts/car.gd")
const PORT := 24567
const MAX_PLAYERS := 2

var cars: Dictionary = {}
var local_car: RallyCar
var status_label: Label
var ip_input: LineEdit
var lobby_panel: PanelContainer
var track_root: Node3D

func _ready() -> void:
    _setup_environment()
    _build_track()
    _build_ui()
    _setup_input()
    _spawn_player(1)

func _setup_input() -> void:
    _add_key("accelerate", KEY_W)
    _add_key(" brake", KEY_S)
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
    env.sky.sky_material = ProceduralSkyMaterial.new()
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(0.55, 0.62, 0.72)
    env.ambient_light_energy = 0.65
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    world.environment = env
    add_child(world)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -32, 0)
    sun.light_energy = 1.15
    sun.shadow_enabled = true
    add_child(sun)

func _build_track() -> void:
    track_root = Node3D.new()
    track_root.name = "ForestRallyStage"
    add_child(track_root)
    var ground := StaticBody3D.new()
    var ground_mesh := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(260, 260)
    ground_mesh.mesh = plane
    var grass := StandardMaterial3D.new()
    grass.albedo_color = Color(0.105, 0.19, 0.11)
    grass.roughness = 1.0
    ground_mesh.material_override = grass
    ground.add_child(ground_mesh)
    var ground_shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(260, 0.5, 260)
    ground_shape.shape = box
    ground_shape.position.y = -0.3
    ground.add_child(ground_shape)
    track_root.add_child(ground)

    var points := _track_points()
    for i in range(points.size() - 1):
        var a: Vector3 = points[i]
        var b: Vector3 = points[i + 1]
        var center := (a + b) * 0.5
        var length := a.distance_to(b)
        var road := StaticBody3D.new()
        road.position = center + Vector3(0, 0.08, 0)
        road.rotation.y = atan2(-(b.x - a.x), -(b.z - a.z))
        var mesh := MeshInstance3D.new()
        var road_mesh := BoxMesh.new()
        road_mesh.size = Vector3(11.0, 0.18, length + 1.0)
        mesh.mesh = road_mesh
        var asphalt := StandardMaterial3D.new()
        asphalt.albedo_color = Color(0.16, 0.17, 0.18)
        asphalt.roughness = 0.92
        mesh.material_override = asphalt
        road.add_child(mesh)
        var collision := CollisionShape3D.new()
        var road_shape := BoxShape3D.new()
        road_shape.size = Vector3(11.0, 0.2, length + 1.0)
        collision.shape = road_shape
        road.add_child(collision)
        track_root.add_child(road)
        _add_road_edge(center, length, road.rotation.y, -5.7)
        _add_road_edge(center, length, road.rotation.y, 5.7)

    for i in range(75):
        var tree := MeshInstance3D.new()
        var trunk := CylinderMesh.new()
        trunk.top_radius = 0.22
        trunk.bottom_radius = 0.34
        trunk.height = 2.5
        tree.mesh = trunk
        var x := randf_range(-100, 100)
        var z := randf_range(-115, 115)
        if _near_road(Vector3(x, 0, z), points):
            continue
        tree.position = Vector3(x, 1.25, z)
        var wood := StandardMaterial3D.new()
        wood.albedo_color = Color(0.19, 0.11, 0.065)
        tree.material_override = wood
        track_root.add_child(tree)
        var crown := MeshInstance3D.new()
        var cone := SphereMesh.new()
        cone.radius = 1.8
        cone.height = 4.2
        crown.mesh = cone
        crown.position = tree.position + Vector3(0, 2.5, 0)
        var green := StandardMaterial3D.new()
        green.albedo_color = Color(0.055, randf_range(0.16, 0.24), 0.09)
        crown.material_override = green
        track_root.add_child(crown)

func _track_points() -> Array[Vector3]:
    var result: Array[Vector3] = []
    for i in range(41):
        var t := float(i) / 40.0
        var z := 105.0 - t * 210.0
        var x := sin(t * PI * 3.0) * 18.0 + sin(t * PI * 6.0) * 5.0
        result.append(Vector3(x, 0, z))
    return result

func _near_road(p: Vector3, points: Array[Vector3]) -> bool:
    for point in points:
        if Vector2(p.x - point.x, p.z - point.z).length() < 12.0:
            return true
    return false

func _add_road_edge(center: Vector3, length: float, yaw: float, offset: float) -> void:
    var barrier := StaticBody3D.new()
    barrier.position = center + Vector3(sin(yaw) * offset, 0.55, cos(yaw) * offset)
    barrier.rotation.y = yaw
    var mesh := MeshInstance3D.new()
    var shape_mesh := BoxMesh.new()
    shape_mesh.size = Vector3(0.22, 0.9, length + 0.8)
    mesh.mesh = shape_mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.52, 0.55, 0.56)
    mesh.material_override = mat
    barrier.add_child(mesh)
    var collision := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = shape_mesh.size
    collision.shape = box
    barrier.add_child(collision)
    track_root.add_child(barrier)

func _build_ui() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var root := Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    layer.add_child(root)

    var title := Label.new()
    title.text = "RALLY DUEL"
    title.position = Vector2(34, 24)
    title.add_theme_font_size_override("font_size", 32)
    title.add_theme_color_override("font_color", Color(0.92, 0.95, 1))
    root.add_child(title)

    var help := Label.new()
    help.text = "WASD — drive    SPACE — handbrake    C — camera    Mouse — look"
    help.position = Vector2(36, 68)
    help.add_theme_font_size_override("font_size", 16)
    help.add_theme_color_override("font_color", Color(0.78, 0.83, 0.9))
    root.add_child(help)

    lobby_panel = PanelContainer.new()
    lobby_panel.position = Vector2(34, 120)
    lobby_panel.custom_minimum_size = Vector2(310, 210)
    root.add_child(lobby_panel)
    var vbox := VBoxContainer.new()
    vbox.add_theme_constant_override("separation", 10)
    lobby_panel.add_child(vbox)

    var lobby_title := Label.new()
    lobby_title.text = "ONLINE • 2 PLAYERS"
    lobby_title.add_theme_font_size_override("font_size", 18)
    vbox.add_child(lobby_title)

    ip_input = LineEdit.new()
    ip_input.placeholder_text = "Host IP address"
    ip_input.text = "127.0.0.1"
    vbox.add_child(ip_input)

    var host_button := Button.new()
    host_button.text = "CREATE ROOM"
    host_button.custom_minimum_size.y = 42
    host_button.pressed.connect(_host_game)
    vbox.add_child(host_button)

    var join_button := Button.new()
    join_button.text = "JOIN ROOM"
    join_button.custom_minimum_size.y = 42
    join_button.pressed.connect(_join_game)
    vbox.add_child(join_button)

    status_label = Label.new()
    status_label.text = "Offline practice • Forest stage"
    status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    vbox.add_child(status_label)

func _spawn_player(id: int) -> void:
    if cars.has(id):
        return
    var car := CAR_SCRIPT.new() as RallyCar
    car.name = "Driver_%d" % id
    car.player_id = id
    car.paint = Color(0.05, 0.2, 0.95) if id == 1 else Color(0.85, 0.045, 0.035)
    car.position = Vector3(-2.0 if id == 1 else 2.0, 1.2, 95.0)
    car.set_multiplayer_authority(id)
    add_child(car)
    cars[id] = car
    if id == multiplayer.get_unique_id():
        local_car = car

func _host_game() -> void:
    var peer := ENetMultiplayerPeer.new()
    var error := peer.create_server(PORT, MAX_PLAYERS)
    if error != OK:
        status_label.text = "Could not create room (error %d)." % error
        return
    multiplayer.multiplayer_peer = peer
    multiplayer.peer_connected.connect(_on_peer_connected)
    multiplayer.peer_disconnected.connect(_on_peer_disconnected)
    _spawn_player(1)
    status_label.text = "Room created. Share your public IP; port %d/UDP must be open." % PORT

func _join_game() -> void:
    var address := ip_input.text.strip_edges()
    if address.is_empty():
        status_label.text = "Enter the host IP address."
        return
    var peer := ENetMultiplayerPeer.new()
    var error := peer.create_client(address, PORT)
    if error != OK:
        status_label.text = "Could not connect (error %d)." % error
        return
    multiplayer.multiplayer_peer = peer
    multiplayer.connected_to_server.connect(_on_connected)
    multiplayer.connection_failed.connect(_on_connection_failed)
    status_label.text = "Connecting to %s..." % address

func _on_connected() -> void:
    status_label.text = "Connected. Waiting for the other driver..."
    request_spawn.rpc_id(1, multiplayer.get_unique_id())

func _on_connection_failed() -> void:
    status_label.text = "Connection failed. Check IP and UDP port %d." % PORT

func _on_peer_connected(id: int) -> void:
    spawn_player.rpc(id)
    spawn_player.rpc_id(id, 1)

func _on_peer_disconnected(id: int) -> void:
    if cars.has(id):
        cars[id].queue_free()
        cars.erase(id)
    status_label.text = "Driver disconnected."

@rpc("any_peer", "reliable")
func request_spawn(id: int) -> void:
    if not multiplayer.is_server():
        return
    spawn_player.rpc(id)

@rpc("authority", "call_local", "reliable")
func spawn_player(id: int) -> void:
    _spawn_player(id)
    status_label.text = "Online race • %d / %d drivers" % [cars.size(), MAX_PLAYERS]
