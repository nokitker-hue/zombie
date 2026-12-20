extends Node3D

const MAX_HEALTH := 100.0
const MAX_AMMO := 36
const MAP_START := -90.0
const MAP_END := 300.0
const RADIO_POSITION := Vector3(244, 0, -27)

var player: CharacterBody3D
var camera: Camera3D
var hud: Label
var status: Label
var region_label: Label
var status_label: Label
var overlay_layer: CanvasLayer
var active_dialog: AcceptDialog
var zombies: Array[CharacterBody3D] = []
var loot: Array[Node3D] = []
var health := MAX_HEALTH
var inventory := {"scrap": 0, "wood": 0, "cloth": 0, "herbs": 0, "powder": 0, "medkits": 0, "ammo": 24}
var score := 0
var wave := 1
var wave_transition := false
var region := ""
var radio: Node3D
var mission_parts := {"battery": false, "fuse": false, "relay": false}
var mode := "menu"
var yaw := 0.0
var pitch := -0.06
var shot_cooldown := 0.0
var game_over := false
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 74821
	_setup_inputs()
	_build_world()
	_build_player()
	_build_hud()
	_spawn_loot()
	_spawn_wave()
	_show_menu()

func _setup_inputs() -> void:
	var keys := {"move_forward": KEY_W, "move_back": KEY_S, "move_left": KEY_A, "move_right": KEY_D, "interact": KEY_E, "craft_menu": KEY_C, "use_medkit": KEY_H, "craft_ammo_action": KEY_Q}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		var event := InputEventKey.new()
		event.physical_keycode = keys[action]
		var found := false
		for existing in InputMap.action_get_events(action):
			if existing is InputEventKey and existing.physical_keycode == event.physical_keycode:
				found = true
		if not found:
			InputMap.action_add_event(action, event)
	if not InputMap.has_action("shoot"):
		InputMap.add_action("shoot")
	var mouse_event := InputEventMouseButton.new()
	mouse_event.button_index = MOUSE_BUTTON_LEFT
	var has_mouse := false
	for existing in InputMap.action_get_events("shoot"):
		if existing is InputEventMouseButton and existing.button_index == MOUSE_BUTTON_LEFT:
			has_mouse = true
	if not has_mouse:
		InputMap.action_add_event("shoot", mouse_event)

func _build_world() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#11191b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#8d9a90")
	environment.ambient_light_energy = 0.5
	environment.fog_enabled = true
	environment.fog_light_color = Color("#394341")
	environment.fog_density = 0.014
	world.environment = environment
	add_child(world)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-48, -28, 0)
	moon.light_color = Color("#a5bac2")
	moon.light_energy = 0.65
	moon.shadow_enabled = true
	add_child(moon)
	_add_box(Vector3(0, -0.15, 0), Vector3(80, 0.3, 80), Color("#202628"))
	# Здания вокруг дороги, оставляющие открытый перекрёсток в центре.
	_add_box(Vector3(-17, 3.5, -20), Vector3(10, 7, 13), Color("#343b3b"))
	_add_box(Vector3(18, 4, -21), Vector3(12, 8, 11), Color("#3b4140"))
	_add_box(Vector3(-22, 3, 14), Vector3(9, 6, 14), Color("#2c3535"))
	_add_box(Vector3(23, 3.5, 16), Vector3(10, 7, 13), Color("#333c3a"))
	_add_box(Vector3(94, -0.04, 0), Vector3(250, 0.12, 12), Color("#3b3c38"))
	for x in range(-25, 210, 20):
		_add_box(Vector3(x, 0.04, 0), Vector3(3, 0.035, 0.16), Color("#a99d75"), false)
	_build_forest()
	_build_radio_site()
	_add_box(Vector3(-7, 0.75, -7), Vector3(6, 1.5, 2), Color("#66513f"))
	_add_box(Vector3(12, 0.75, 4), Vector3(5, 1.5, 2), Color("#765a3f"))
	for position in [Vector3(-11, 0, 5), Vector3(11, 0, 10), Vector3(4, 0, -15)]:
		_add_box(position + Vector3(0, 2.2, 0), Vector3(0.14, 4.4, 0.14), Color("#242a29"), false)
		var light := OmniLight3D.new()
		light.position = position + Vector3(0, 4.1, 0)
		light.light_color = Color("#e4a45c")
		light.light_energy = 1.4
		light.omni_range = 8.0
		add_child(light)

func _build_forest() -> void:
	_add_box(Vector3(175, -0.08, 0), Vector3(250, 0.16, 205), Color("#344237"), false)
	for xi in range(7, 28):
		for zi in range(-9, 10):
			var px := float(xi) * 10.0 + rng.randf_range(-2.5, 2.5)
			var pz := float(zi) * 10.0 + rng.randf_range(-2.5, 2.5)
			if absf(pz) < 10.0 or Vector2(px - 220.0, pz + 26.0).length() < 27.0:
				continue
			_add_tree(Vector3(px, 0, pz))
	for position in [Vector3(99, 0, 24), Vector3(132, 0, -36), Vector3(167, 0, 35), Vector3(196, 0, -43), Vector3(235, 0, 28)]:
		_add_log(position)
	for position in [Vector3(114, 0, -29), Vector3(151, 0, 38), Vector3(186, 0, 42), Vector3(253, 0, -41)]:
		_add_herb(position)

func _build_radio_site() -> void:
	_add_box(Vector3(211, 2.1, -27), Vector3(15, 4.2, 13), Color("#56594f"))
	radio = Node3D.new()
	radio.name = "EmergencyRadio"
	radio.position = RADIO_POSITION
	var radio_model := _load_model("res://assets/radio.glb")
	if radio_model:
		radio.add_child(radio_model.instantiate())
	else:
		_add_box_to(Vector3(0, 1, 0), Vector3(1.2, 2, 0.55), Color("#3c4843"), false, radio)
		_add_box_to(Vector3(0, 2.25, 0), Vector3(0.2, 2.2, 0.2), Color("#aa7448"), false, radio)
	add_child(radio)
	_add_sign(Vector3(240, 0, -44), "АВАРИЙНЫЙ ПЕРЕДАТЧИК", Color("#dab66e"))
	_add_light(Vector3(244, 3.8, -27), Color("#e0ac64"), 2.0, 14.0)

func _spawn_loot() -> void:
	_add_loot(Vector3(-39, 0.45, -20), "battery", Color("#93a7a0"))
	_add_loot(Vector3(27, 0.45, 35), "fuse", Color("#d1a35c"))
	_add_loot(Vector3(222, 0.45, -34), "relay", Color("#a5adb0"))
	for position in [Vector3(-28, 0.45, 8), Vector3(8, 0.45, -27), Vector3(45, 0.45, 25), Vector3(-52, 0.45, -5), Vector3(77, 0.45, -31), Vector3(126, 0.45, 34), Vector3(181, 0.45, -15), Vector3(237, 0.45, 39)]:
		_add_loot(position, "scrap", Color("#96724e"))
	for position in [Vector3(35, 0.45, -31), Vector3(101, 0.45, 38), Vector3(167, 0.45, -44), Vector3(211, 0.45, 43)]:
		_add_loot(position, "wood", Color("#75543b"))
	for position in [Vector3(-33, 0.45, 26), Vector3(17, 0.45, 25), Vector3(94, 0.45, -22), Vector3(154, 0.45, 13)]:
		_add_loot(position, "cloth", Color("#7c7471"))
	for position in [Vector3(114, 0.45, -29), Vector3(151, 0.45, 38), Vector3(186, 0.45, 42), Vector3(253, 0.45, -41)]:
		_add_loot(position, "herbs", Color("#739663"))
	for position in [Vector3(-17, 0.45, -34), Vector3(38, 0.45, -15), Vector3(208, 0.45, 28)]:
		_add_loot(position, "powder", Color("#5f5747"))

func _add_loot(position: Vector3, kind: String, color: Color) -> void:
	var collectible_model := _collectible_model(kind)
	if collectible_model:
		var instance := collectible_model.instantiate()
		instance.position = position
		add_child(instance)
	var item := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.78, 0.72, 0.78) if kind != "herbs" else Vector3(0.65, 0.55, 0.65)
	item.mesh = mesh
	item.position = position
	item.material_override = _material(color, 0.82)
	if collectible_model:
		item.visible = false
	item.set_meta("resource_kind", kind)
	item.set_meta("amount", 2 if kind == "scrap" or kind == "wood" else 1)
	add_child(item)
	loot.append(item)

func _collectible_model(kind: String) -> PackedScene:
	var path := ""
	if kind == "scrap":
		path = "res://assets/scrap.glb"
	elif kind == "battery":
		path = "res://assets/radio.glb"
	elif kind == "fuse":
		path = "res://assets/supply_crate.glb"
	elif kind == "relay":
		path = "res://assets/radio.glb"
	elif kind == "herbs":
		path = "res://assets/bush.glb"
	if path != "" and ResourceLoader.exists(path):
		return load(path) as PackedScene
	return null

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Survivor"
	player.position = Vector3(0, 0, 18)
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.8
	collider.shape = capsule
	collider.position.y = 0.9
	player.add_child(collider)
	camera = Camera3D.new()
	camera.position.y = 1.58
	camera.current = true
	player.add_child(camera)
	var gun_model := _load_model("res://assets/scrap.glb")
	if gun_model:
		var gun := gun_model.instantiate()
		gun.scale = Vector3(0.2, 0.2, 0.35)
		gun.position = Vector3(0.38, -0.3, -0.62)
		camera.add_child(gun)
	else:
		var gun := MeshInstance3D.new()
		var gun_mesh := BoxMesh.new()
		gun_mesh.size = Vector3(0.14, 0.14, 0.68)
		gun.mesh = gun_mesh
		gun.position = Vector3(0.34, -0.3, -0.62)
		gun.material_override = _material(Color("#191d1d"), 0.45)
		camera.add_child(gun)
	add_child(player)

func _add_tree(position: Vector3) -> void:
	var tree := Node3D.new()
	tree.position = position
	tree.set_meta("resource_kind", "wood")
	var model := _load_model("res://assets/pine_tree.glb")
	if model:
		var instance := model.instantiate()
		instance.scale = Vector3.ONE * rng.randf_range(0.85, 1.2)
		tree.add_child(instance)
	else:
		_add_fallback_tree(tree)
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.28
	trunk_mesh.bottom_radius = 0.42
	trunk_mesh.height = 6.2
	trunk.mesh = trunk_mesh
	trunk.position.y = 3.1
	trunk.material_override = _material(Color("#604936"), 1.0)
	trunk.visible = model == null
	tree.add_child(trunk)
	var trunk_shape := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.4
	cylinder.height = 6.2
	collider.shape = cylinder
	collider.position.y = 3.1
	trunk_shape.add_child(collider)
	tree.add_child(trunk_shape)
	for layer in range(3):
		var crown := MeshInstance3D.new()
		var cone := ConeMesh.new()
		cone.bottom_radius = 2.5 - float(layer) * 0.35
		cone.height = 3.7
		crown.mesh = cone
		crown.position.y = 4.4 + float(layer) * 1.25
		crown.material_override = _material(Color("#365040") if layer != 1 else Color("#405542"), 0.98)
		crown.visible = model == null
		tree.add_child(crown)
	add_child(tree)
	trees.append(tree)

func _add_log(position: Vector3) -> void:
	var log := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.35
	mesh.bottom_radius = 0.4
	mesh.height = 3.2
	log.mesh = mesh
	log.position = position + Vector3(0, 0.38, 0)
	log.rotation.z = PI * 0.5
	log.material_override = _material(Color("#76543c"), 1.0)
	log.set_meta("resource_kind", "wood")
	log.set_meta("amount", 2)
	add_child(log)
	loot.append(log)

func _add_herb(position: Vector3) -> void:
	var bush_model := _load_model("res://assets/bush.glb")
	if bush_model:
		var instance := bush_model.instantiate()
		instance.position = position
		add_child(instance)
	var herb := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.48
	mesh.height = 0.8
	herb.mesh = mesh
	herb.position = position + Vector3(0, 0.38, 0)
	herb.material_override = _material(Color("#779563"), 0.92)
	herb.set_meta("resource_kind", "herbs")
	if not bush_model:
		add_child(herb)
	else:
		herb.visible = false
		add_child(herb)
	loot.append(herb)

func _add_sign(position: Vector3, words: String, tint: Color) -> void:
	var board := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(6.5, 0.9, 0.16)
	board.mesh = mesh
	board.position = position + Vector3(0, 2.6, 0)
	board.material_override = _material(Color("#282f2e"), 0.8)
	add_child(board)
	var label := Label3D.new()
	label.text = words
	label.position = board.position + Vector3(0, 0, -0.1)
	label.font_size = 42
	label.modulate = tint
	label.pixel_size = 0.005
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)

func _add_light(position: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = position
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	add_child(light)

func _add_fallback_tree(parent: Node3D) -> void:
	var trunk := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.bottom_radius = 0.45
	cylinder.top_radius = 0.28
	cylinder.height = 6.2
	trunk.mesh = cylinder
	trunk.position.y = 3.1
	trunk.material_override = _material(Color("#604936"), 1.0)
	parent.add_child(trunk)
	for layer in range(3):
		var crown := MeshInstance3D.new()
		var cone := ConeMesh.new()
		cone.bottom_radius = 2.5 - float(layer) * 0.35
		cone.height = 3.7
		crown.mesh = cone
		crown.position.y = 4.4 + float(layer) * 1.25
		crown.material_override = _material(Color("#365040"), 1.0)
		parent.add_child(crown)

func _load_model(path: String) -> PackedScene:
	if ResourceLoader.exists(path):
		return load(path) as PackedScene
	return null

func _build_hud() -> void:
	overlay_layer = CanvasLayer.new()
	add_child(overlay_layer)
	hud = Label.new()
	hud.position = Vector2(24, 20)
	hud.add_theme_font_size_override("font_size", 19)
	hud.add_theme_color_override("font_color", Color("#e4eadb"))
	overlay_layer.add_child(hud)
	status = Label.new()
	status.position = Vector2(24, 650)
	status.add_theme_font_size_override("font_size", 19)
	status.add_theme_color_override("font_color", Color("#f0b26e"))
	overlay_layer.add_child(status)
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.position = Vector2(633, 337)
	crosshair.add_theme_font_size_override("font_size", 30)
	crosshair.add_theme_color_override("font_color", Color("#f1e4c8"))
	overlay_layer.add_child(crosshair)
	region_label = Label.new()
	region_label.position = Vector2(900, 22)
	region_label.size = Vector2(350, 30)
	region_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	region_label.add_theme_color_override("font_color", Color("#d8b87c"))
	region_label.add_theme_font_size_override("font_size", 18)
	overlay_layer.add_child(region_label)
	status_label = Label.new()
	status_label.position = Vector2(25, 650)
	status_label.size = Vector2(1160, 40)
	status_label.add_theme_color_override("font_color", Color("#f3c37f"))
	status_label.add_theme_font_size_override("font_size", 18)
	overlay_layer.add_child(status_label)
	var instructions := Label.new()
	instructions.position = Vector2(25, 608)
	instructions.text = "WASD движение · мышь обзор · ЛКМ огонь · E обыскать · C крафт · H аптечка · Esc пауза"
	instructions.add_theme_color_override("font_color", Color("#d0c8b5"))
	instructions.add_theme_font_size_override("font_size", 15)
	overlay_layer.add_child(instructions)


func _show_menu() -> void:
	mode = "menu"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_dialog("ПОСЛЕДНИЙ СИГНАЛ", "Северный район пал. Дорога на восток ведёт в сосновый лес и к аварийной радиостанции. Обыскивай дома и лесные прогалины, собирай металл, дерево, ткань, порох и травы. Найди аккумулятор, предохранитель и антенное реле в радиорубке. Затем запусти передатчик у вышки.\n\nWASD движение · мышь обзор · ЛКМ огонь · E обыскать/использовать · C мастерская · H аптечка", _start_game, Vector2i(620, 390))

func _start_game() -> void:
	mode = "play"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	status.text = "Найди три детали радиосвязи в лесной радиорубке. Обыскивай город и собирай припасы."
	_update_hud()

func _show_pause() -> void:
	mode = "pause"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show_dialog("ПЕРЕДЫШКА", "Вылазка на паузе. Нажми Enter, чтобы продолжить.", _resume_game)

func _resume_game() -> void:
	mode = "play"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _show_dialog(title: String, message: String, action: Callable, size := Vector2i(560, 320)) -> void:
	if is_instance_valid(active_dialog):
		active_dialog.queue_free()
	active_dialog = AcceptDialog.new()
	active_dialog.title = title
	active_dialog.dialog_text = message
	active_dialog.confirmed.connect(action)
	get_tree().root.add_child(active_dialog)
	active_dialog.popup_centered(size)

func _show_craft_dialog() -> void:
	mode = "craft"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var content := "МЕТАЛЛ %d · ДЕРЕВО %d · ТКАНЬ %d · ТРАВЫ %d · ПОРОХ %d\nАПТЕЧКИ %d · ПАТРОНЫ %d\n\nАптечка: ткань ×2 и травы ×2\nПатроны: металл ×3 и порох ×2\nEnter — сделать аптечку, Q — патроны, Esc — закрыть." % [inventory.scrap, inventory.wood, inventory.cloth, inventory.herbs, inventory.powder, inventory.medkits, inventory.ammo]
	_show_dialog("МАСТЕРСКАЯ", content, _craft_medkit, Vector2i(560, 300))
	active_dialog.add_button("ПАТРОНЫ (Q)", false, "ammo").pressed.connect(_craft_ammo_from_dialog)

func _craft_ammo() -> void:
	_craft_ammo_recipe()

func _craft_ammo_from_dialog() -> void:
	_craft_ammo_recipe()

func _craft_ammo_recipe() -> void:
	if inventory.scrap >= 3 and inventory.powder >= 2:
		inventory.scrap -= 3
		inventory.powder -= 2
		inventory.ammo += 12
		status.text = "Собрано 12 патронов."
	else:
		status.text = "Нужно металл ×3 и порох ×2."
	_resume_game()


func _process(delta: float) -> void:
	if mode == "menu":
		return
	if mode != "play":
		if mode == "craft" and Input.is_action_just_pressed("craft_ammo_action"):
			_craft_ammo()
		elif (mode == "craft" or mode == "pause") and Input.is_action_just_pressed("ui_cancel"):
			_resume_game()
		if active_dialog and mode == "craft" and not active_dialog.visible:
			_resume_game()
		return
	shot_cooldown = maxf(0.0, shot_cooldown - delta)
	damage_cooldown = maxf(0.0, damage_cooldown - delta)
	_move_player(delta)
	_update_zombies(delta)
	for item in loot:
		if is_instance_valid(item) and not item.has_meta("static_resource"):
			item.rotation.y += delta * 0.45
	if Input.is_action_just_pressed("shoot") and shot_cooldown <= 0.0:
		_shoot()
	if Input.is_action_just_pressed("interact"):
		_interact()
	if Input.is_action_just_pressed("craft_menu"):
		_show_craft()
	if Input.is_action_just_pressed("use_medkit"):
		_use_medkit()
	if Input.is_action_just_pressed("ui_cancel"):
		_show_pause()
	_update_region()
	_update_prompt()
	_update_hud()

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and mode == "play":
		yaw -= event.relative.x * 0.0022
		pitch = clampf(pitch - event.relative.y * 0.0022, -1.15, 1.15)
		player.rotation.y = yaw
		camera.rotation.x = pitch
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and mode == "play":
		_show_pause()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and mode == "play":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _move_player(delta: float) -> void:
	var input_vector := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (player.transform.basis * Vector3(input_vector.x, 0, input_vector.y)).normalized()
	player.velocity.x = move_toward(player.velocity.x, direction.x * 6.0, 24.0 * delta)
	player.velocity.z = move_toward(player.velocity.z, direction.z * 6.0, 24.0 * delta)
	player.velocity.y = 0.0
	player.move_and_slide()
	player.position.x = clampf(player.position.x, MAP_START, MAP_END)
	player.position.z = clampf(player.position.z, -100.0, 100.0)

func _spawn_wave() -> void:
	wave_transition = false
	var count := 3 + wave
	for i in range(count):
		var angle := TAU * float(i) / float(count) + rng.randf_range(-0.25, 0.25)
		var px := rng.randf_range(-43, 52) if i % 2 == 0 else rng.randf_range(86, 292)
		var pz := rng.randf_range(-84, 84)
		_spawn_zombie(Vector3(px + cos(angle) * 4.0, 0, pz + sin(angle) * 4.0))

func _spawn_zombie(position: Vector3) -> void:
	var zombie := CharacterBody3D.new()
	zombie.name = "Walker"
	zombie.position = position
	zombie.set_meta("zombie", true)
	var zombie_model := _load_model("res://assets/zombie.glb")
	if zombie_model:
		var model := zombie_model.instantiate()
		model.scale = Vector3(0.7, 0.7, 0.7)
		zombie.add_child(model)
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.7
	collider.shape = capsule
	zombie.add_child(collider)
	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.38
	body_mesh.height = 1.7
	body.mesh = body_mesh
	body.material_override = _material(Color("#70413e"), 0.95)
	body.visible = zombie_model == null
	zombie.add_child(body)
	var head := MeshInstance3D.new()
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.3
	head_mesh.height = 0.6
	head.mesh = head_mesh
	head.position.y = 0.9
	head.material_override = _material(Color("#a26756"), 0.95)
	head.visible = zombie_model == null
	zombie.add_child(head)
	add_child(zombie)
	zombies.append(zombie)

func _update_zombies(delta: float) -> void:
	for zombie in zombies.duplicate():
		if not is_instance_valid(zombie):
			zombies.erase(zombie)
			continue
		var offset: Vector3 = player.global_position - zombie.global_position
		offset.y = 0.0
		if offset.length() > 1.55:
			var direction: Vector3 = offset.normalized()
			zombie.look_at(Vector3(player.global_position.x, zombie.global_position.y, player.global_position.z), Vector3.UP)
			zombie.global_position += direction * (1.15 + float(wave) * 0.05) * delta
		elif damage_cooldown <= 0.0:
			health -= 10.0
			damage_cooldown = 0.7
			status.text = "Зомби атакует! Ищите припасы в ящиках."
			if health <= 0.0:
				_end_game()
	if zombies.is_empty() and not wave_transition:
		wave_transition = true
		wave += 1
		score += 100
		status.text = "Район стал тише. Исследуй дорогу и лес."
		await get_tree().create_timer(2.0).timeout
		if mode == "play":
			_spawn_wave()

func _shoot() -> void:
	if int(inventory.ammo) <= 0:
		status.text = "Пусто. Подберите ящик клавишей E."
		return
	inventory.ammo -= 1
	shot_cooldown = 0.22
	var start := camera.global_position
	var finish := start + -camera.global_transform.basis.z * 70.0
	var query := PhysicsRayQueryParameters3D.create(start, finish)
	query.exclude = [player.get_rid()]
	var result := get_world_3d().direct_space_state.intersect_ray(query)
	if not result.is_empty():
		var target = result["collider"]
		if target is Node and target.has_meta("zombie"):
			zombies.erase(target)
			target.queue_free()
			score += 25
			status.text = "Попадание. Зомби уничтожен."

func _spawn_crate(position: Vector3) -> void:
	var model := _load_model("res://assets/supply_crate.glb")
	if model:
		var instance := model.instantiate()
		instance.position = position
		add_child(instance)
	var crate := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.85, 0.75, 0.85)
	crate.mesh = mesh
	crate.position = position
	crate.material_override = _material(Color("#b77b45"), 0.82)
	crate.visible = model == null
	crate.set_meta("resource_kind", "scrap")
	crate.set_meta("amount", 4)
	add_child(crate)
	loot.append(crate)

func _collect_crate() -> void:
	_interact()

func _interact() -> void:
	var nearest: Node3D = null
	var nearest_distance := 3.3
	for item in loot:
		if is_instance_valid(item):
			var distance := player.global_position.distance_to(item.global_position)
			if distance < nearest_distance:
				nearest = item
				nearest_distance = distance
	if nearest:
		var kind := str(nearest.get_meta("resource_kind", "scrap"))
		if mission_parts.has(kind):
			mission_parts[kind] = true
			status.text = "Найдена деталь радиостанции: " + _part_name(kind)
		else:
			var amount := int(nearest.get_meta("amount", 1))
			inventory[kind] = int(inventory.get(kind, 0)) + amount
			status.text = "Собрано: " + _resource_name(kind) + " ×" + str(amount)
		nearest.queue_free()
		loot.erase(nearest)
		return
	if player.global_position.distance_to(RADIO_POSITION) < 5.0:
		if _parts_ready():
			_show_end(true)
		else:
			status.text = "Передатчик ждёт: " + _mission_line()
		return
	if player.global_position.x > 196.0 and player.global_position.x < 228.0 and player.global_position.z < -17.0:
		for kind in ["battery", "fuse", "relay"]:
			if not mission_parts[kind]:
				mission_parts[kind] = true
				status.text = "В радиорубке найдена деталь: " + _part_name(kind)
				return
	status.text = "Обыщи здания, машины и лесные прогалины."

func _parts_ready() -> bool:
	return mission_parts.battery and mission_parts.fuse and mission_parts.relay

func _part_name(kind: String) -> String:
	return {"battery": "аккумулятор", "fuse": "предохранитель", "relay": "антенное реле"}.get(kind, kind)

func _resource_name(kind: String) -> String:
	return {"scrap": "металл", "wood": "дерево", "cloth": "ткань", "herbs": "травы", "powder": "порох"}.get(kind, kind)

func _update_region() -> void:
	region = "СЕВЕРНЫЙ РАЙОН" if player.global_position.x < 65.0 else ("СОСНОВЫЙ ЛЕС" if player.global_position.x < 200.0 else "ЛЕСНАЯ РАДИОСТАНЦИЯ")

func _show_craft() -> void:
	_show_craft_dialog()

func _craft_medkit() -> void:
	if inventory.cloth >= 2 and inventory.herbs >= 2:
		inventory.cloth -= 2
		inventory.herbs -= 2
		inventory.medkits += 1
		status.text = "Собрана аптечка. Нажми H, чтобы использовать."
	else:
		status.text = "Нужно две ткани и две горсти трав."
	_resume_game()

func _use_medkit() -> void:
	if health >= MAX_HEALTH:
		status.text = "Здоровье уже полное."
	elif inventory.medkits > 0:
		inventory.medkits -= 1
		health = minf(MAX_HEALTH, health + 45.0)
		status.text = "Аптечка использована: здоровье восстановлено."
	else:
		status.text = "Нет аптечки. Создай её в мастерской клавишей C."

func _update_prompt() -> void:
	var nearest_distance := 3.3
	var hint := ""
	for item in loot:
		if is_instance_valid(item):
			var distance := player.global_position.distance_to(item.global_position)
			if distance < nearest_distance:
				nearest_distance = distance
				hint = "E — собрать " + _resource_name(str(item.get_meta("resource_kind", "scrap")))
	if player.global_position.distance_to(RADIO_POSITION) < 5.0:
		hint = "E — включить передатчик" if _parts_ready() else "Передатчику нужны детали: " + _mission_line()
	prompt = hint

func _mission_line() -> String:
	return "%s аккумулятор · %s предохранитель · %s реле" % ["✓" if mission_parts.battery else "○", "✓" if mission_parts.fuse else "○", "✓" if mission_parts.relay else "○"]

func _spawn_crate(position: Vector3) -> void:
	var model := _load_model("res://assets/supply_crate.glb")
	if model:
		var instance := model.instantiate()
		instance.position = position
		add_child(instance)
	var crate := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.85, 0.75, 0.85)
	crate.mesh = mesh
	crate.position = position
	crate.material_override = _material(Color("#b77b45"), 0.82)
	if model:
		crate.visible = false
	add_child(crate)
	crate.set_meta("resource_kind", "scrap")
	crate.set_meta("amount", 4)
	loot.append(crate)

func _collect_crate() -> void:
	_interact()
	return
	var nearest: Node3D = null
	var nearest_distance := 2.4
	for crate in crates:
		if is_instance_valid(crate):
			var distance := player.global_position.distance_to(crate.global_position)
			if distance < nearest_distance:
				nearest = crate
				nearest_distance = distance
	if nearest != null:
		crates.erase(nearest)
		nearest.queue_free()
		scrap += 1
		ammo = mini(MAX_AMMO, ammo + 6)
		health = minf(MAX_HEALTH, health + 12.0)
		status.text = "Припасы собраны: +6 патронов, +12 здоровья."
	else:
		status.text = "Подойдите ближе к ящику и нажмите E."

func _update_hud() -> void:
	_update_region()
	hud.text = "ЗДОРОВЬЕ %03d   ПАТРОНЫ %02d   МЕТАЛЛ %02d   ДЕРЕВО %02d   ТКАНЬ %02d   ТРАВЫ %02d   АПТЕЧКИ %02d\nЦЕЛЬ: %s" % [int(health), int(inventory.ammo), int(inventory.scrap), int(inventory.wood), int(inventory.cloth), int(inventory.herbs), int(inventory.medkits), _mission_line()]
	region_label.text = region
	status_label.text = prompt if prompt != "" else status.text

func _end_game() -> void:
	game_over = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mode = "dead"
	var panel := AcceptDialog.new()
	panel.title = "ВЫЛАЗКА ОКОНЧЕНА"
	panel.dialog_text = "Зомби настигли тебя. Счёт: %d. Нажми Enter, чтобы начать новую вылазку." % score
	panel.confirmed.connect(_restart)
	get_tree().root.add_child(panel)
	panel.popup_centered()

func _show_end(won: bool) -> void:
	if not won:
		_end_game()
		return
	mode = "win"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var panel := AcceptDialog.new()
	panel.title = "СИГНАЛ ОТПРАВЛЕН"
	panel.dialog_text = "Радиомаяк ожил. Ты прошёл через разрушенный город и лес. Помощь получила сигнал. Счёт вылазки: %d" % score
	panel.confirmed.connect(_restart)
	get_tree().root.add_child(panel)
	panel.popup_centered()

func _restart() -> void:
	get_tree().reload_current_scene()

func _add_box(position: Vector3, size: Vector3, color: Color, solid := true) -> void:
	_add_box_to(position, size, color, solid, self)

func _add_box_to(position: Vector3, size: Vector3, color: Color, solid: bool, parent: Node3D) -> void:
	var node: Node3D
	if solid:
		var body := StaticBody3D.new()
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		collision.shape = shape
		body.add_child(collision)
		node = body
	else:
		node = Node3D.new()
	var model := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	model.mesh = mesh
	model.material_override = _material(color, 0.9)
	node.add_child(model)
	node.position = position
	parent.add_child(node)

func _material(color: Color, roughness: float) -> StandardMaterial3D:
	return _mat(color, roughness)

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material
