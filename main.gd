extends Node3D

var player: CharacterBody3D
var hero: Node3D
var camera: Camera3D
var enemies: Array[CharacterBody3D] = []
var materials := {}
var rng := RandomNumberGenerator.new()
var hp := 100.0
var ammo := 30
var reserve := 150
var wave := 1
var kills := 0
var cooldown := 0.0
var reload_time := 0.0
var intermission := -1.0
var touch_id := -1
var touch_origin := Vector2.ZERO
var touch_move := Vector2.ZERO
var look_id := -1
var fire_id := -1
var look_move := Vector2.ZERO
var fire_move := Vector2.ZERO
var look_origin := Vector2.ZERO
var fire_origin := Vector2.ZERO
var pads: Dictionary = {}
var action_buttons: Array[Button] = []
var interface_root: Control
var knobs: Dictionary = {}
var hud: Label
var message: Label
var stick: Control
var restart: Button
var medkits := 3
var dash_time := 0.0
var ended := false
var facing := Vector3(0,0,-1)
var aim_yaw := 0.0
var target_yaw := 0.0
var fire_queued := false
var aim_assist_angle := 0.16
var aim_marker: MeshInstance3D
var spawn_points: Array[Vector3] = []
var effects: Array = []

func mat(c: Color) -> StandardMaterial3D:
	if not materials.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		materials[c] = m
	return materials[c]

func block(parent: Node3D, pos: Vector3, size: Vector3, color: Color, solid := false) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	obj.mesh = mesh
	obj.material_override = mat(color)
	parent.add_child(obj)
	obj.position = pos
	if solid:
		var body := StaticBody3D.new()
		obj.add_child(body)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.add_child(shape)
	return obj

func sphere(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radial_segments = 12
	mesh.rings = 6
	obj.mesh = mesh
	obj.material_override = mat(color)
	parent.add_child(obj)
	obj.position = pos
	obj.scale = size
	return obj

func _ready() -> void:
	rng.randomize()
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("c5ced5")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.58
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-65,-35,0)
	sun.light_energy = 0.85
	sun.shadow_enabled = false
	build_hospital()
	player = make_actor(false, Vector3(0,0,36))
	hero = player.get_node("Visual")
	camera = Camera3D.new()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 36
	camera.current = true
	camera.position = player.position + Vector3(0,35,17.07)
	camera.rotation_degrees = Vector3(-64,0,0)
	build_ui()
	aim_marker = block(self,Vector3.ZERO,Vector3(0.045,0.025,5.0),Color("e0b34b"))
	spawn_wave()

func wall(x: float, z: float, sx: float, sz: float) -> void:
	block(self,Vector3(x,0.85,z),Vector3(sx,1.7,sz),Color("7b9ca9"),true)
	block(self,Vector3(x,0.28,z),Vector3(sx+0.02,0.32,sz+0.02),Color("365f70"))

	block(self,Vector3(x,1.73,z),Vector3(sx+0.06,0.12,sz+0.06),Color("e7eff0"))

func bed(x: float,z: float) -> void:
	for dx in [-0.52,0.52]:
		for dz in [-0.9,0.9]:
			sphere(self,Vector3(x+dx,0.13,z+dz),Vector3(0.25,0.25,0.25),Color("34444d"))
	block(self,Vector3(x,0.35,z),Vector3(1.25,0.7,2.4),Color("d4dbe0"),true)
	block(self,Vector3(x,0.78,z),Vector3(1.16,0.22,2.2),Color("66a6e1"))
	block(self,Vector3(x,0.94,z-0.75),Vector3(0.94,0.16,0.55),Color.WHITE)
	block(self,Vector3(x,0.9,z-1.19),Vector3(1.3,0.65,0.12),Color("b5c4ce"))
	block(self,Vector3(x+1.0,0.6,z-0.8),Vector3(0.5,1.2,0.5),Color("b3c2cc"),true)
	block(self,Vector3(x+1.0,1.27,z-0.8),Vector3(0.55,0.35,0.35),Color("304c55"))

func build_hospital() -> void:
	block(self,Vector3(0,-0.17,0),Vector3(48,0.3,100),Color("a9a49b"),true)
	# Large interconnected wards and central corridor; tile grid is batched into one mesh.
	var tiles := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var tile := BoxMesh.new()
	tile.size = Vector3(1.985,0.035,1.985)
	mm.mesh = tile
	mm.instance_count = 24*50
	var idx := 0
	for x in range(24):
		for z in range(50):
			mm.set_instance_transform(idx,Transform3D(Basis.IDENTITY,Vector3(-23+x*2,0.015,-49+z*2)))
			mm.set_instance_color(idx,Color("c4cdd1") if (x+z)%4 else Color("b4c0c5"))
			idx += 1
	var tm := StandardMaterial3D.new()
	tm.vertex_color_use_as_albedo = true
	tiles.material_override = tm
	tiles.multimesh = mm
	add_child(tiles)
	wall(-24,0,0.5,100)
	wall(24,0,0.5,100)
	wall(0,-50,48,0.5)
	wall(0,50,48,0.5)
	for z in [-40,-20,0,20,40]:
		for side in [-1,1]:
			var x: float = side*10.0
			wall(x,z-5,0.45,8)
			wall(x,z+7,0.45,6)
			wall(side*17,z-10,14,0.45)
			bed(side*15,z-5)
			bed(side*20,z+5)
			spawn_points.append(Vector3(side*17,0,z+1))
			block(self,Vector3(side*12,0.6,z+6),Vector3(0.9,1.2,1.1),Color("a6c7d5"),true)
			block(self,Vector3(side*10,1.45,z-1),Vector3(0.5,0.3,1.5),Color("d45a60"))
		spawn_points.append(Vector3(0,0,z))
	# Large central reception islands and clearly marked cross.
	for z in [-30,10]:
		block(self,Vector3(-5,0.65,z),Vector3(3.5,1.3,1.4),Color("8bb8cc"),true)
		block(self,Vector3(-5,1.35,z),Vector3(3.7,0.14,1.6),Color.WHITE)
		block(self,Vector3(-5,1.5,z),Vector3(0.65,0.3,0.4),Color("334b57"))
	block(self,Vector3(0,0.045,-44),Vector3(1,0.02,4),Color("d55a62"))
	block(self,Vector3(0,0.047,-44),Vector3(4,0.02,1),Color("d55a62"))

	for side in [-1,1]:
		for z in [-35,-15,5,25,45]:
			var px: float = side*8.5
			block(self,Vector3(px,0.33,z),Vector3(0.8,0.66,0.8),Color("dce3e4"),true)
			sphere(self,Vector3(px,0.88,z),Vector3(0.9,1.15,0.9),Color("45865b"))
			block(self,Vector3(side*13,0.65,z+2),Vector3(1.5,1.3,0.65),Color("bdcbd0"),true)
			for shelf in [0.45,0.9]:
				block(self,Vector3(side*13, shelf,z+2.34),Vector3(1.35,0.06,0.05),Color("526a75"))

func make_actor(is_enemy: bool, pos: Vector3, kind := 0) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.collision_layer = 2 if is_enemy else 4
	body.collision_mask = 1 | 2 | 4
	add_child(body)
	body.position = pos
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.48 if kind != 2 else 0.9
	cap.height = 1.7 if kind != 2 else 2.4
	col.shape = cap
	col.position.y = 0.9
	body.add_child(col)
	var v := Node3D.new()
	v.name = "Visual"
	body.add_child(v)
	var shirt := Color("447eb3") if is_enemy else Color("e9edf1")
	var skin := Color("91ae56") if is_enemy else Color("c99b77")
	if kind == 1: shirt = Color("c87943")
	if kind == 2: shirt = Color("87539b")
	sphere(v,Vector3(0,0.86,0),Vector3(0.88,1.0,0.65),shirt)
	sphere(v,Vector3(0,1.48,-0.02),Vector3(0.68,0.76,0.68),skin)
	if is_enemy:
		for dx in [-0.15,0.15]:
			sphere(v,Vector3(dx,1.5,-0.31),Vector3(0.12,0.1,0.08),Color("f7df76"))
	else:
		sphere(v,Vector3(0,1.62,0.025),Vector3(0.73,0.57,0.73),Color("394c58"))
	for side in [-1,1]:
		var leg := block(v,Vector3(side*0.22,0.26,0),Vector3(0.27,0.5,0.32),Color("354555"))
		leg.name = "LegL" if side == -1 else "LegR"
		sphere(v,Vector3(side*0.43,0.98,-0.1),Vector3(0.29,0.32,0.35),shirt)
		sphere(v,Vector3(side*0.43,0.89,-0.37),Vector3(0.25,0.28,0.65),skin)
		block(v,Vector3(side*0.22,0.12,-0.12),Vector3(0.3,0.22,0.46),Color("263743"))
	if not is_enemy:
		block(v,Vector3(0,0.95,0.34),Vector3(0.6,0.65,0.24),Color("596b50"))
		block(v,Vector3(0.21,1.0,-0.64),Vector3(0.2,0.23,1.18),Color("28323b"))
	else:
		body.set_meta("hp", 180.0 if kind == 2 else (40.0 if kind == 1 else 60.0))
		body.set_meta("speed", 2.0 if kind == 2 else (5.2 if kind == 1 else 3.1))
		body.set_meta("kind",kind)
		if kind == 2: v.scale = Vector3(1.7,1.7,1.7)
	# Cheap blob shadow, not a dynamic shadow map.
	var shadow := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.58
	disc.bottom_radius = 0.58
	disc.height = 0.015
	disc.radial_segments = 16
	shadow.mesh = disc
	shadow.material_override = mat(Color("9ba8ae"))
	body.add_child(shadow)
	shadow.position.y = 0.045
	return body

func spawn_wave() -> void:
	message.text = "WAVE %d / 5" % wave
	for i in range(5+wave*4):
		var p := spawn_points[rng.randi_range(0,spawn_points.size()-1)]
		# Spawn in the nearby central lane, avoiding unreachable closed rooms.
		p.x = rng.randf_range(-8,8)
		p.z = clampf(player.position.z + (rng.randf_range(12,23) * (-1 if i%3 else 1)), -47,47)
		var kind := 2 if wave >= 3 and i == 0 else (1 if i%4 == 0 else 0)
		enemies.append(make_actor(true,p,kind))

func clear_line(a: Vector3,b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a+Vector3.UP,b+Vector3.UP,1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func assisted_direction() -> Vector3:
	var best := aim_assist_angle
	var result := facing
	for enemy in enemies:
		var delta := enemy.position-player.position
		if delta.length() > 16.0 or delta.length() < 0.01: continue
		var direction := delta.normalized()
		var angle := facing.angle_to(direction)
		if angle < best and clear_line(player.position,enemy.position):
			best = angle
			result = direction
	return result

func fire_at() -> void:
	var shot_direction := assisted_direction()
	ammo -= 1
	cooldown = 0.16
	var origin := player.position+Vector3.UP
	var from := origin+shot_direction*0.72
	var to := origin+shot_direction*16.0
	var query := PhysicsRayQueryParameters3D.create(origin,to,3)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		to = hit["position"]
	var length := from.distance_to(to)
	if length>0.05:
		var beam := block(self,(from+to)/2,Vector3(0.055,0.055,length),Color("ffdb52"))
		beam.look_at(to)
		effects.append([beam,0.075])
	var flash := sphere(self,from,Vector3(0.45,0.45,0.45),Color("fff0a0"))
	effects.append([flash,0.07])
	if hit.is_empty(): return
	var target = hit["collider"]
	if not target is CharacterBody3D or not enemies.has(target): return
	var health: float = target.get_meta("hp")-30.0
	target.set_meta("hp",health)
	if health <= 0:
		enemies.erase(target)
		target.queue_free()
		kills += 1
		if kills%5 == 0: reserve += 20

func _physics_process(dt: float) -> void:
	if ended: return
	var key := Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))-float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	var move := touch_move if touch_move.length()>0.05 else key.limit_length()
	var dir := Vector3(move.x,0,move.y)
	dash_time = maxf(0,dash_time-dt)
	player.velocity = dir * (11.0 if dash_time>0 else 6.2)
	player.move_and_slide()
	var firing := fire_id != -1 or fire_queued or Input.is_physical_key_pressed(KEY_F)
	# Twin stick aim: shortest-arc smoothing, independent of movement.
	aim_yaw = lerp_angle(aim_yaw,target_yaw,1.0-exp(-32.0*dt))
	facing = Vector3(-sin(aim_yaw),0,-cos(aim_yaw))
	var shown_direction := assisted_direction() if firing else facing
	hero.rotation.y = atan2(-shown_direction.x,-shown_direction.z)
	aim_marker.position = player.position+Vector3(0,0.065,0)+shown_direction*3.6
	aim_marker.rotation.y = hero.rotation.y
	animate_legs(hero,dir.length()>0.05)
	# Fixed overhead camera: follows only player translation, never aim input.
	camera.position = player.position + Vector3(0,35,17.07)
	cooldown = maxf(0,cooldown-dt)
	if reload_time>0:
		reload_time -= dt
		if reload_time<=0:
			var n := mini(30-ammo,reserve)
			ammo += n
			reserve -= n
	elif ammo == 0: reload()
	for e in enemies:
		var delta := player.position-e.position
		var distance := delta.length()
		var d := delta.normalized()
		e.velocity = d*float(e.get_meta("speed")) if distance>1.1 else Vector3.ZERO
		e.move_and_slide()
		var visual: Node3D = e.get_node("Visual")
		visual.rotation.y = atan2(-d.x,-d.z)
		animate_legs(visual,distance>1.1)
		if distance<1.45: hp -= dt*9.0
	if firing and cooldown<=0 and reload_time<=0 and ammo>0: fire_at()
	fire_queued = false
	for i in range(effects.size()-1,-1,-1):
		effects[i][1] -= dt
		if effects[i][1]<=0:
			effects[i][0].queue_free()
			effects.remove_at(i)
	if enemies.is_empty():
		if wave>=5: finish(true)
		elif intermission<0:
			intermission = 3.0
			message.text = "WARD CLEARED • NEXT WAVE"
			reserve += 30
		else:
			intermission -= dt
			if intermission<=0:
				intermission = -1
				wave += 1
				spawn_wave()
	if hp<=0: finish(false)
	hud.text = "HP %d   •   KILLS %d\nAMMO %d / %d    MED %d" % [maxi(0,int(hp)),kills,ammo,reserve,medkits]

func animate_legs(v: Node3D, moving: bool) -> void:
	var swing := sin(Time.get_ticks_msec()*0.013)*0.14 if moving else 0.0
	v.get_node("LegL").position.z = swing
	v.get_node("LegR").position.z = -swing

func reload() -> void:
	if reload_time<=0 and ammo<30 and reserve>0: reload_time = 1.1

func heal() -> void:
	if medkits>0 and hp<100 and not ended:
		medkits -= 1
		hp = minf(100,hp+45)

func finish(win: bool) -> void:
	ended = true
	message.text = "MISSION COMPLETE" if win else "MISSION FAILED"
	restart.show()

func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	layer.add_child(root)
	root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interface_root = root
	hud = Label.new()
	root.add_child(hud)
	hud.position = Vector2(24,24)
	hud.layout_direction = Control.LAYOUT_DIRECTION_LTR
	hud.add_theme_font_size_override("font_size",26)
	hud.add_theme_color_override("font_color",Color("243c4e"))
	message = Label.new()
	root.add_child(message)
	message.position = Vector2(24,102)
	message.layout_direction = Control.LAYOUT_DIRECTION_LTR
	message.add_theme_font_size_override("font_size",30)
	message.add_theme_color_override("font_color",Color("b44e52"))
	var controls := HBoxContainer.new()
	root.add_child(controls)
	controls.layout_direction = Control.LAYOUT_DIRECTION_LTR
	controls.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	controls.offset_left = -312
	controls.offset_top = 24
	controls.offset_right = -18
	controls.offset_bottom = 80
	for item in ["HEAL","DASH","RELOAD"]:
		var b := Button.new()
		b.text = item
		b.custom_minimum_size = Vector2(94,54)
		b.add_theme_font_size_override("font_size",20)
		controls.add_child(b)
		action_buttons.append(b)
		if item == "HEAL": b.pressed.connect(heal)
		elif item == "DASH": b.pressed.connect(func(): dash_time = 0.3 if dash_time<=0 else dash_time)
		else: b.pressed.connect(reload)
	make_pad(root,"MOVE",Vector2(0.0,1.0),Vector2(28,-205),Color("367b99"))
	pads["MOVE"].hide()
	make_pad(root,"FIRE",Vector2(1.0,1.0),Vector2(-182,-205),Color("bf5543"))
	make_pad(root,"AIM",Vector2(1.0,1.0),Vector2(-182,-390),Color("49758d"))
	pads["AIM"].hide()
	restart = Button.new()
	root.add_child(restart)
	restart.text = "PLAY AGAIN"
	restart.position = Vector2(220,550)
	restart.size = Vector2(280,100)
	restart.pressed.connect(func(): get_tree().reload_current_scene())
	restart.hide()

func make_pad(root: Control, title: String, anchor: Vector2, offset: Vector2, color: Color) -> void:
	var panel := Panel.new()
	root.add_child(panel)
	panel.layout_direction = Control.LAYOUT_DIRECTION_LTR
	panel.anchor_left = anchor.x
	panel.anchor_right = anchor.x
	panel.anchor_top = anchor.y
	panel.anchor_bottom = anchor.y
	panel.offset_left = offset.x
	panel.offset_top = offset.y
	panel.offset_right = offset.x+150
	panel.offset_bottom = offset.y+150
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color,0.45)
	style.set_corner_radius_all(75)
	style.set_border_width_all(3)
	style.border_color = Color(color,0.9)
	panel.add_theme_stylebox_override("panel",style)
	var knob := Panel.new()
	panel.add_child(knob)
	knob.size = Vector2(58,58)
	knob.position = Vector2(46,46)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ks := StyleBoxFlat.new()
	ks.bg_color = Color(color,0.85)
	ks.set_corner_radius_all(29)
	knob.add_theme_stylebox_override("panel",ks)
	var label := Label.new()
	panel.add_child(label)
	label.text = title
	label.position = Vector2(0,112)
	label.size = Vector2(150,30)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",20)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pads[title] = panel
	knobs[title] = knob

func pad_hit(title: String, point: Vector2) -> bool:
	return pads[title].get_global_rect().has_point(point)

func move_vector(point: Vector2) -> Vector2:
	var v := ((point-touch_origin)/80.0).limit_length()
	knobs["MOVE"].position = Vector2(46,46)+v*43.0
	return v

func circular_aim(point: Vector2, center: Vector2, pad_name: String) -> void:
	var delta := point-center
	knobs[pad_name].position = Vector2(46,46)+(delta/75.0).limit_length()*43.0
	# Dead zone preserves last aim. Correct screen direction for camera tilt.
	if delta.length()<12.0: return
	target_yaw = atan2(-delta.x,-delta.y/sin(deg_to_rad(64.0)))

func _input(event: InputEvent) -> void:
	if ended or pads.is_empty(): return
	if event is InputEventScreenTouch:
		if event.pressed:
			for b in action_buttons:
				if b.get_global_rect().has_point(event.position): return
			var half := get_viewport().get_visible_rect().size.x*0.5
			if event.position.x < half and touch_id == -1:
				touch_id = event.index
				touch_origin = event.position
				touch_move = Vector2.ZERO
				var panel: Panel = pads["MOVE"]
				panel.global_position = event.position-Vector2(75,75)
				panel.show()
			elif event.position.x >= half:
				if fire_id == -1 and pad_hit("FIRE",event.position):
					fire_id = event.index
					fire_queued = true
					fire_origin = event.position
					knobs["FIRE"].modulate = Color("ffb16b")
				elif look_id == -1:
					look_id = event.index
					look_origin = event.position
					var aim_pad: Panel = pads["AIM"]
					aim_pad.global_position = event.position-Vector2(75,75)
					aim_pad.show()
		else:
			if event.index == touch_id:
				touch_id = -1
				touch_move = Vector2.ZERO
				knobs["MOVE"].position = Vector2(46,46)
				pads["MOVE"].hide()
			if event.index == fire_id:
				fire_id = -1
				knobs["FIRE"].position = Vector2(46,46)
				knobs["FIRE"].modulate = Color.WHITE
			if event.index == look_id:
				look_id = -1
				knobs["AIM"].position = Vector2(46,46)
				pads["AIM"].hide()
	elif event is InputEventScreenDrag:
		if event.index == touch_id:
			touch_move = move_vector(event.position)
		elif event.index == fire_id:
			circular_aim(event.position,fire_origin,"FIRE")
		elif event.index == look_id:
			circular_aim(event.position,look_origin,"AIM")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R: reload()
		if event.physical_keycode == KEY_H: heal()
		if event.physical_keycode == KEY_SPACE: dash_time = 0.3
