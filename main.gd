extends Node3D

var player: CharacterBody3D
var hero: Node3D
var camera: Camera3D
var enemies: Array[CharacterBody3D] = []
var materials := {}
var mesh_cache := {}
var actor_shadow_material: ShaderMaterial
var rng := RandomNumberGenerator.new()
var hp := 100.0
var ammo := 30
var reserve := 150
var wave := 1
var kills := 0
var cooldown := 0.0
var reload_time := 0.0
var touch_id := -1
var touch_origin := Vector2.ZERO
var touch_move := Vector2.ZERO
var look_id := -1
var look_move := Vector2.ZERO
var look_origin := Vector2.ZERO
var pads: Dictionary = {}
var action_buttons: Array[Button] = []
var interface_root: Control
var knobs: Dictionary = {}
var hud: Label
var hp_bar: ProgressBar
var message: Label
var stick: Control
var restart: Button
var medkits := 3
var dash_time := 0.0
var ended := false
var facing := Vector3(0,0,-1)
var aim_yaw := 0.0
var target_yaw := 0.0
var aim_assist_angle := 0.16
var spawn_points: Array[Vector3] = []
var effects: Array = []
const Systems = preload("res://systems.gd")
var systems = Systems.new()
const ZONES = ["HOSPITAL","RESEARCH LAB","SEWER NETWORK","CONTAINMENT BASE","REACTOR CORE"]
const ZONE_COLORS = ["537995","35a9a6","77935a","9169a9","bf8345"]
const WEAPONS = [
	{"name":"P1911","sound":"pistol","damage":32.0,"delay":0.28,"mag":15,"range":15.0,"color":"ffc970","unlock":1,"desc":"Semi-auto sidearm"},
	{"name":"AKM","sound":"ak","damage":30.0,"delay":0.14,"mag":30,"range":17.0,"color":"ffbd50","unlock":1,"desc":"Hard-hitting automatic rifle"},
	{"name":"S1897","sound":"shotgun","damage":24.0,"delay":0.62,"mag":8,"range":10.0,"color":"ffdf91","unlock":2,"desc":"Five-pellet spread"},
	{"name":"UMP45","sound":"smg","damage":18.0,"delay":0.095,"mag":35,"range":12.0,"color":"ff9858","unlock":3,"desc":"Fast close-range automatic"},
	{"name":"M416","sound":"rifle","damage":25.0,"delay":0.115,"mag":40,"range":18.0,"color":"5ad8ff","unlock":4,"desc":"Versatile automatic rifle"},
	{"name":"AWM","sound":"sniper","damage":110.0,"delay":0.95,"mag":5,"range":22.0,"color":"b4d9ff","unlock":5,"desc":"Long-range penetrating shot"},
	{"name":"ROCKET LAUNCHER","sound":"rocket","damage":95.0,"delay":0.85,"mag":5,"range":17.0,"color":"ffb257","unlock":5,"desc":"Explosive area damage"}
]
var profile := {"credits":0,"unlocked":1,"equipped":1,"levels":[0,0,0,0,0,0,0],"best":0,"muted":false}
var stage := 1
var equipped := 0
var mode := "menu"
var overlay: Control
var status_label: Label
var xp_bar: ProgressBar
var max_hp := 100.0
var xp := 0
var run_level := 1
var damage_mult := 1.0
var speed_mult := 1.0
var rate_mult := 1.0
var armor := 0.0
var explosive := false
var run_credits := 0
var obstacles: Array[Rect2] = []
var building_map := false
var pickups: Array = []
var hazards: Array = []
var destructibles: Array = []
var explored: Dictionary = {}
var room_gates: Array = []
var breakable_cover: Array = []
var bar_shader: Shader
var gate_guards: Array = []
var gate_active := false
var ai_clock := 0.0
var scan_clock := 0.0
var route_cursor := 0
var dash_cooldown := 0.0
var sound_clock := 0.0
var footstep_clock := 0.0
var navigation_dirty := false
var slow_time := 0.0
var arena_notice := ""
var notice_time := 0.0
var loading_label: Label
var light: DirectionalLight3D
var hero_model: Node3D
var hero_animation: AnimationPlayer
var menu_model: Node3D
var menu_set: Node3D
var menu_animation: AnimationPlayer
var menu_phase := 0.0
var shooting_pose := 0.0
var menu_camera_active := false
var menu_lights: Array[OmniLight3D] = []
var menu_scan: MeshInstance3D
var menu_dust: MultiMeshInstance3D
var menu_dust_positions: Array[Vector3] = []
var step_distance := 0.0
var sector_gates: Dictionary = {}
var sector_cleared := false
var exit_marker: Node3D
var exit_label: Label3D
var objective_label: Label
var objective_clock := 0.0
const SECTOR_NAMES = [["RECEPTION","PATIENT WARDS","INTENSIVE CARE","QUARANTINE","COMMAND WARD"],["ENTRY LAB","ANALYSIS","SPECIMENS","CONTAINMENT","CONTROL LAB"],["ACCESS","PUMP ROOM","DRAINAGE","TOXIC CHAMBER","MAIN PUMP"],["SECURITY","ARMORY","CELL BLOCK","BREACH","COMMAND"],["ACCESS","COOLING","POWER CELLS","REACTOR HALL","CORE"]]

func mat(c: Color) -> StandardMaterial3D:
	if not materials.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.62
		materials[c] = m
	return materials[c]

func block(parent: Node3D, pos: Vector3, size: Vector3, color: Color, solid := false) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	if not mesh_cache.has(size):
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh_cache[size] = mesh
	obj.mesh = mesh_cache[size]
	obj.material_override = mat(color)
	parent.add_child(obj)
	obj.position = pos
	if solid:
		if building_map and pos.y > 0.1:
			obstacles.append(Rect2(Vector2(pos.x-size.x*0.5,pos.z-size.z*0.5),Vector2(size.x,size.z)))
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
	if not mesh_cache.has("sphere"):
		var mesh := SphereMesh.new()
		mesh.radial_segments = 12
		mesh.rings = 6
		mesh_cache["sphere"] = mesh
	obj.mesh = mesh_cache["sphere"]
	obj.material_override = mat(color)
	parent.add_child(obj)
	obj.position = pos
	obj.scale = size
	return obj

func _ready() -> void:
	print("WARD13: boot")
	rng.randomize()
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("263847")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e4efff")
	env.ambient_light_energy = 0.48
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-58,-40,0)
	sun.light_color = Color("fff2df")
	sun.light_energy = 0.72
	sun.shadow_enabled = false
	sun.directional_shadow_max_distance = 24.0
	light = sun
	player = make_actor(false, Vector3(0,0,36))
	hero = player.get_node("Visual")
	install_hero_model()
	camera = Camera3D.new()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 21.5
	camera.current = true
	camera.position = player.position + Vector3(0,35,17.07)
	camera.rotation_degrees = Vector3(-64,0,0)
	build_ui()
	add_child(systems)
	load_profile()
	show_menu()
	print("WARD13: menu ready")
	call_deferred("init_audio")

# Shared low-cost emissive materials: no additional real-time lights.
func init_audio() -> void:
	systems.setup_audio()
	systems.set_muted(bool(profile["muted"]))
	print("WARD13: audio initialization scheduled")

func luminous(c: Color) -> StandardMaterial3D:
	var key := "emission_" + c.to_html()
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.8
		m.roughness = 0.45
		materials[key] = m
	return materials[key]

func light_strip(pos: Vector3, size: Vector3, color: Color) -> void:
	var lamp := block(self,pos,size,color)
	lamp.material_override = luminous(color)

func wall(x: float, z: float, sx: float, sz: float) -> void:
	block(self,Vector3(x,0.85,z),Vector3(sx,1.7,sz),Color("536777"),true)
	block(self,Vector3(x,0.16,z),Vector3(sx+0.035,0.28,sz+0.035),Color("344b5d"))
	block(self,Vector3(x,0.43,z),Vector3(sx+0.045,0.075,sz+0.045),Color("b49b50"))
	block(self,Vector3(x,1.48,z),Vector3(sx+0.06,0.22,sz+0.06),Color("315a76"))
	block(self,Vector3(x,1.73,z),Vector3(sx+0.12,0.13,sz+0.12),Color("344f69"))
	block(self,Vector3(x,1.81,z),Vector3(sx+0.065,0.035,sz+0.065),Color(ZONE_COLORS[stage-1]))
	if sx>2.0 and sz<1.0:
		for face in [-1,1]:
			for n in range(3):
				light_strip(Vector3(x+(float(n)-1.0)*sx*0.28,1.36,z+face*(sz*0.5+0.065)),Vector3(minf(sx*0.13,1.7),0.075,0.055),Color("f4ca7f"))

func doorway_detail(x: float,z: float,side: int) -> void:
	for edge in [-2.5,2.5]:
		var pz: float = z+edge
		block(self,Vector3(x,0.85,pz),Vector3(0.56,1.7,0.23),Color("344b5f"))
		block(self,Vector3(x,1.73,pz),Vector3(0.65,0.18,0.34),Color("3c5874"))
		light_strip(Vector3(x-side*0.32,1.2,pz),Vector3(0.075,0.28,0.16),Color("ff5256"))
		light_strip(Vector3(x,1.84,pz),Vector3(0.30,0.025,0.18),Color("f44340"))
		for stripe in range(3):
			var stripe_mesh := block(self,Vector3(x-side*0.64,0.048,pz+(stripe-1)*0.28),Vector3(0.52,0.012,0.10),Color("d4a632"))
			stripe_mesh.rotation.y = deg_to_rad(35.0*side)
	light_strip(Vector3(x-side*0.26,1.44,z-6.5),Vector3(0.08,0.10,1.8),Color("53c9f8"))

func bed(x: float,z: float) -> void:
	for dx in [-0.52,0.52]:
		for dz in [-0.9,0.9]:
			sphere(self,Vector3(x+dx,0.15,z+dz),Vector3(0.25,0.25,0.25),Color("283642"))
	block(self,Vector3(x,0.35,z),Vector3(1.25,0.7,2.4),Color("95a8b8"),true)
	block(self,Vector3(x,0.69,z),Vector3(1.20,0.14,2.22),Color("e4eaf0"))
	block(self,Vector3(x,0.81,z+0.23),Vector3(1.13,0.18,1.62),Color("225b9c"))
	block(self,Vector3(x,0.94,z-0.73),Vector3(0.94,0.18,0.55),Color("cdd7df"))
	for dz in [-1.19,1.19]:
		block(self,Vector3(x,0.88,z+dz),Vector3(1.3,0.65,0.12),Color("c2d0d9"))
	for dx in [-0.65,0.65]:
		block(self,Vector3(x+dx,1.01,z+0.32),Vector3(0.06,0.07,1.1),Color("c7d4dc"))
	block(self,Vector3(x+1.0,0.6,z-0.8),Vector3(0.5,1.2,0.5),Color("8b9eac"),true)
	block(self,Vector3(x+1.0,1.27,z-0.8),Vector3(0.60,0.4,0.38),Color("213340"))
	light_strip(Vector3(x+1.0,1.48,z-0.8),Vector3(0.48,0.025,0.26),Color("307d70"))
	for n in range(3):
		light_strip(Vector3(x+0.86+n*0.14,1.50,z-0.8),Vector3(0.055,0.015,0.11+0.04*(n%2)),Color("87f7b1"))

func floor_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = world_pos.xz;
	vec2 cell = floor(p / 2.0);
	vec2 uv = fract(p / 2.0);
	float variation = fract(sin(dot(cell, vec2(12.9898,78.233))) * 43758.5453);
	vec3 base = mix(vec3(0.23,0.28,0.34),vec3(0.38,0.43,0.49),variation*0.48);
	float grout = smoothstep(0.003,0.012,min(min(uv.x,1.0-uv.x),min(uv.y,1.0-uv.y)));
	float scratch = pow(max(0.0,sin(p.x*9.0+p.y*7.0+sin(p.y*2.1)*2.5)),48.0);
	base += vec3(0.025,0.03,0.035)*scratch;
	base = mix(base*0.68,base,grout);
	// Stylized baked ceiling-light reflections, inexpensive on mobile.
	vec2 q = fract((p + vec2(2.0,0.0))/vec2(8.0,10.0))-0.5;
	vec2 a = abs(q);
	float core = (1.0-smoothstep(0.045,0.075,a.x))*(1.0-smoothstep(0.09,0.14,a.y));
	float halo = exp(-a.x*a.x*55.0-a.y*a.y*30.0);
	float reflection = core*0.55+halo*0.30;
	ALBEDO = base + vec3(0.18,0.24,0.31)*reflection;
	ROUGHNESS = 0.32;
	METALLIC = 0.06;
	SPECULAR = 0.45;
}
"""
	var m := ShaderMaterial.new()
	m.shader = shader
	return m

func plant(x: float,z: float) -> void:
	if imported_prop("res://assets/models/plant.glb",self,Vector3(x,0,z),1.35)!=null:
		block(self,Vector3(x,0.28,z),Vector3(0.62,0.56,0.62),Color("526479"),true).hide()
		return
	block(self,Vector3(x,0.28,z),Vector3(0.8,0.56,0.8),Color("8b9ca8"),true)
	block(self,Vector3(x,0.57,z),Vector3(0.62,0.045,0.62),Color("463e34"))
	for n in range(5):
		var angle := float(n)*TAU/5.0
		var leaf := sphere(self,Vector3(x+cos(angle)*0.24,0.84,z+sin(angle)*0.24),Vector3(0.30,0.73,0.26),Color("427e41") if n%2 else Color("70a64b"))
		leaf.rotation = Vector3(sin(angle)*0.55,0,-cos(angle)*0.55)
	sphere(self,Vector3(x,1.05,z),Vector3(0.27,0.70,0.26),Color("639a47"))

func cylinder_prop(pos: Vector3, radius: float, height: float, color: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var key := "cylinder_%s_%s" % [radius,height]
	if not mesh_cache.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius
		mesh.bottom_radius = radius
		mesh.height = height
		mesh.radial_segments = 12
		mesh.rings = 1
		mesh_cache[key] = mesh
	part.mesh = mesh_cache[key]
	part.material_override = mat(color)
	add_child(part)
	part.position = pos
	return part

func hospital_sign(pos: Vector3,text: String) -> void:
	var sign := block(self,pos,Vector3(2.4,0.075,0.94),Color("243d58"))
	sign.rotation.y = 0.0
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = 0.008
	label.modulate = Color("e3efff")
	label.outline_size = 2
	label.rotation_degrees.x = -90.0
	add_child(label)
	label.position = pos+Vector3(0,0.053,0)

func medicine_cart(x: float,z: float) -> void:
	for dx in [-0.48,0.48]:
		for dz in [-0.28,0.28]:
			sphere(self,Vector3(x+dx,0.15,z+dz),Vector3(0.19,0.19,0.19),Color("293440"))
	block(self,Vector3(x,0.62,z),Vector3(1.16,0.94,0.74),Color("8293a2"),true)
	for y in [0.36,0.64,0.92]:
		block(self,Vector3(x,y,z+0.38),Vector3(1.04,0.21,0.035),Color("c0cbd2"))
		block(self,Vector3(x,y+0.025,z+0.42),Vector3(0.30,0.05,0.05),Color("425367"))
	block(self,Vector3(x,1.14,z),Vector3(1.24,0.11,0.83),Color("b8c9d4"))
	for n in range(3):
		cylinder_prop(Vector3(x-0.38+n*0.21,1.29,z-0.13),0.075,0.22,Color("98c5d5") if n%2==0 else Color("d4e4df"))
		cylinder_prop(Vector3(x-0.38+n*0.21,1.43,z-0.13),0.059,0.065,Color("e3e7e9"))
	block(self,Vector3(x+0.37,1.25,z+0.15),Vector3(0.28,0.12,0.26),Color("306691"))

func safety_props(side: int,z: float) -> void:
	var x := float(side)*10.55
	block(self,Vector3(x,0.42,z),Vector3(0.57,0.84,0.60),Color("c0a13d"),true)
	block(self,Vector3(x,0.87,z),Vector3(0.65,0.15,0.67),Color("e4c455"))
	block(self,Vector3(x,0.96,z),Vector3(0.25,0.035,0.28),Color("4d4938"))
	var ext_x := float(side)*10.39
	cylinder_prop(Vector3(ext_x,0.91,z+2.0),0.15,0.64,Color("ae292c"))
	cylinder_prop(Vector3(ext_x,1.25,z+2.0),0.08,0.14,Color("262e37"))
	block(self,Vector3(ext_x,1.33,z+2.0),Vector3(0.20,0.045,0.07),Color("222d36"))

func build_hospital() -> void:
	block(self,Vector3(0,-0.17,0),Vector3(48,0.3,100),Color("a9a49b"),true)
	# One continuous shader-driven floor, no per-tile draw calls.
	var floor_visual := block(self,Vector3(0,0.012,0),Vector3(47.5,0.035,99.5),Color("8a9aa7"))
	floor_visual.material_override = floor_material()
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
			if stage==1:
				bed(side*15,z-5)
				bed(side*20,z+5)
				medicine_cart(side*21.8,z-4.6)
			else:
				zone_room(side,z)
			safety_props(side,z+7.0)
			hospital_sign(Vector3(side*12.0,0.065,z+2.0),("WARD" if stage==1 else ["","LAB","DRAIN","CELL","CORE"][stage-1])+" %02d" % int((z+60)/20))
			spawn_points.append(Vector3(side*17,0,z+1))
			block(self,Vector3(side*12,0.6,z+6),Vector3(0.9,1.2,1.1),Color("a6c7d5"),true)
			doorway_detail(x,z+1.5,side)
			await get_tree().process_frame
		spawn_points.append(Vector3(0,0,z))
		if is_instance_valid(loading_label): loading_label.text = "BUILDING SECTOR  %d%%" % int((z+60)*0.65)
		await get_tree().process_frame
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
			plant(px,z)
			block(self,Vector3(side*13,0.65,z+2),Vector3(1.5,1.3,0.65),Color("8c9dab"),true)
			block(self,Vector3(side*13,1.32,z+2),Vector3(1.55,0.08,0.7),Color("c4d1db"))
			for shelf in [0.45,0.9]:
				block(self,Vector3(side*13, shelf,z+2.34),Vector3(1.35,0.06,0.05),Color("526a75"))
				block(self,Vector3(side*13,shelf+0.13,z+2.37),Vector3(0.32,0.05,0.05),Color("d4e1e8"))
			await get_tree().process_frame

# Reusable rounded stylized parts, shared primitive meshes and materials.
func rounded(parent: Node3D, pos: Vector3, size: Vector3, color: Color, tilt: float = 0.0) -> MeshInstance3D:
	var part := sphere(parent,pos,size,color)
	part.rotation.x = tilt
	return part

func actor_shadow(body: Node3D, radius: float) -> void:
	if actor_shadow_material == null:
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	float d = length(UV-vec2(0.5))*2.0;
	ALBEDO = vec3(0.055,0.075,0.10);
	ALPHA = (1.0-smoothstep(0.22,1.0,d))*0.44;
}
"""
		actor_shadow_material = ShaderMaterial.new()
		actor_shadow_material.shader = shader
	var shadow := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(radius*2.0,radius*2.0)
	shadow.mesh = mesh
	shadow.material_override = actor_shadow_material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(shadow)
	shadow.position = Vector3(0,0.04,0.10)

func make_actor(is_enemy: bool, pos: Vector3, kind := 0) -> CharacterBody3D:
	if is_enemy: return make_creature(pos,kind)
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
	var shirt := Color("2454a0") if is_enemy else Color("344859")
	var skin := Color("729b27") if is_enemy else Color("bf9268")
	var pants := Color("27394c") if is_enemy else Color("303b40")
	var shoe := Color("202833")
	if kind == 1: shirt = Color("bb5929")
	if kind == 2: shirt = Color("77469c")
	# Torso with layered shoulders and waistband.
	rounded(v,Vector3(0,0.78,0.01),Vector3(0.69,0.55,0.50),pants)
	rounded(v,Vector3(0,1.02,0),Vector3(0.90,0.82,0.66),shirt)
	rounded(v,Vector3(0,1.32,0),Vector3(0.32,0.34,0.31),skin)
	rounded(v,Vector3(0,1.59,-0.035),Vector3(0.88,0.90,0.83),skin)
	if is_enemy:
		rounded(v,Vector3(0,1.43,-0.24),Vector3(0.56,0.34,0.48),Color("5e8126"))
		rounded(v,Vector3(0,1.45,-0.43),Vector3(0.29,0.15,0.07),Color("283c20"))
		for side in [-1,1]:
			rounded(v,Vector3(side*0.18,1.67,-0.405),Vector3(0.25,0.20,0.12),Color("405523"))
			var eye := rounded(v,Vector3(side*0.18,1.68,-0.462),Vector3(0.14,0.085,0.065),Color("ffdf65"))
			eye.material_override = luminous(Color("e3ca4c"))
			var brow := rounded(v,Vector3(side*0.18,1.77,-0.40),Vector3(0.26,0.10,0.15),Color("537022"))
			brow.rotation.z = side*0.22
	else:
		rounded(v,Vector3(0,1.72,0.015),Vector3(0.94,0.78,0.94),Color("263747"))
		rounded(v,Vector3(0,1.61,-0.37),Vector3(0.68,0.20,0.22),Color("1c2b36"))
		rounded(v,Vector3(0,1.00,0.12),Vector3(0.95,0.74,0.64),Color("887344"))
		block(v,Vector3(0,0.95,0.43),Vector3(0.66,0.57,0.30),Color("635538"))
		for side in [-1,1]:
			block(v,Vector3(side*0.20,0.95,0.61),Vector3(0.16,0.36,0.11),Color("9d8956"))
			block(v,Vector3(side*0.25,0.91,-0.33),Vector3(0.20,0.30,0.15),Color("a58f57"))
	for side in [-1,1]:
		# Feet and legs share a pivot; animate together.
		var leg := Node3D.new()
		leg.name = "LegL" if side == -1 else "LegR"
		v.add_child(leg)
		leg.position = Vector3(side*0.23,0.51,0)
		rounded(leg,Vector3(0,-0.17,0),Vector3(0.34,0.55,0.35),pants)
		rounded(leg,Vector3(0,-0.40,-0.09),Vector3(0.36,0.22,0.56),shoe)
		var arm := Node3D.new()
		arm.name = "ArmL" if side == -1 else "ArmR"
		v.add_child(arm)
		arm.position = Vector3(side*0.46,1.12,-0.04)
		rounded(arm,Vector3(0,0,0),Vector3(0.37,0.40,0.40),shirt)
		rounded(arm,Vector3(-side*0.035,-0.13,-0.18),Vector3(0.27,0.36,0.47),skin,0.35)
		rounded(arm,Vector3(-side*0.055,-0.15,-0.39),Vector3(0.29,0.26,0.29),skin if is_enemy else Color("25303a"))
	if not is_enemy:
		var gun := Node3D.new()
		gun.name = "Weapon"
		v.add_child(gun)
		gun.position = Vector3(0.16,1.04,-0.48)
		block(gun,Vector3(0,0,-0.14),Vector3(0.22,0.22,0.65),Color("252d38"))
		block(gun,Vector3(0,0.08,-0.18),Vector3(0.23,0.09,0.54),Color("65717a"))
		block(gun,Vector3(0,-0.17,-0.05),Vector3(0.15,0.26,0.21),Color("151d26"))
		block(gun,Vector3(0,0,-0.62),Vector3(0.12,0.12,0.46),Color("19232e"))
		block(gun,Vector3(0,0,-0.85),Vector3(0.17,0.17,0.13),Color("3c4953"))
		block(gun,Vector3(0,0.16,-0.26),Vector3(0.12,0.12,0.15),Color("182633"))
	else:
		body.set_meta("hp", 180.0 if kind == 2 else (40.0 if kind == 1 else 60.0))
		body.set_meta("speed", 2.0 if kind == 2 else (5.2 if kind == 1 else 3.1))
		body.set_meta("kind",kind)
		v.set_meta("enemy",true)
		if kind == 2: v.scale = Vector3(1.7,1.7,1.7)
	actor_shadow(body,0.99 if kind == 2 else 0.72)
	return body

# Creature art: shared low-poly rounded segments, animated joints and visible health.
func segment(parent: Node3D, a: Vector3, b: Vector3, width: float, color: Color) -> MeshInstance3D:
	var delta := b-a
	var m := sphere(parent,(a+b)*0.5,Vector3(width,delta.length()+width*0.42,width),color)
	if delta.length()>0.001:
		m.basis = Basis(Quaternion(Vector3.UP,delta.normalized())).scaled_local(Vector3(width,delta.length()+width*0.42,width))
	return m

func creature_eyes(v: Node3D, y: float,z: float, spacing: float,color: Color) -> void:
	for side in [-1,1]:
		var eye := sphere(v,Vector3(side*spacing,y,z),Vector3(0.15,0.12,0.12),color)
		eye.material_override = luminous(color)

func insect_legs(v: Node3D, color: Color, wide: float, tall: float) -> void:
	for side in [-1,1]:
		for n in range(4):
			var pivot := Node3D.new()
			pivot.name = "Step_%d_%d" % [side,n]
			v.add_child(pivot)
			pivot.position = Vector3(side*0.30,0.49,0.36-n*0.25)
			var knee := Vector3(side*wide*0.67,tall,(1.5-n)*0.23)
			var foot := Vector3(side*wide,-0.43,(1.5-n)*0.37)
			segment(pivot,Vector3.ZERO,knee,0.15,color)
			segment(pivot,knee,foot,0.11,color)
			sphere(pivot,knee,Vector3(0.18,0.18,0.18),color)

func spider_model(v: Node3D, variant: int) -> void:
	var shell := Color("292b36") if variant == 0 else Color("663692")
	var accent := Color("dba635") if variant == 0 else Color("c08aff")
	insect_legs(v,shell,0.83,0.28)
	sphere(v,Vector3(0,0.62,0.37),Vector3(0.95,0.81,1.23),shell)
	sphere(v,Vector3(0,0.58,-0.28),Vector3(0.68,0.59,0.74),shell)
	for side in [-1,1]:
		rounded(v,Vector3(side*0.23,0.98,0.40),Vector3(0.15,0.07,0.82),accent)
		segment(v,Vector3(side*0.16,0.46,-0.55),Vector3(side*0.29,0.25,-0.80),0.16,shell)
	creature_eyes(v,0.76,-0.59,0.16,accent)

func scorpion_model(v: Node3D) -> void:
	var armor := Color("70402d")
	var trim := Color("c78242")
	insect_legs(v,armor,0.69,0.10)
	for n in range(4):
		sphere(v,Vector3(0,0.48,0.50-n*0.25),Vector3(0.72-0.065*n,0.47,0.46),armor if n%2 else trim)
	for side in [-1,1]:
		segment(v,Vector3(side*0.25,0.48,-0.36),Vector3(side*0.63,0.43,-0.78),0.22,armor)
		sphere(v,Vector3(side*0.65,0.43,-0.82),Vector3(0.42,0.33,0.45),trim)
		for claw in [-1,1]:
			segment(v,Vector3(side*0.65+claw*0.13,0.43,-0.93),Vector3(side*0.65+claw*0.20,0.37,-1.26),0.17,armor)
	var tail := Node3D.new()
	tail.name = "Tail"
	v.add_child(tail)
	tail.position = Vector3(0,0.48,0.66)
	var last := Vector3.ZERO
	for n in range(1,7):
		var t := float(n)*0.39
		var p := Vector3(0,sin(t)*0.88, sin(t)*0.45+cos(t)*0.58-0.58)
		segment(tail,last,p,0.28-float(n)*0.019,trim if n%2==0 else armor)
		sphere(tail,p,Vector3.ONE*(0.26-float(n)*0.018),armor)
		last = p
	segment(tail,last,last+Vector3(0,-0.21,-0.20),0.15,Color("e06443"))
	creature_eyes(v,0.66,-0.48,0.13,Color("f8a43b"))

func beast_model(v: Node3D, giant: bool) -> void:
	var skin := Color("817e79") if giant else Color("71555c")
	var spike := Color("a84742")
	sphere(v,Vector3(0,0.88,0.21),Vector3(0.92,0.90,1.49),skin)
	sphere(v,Vector3(0,0.80,-0.62),Vector3(0.67,0.60,0.76),skin)
	sphere(v,Vector3(0,0.64,-0.95),Vector3(0.47,0.26,0.42),Color("3e3034"))
	creature_eyes(v,0.99,-0.90,0.22,Color("ff7452"))
	for n in range(5):
		segment(v,Vector3(0,1.16,0.68-n*0.24),Vector3(0,1.48,0.75-n*0.24),0.19,spike)
	for side in [-1,1]:
		for n in range(2):
			var pivot := Node3D.new()
			pivot.name = "Step_%d_%d" % [side,n]
			v.add_child(pivot)
			pivot.position = Vector3(side*0.42,0.82,0.52-n*1.03)
			segment(pivot,Vector3.ZERO,Vector3(side*0.16,-0.39,0.11),0.33,skin)
			segment(pivot,Vector3(side*0.16,-0.39,0.11),Vector3(side*0.23,-0.69,-0.18),0.24,skin)
			sphere(pivot,Vector3(side*0.23,-0.70,-0.26),Vector3(0.32,0.18,0.48),Color("463338"))
	segment(v,Vector3(0,0.65,0.76),Vector3(0,0.39,1.36),0.23,skin)
	if giant:
		v.scale = Vector3.ONE*1.6

func aberration_model(v: Node3D) -> void:
	var skin := Color("829054")
	var dark := Color("684245")
	sphere(v,Vector3(0,0.73,0),Vector3(1.25,1.16,1.27),skin)
	for n in range(8):
		var a := TAU*float(n)/8.0
		var pivot := Node3D.new()
		pivot.name = "Step_1_%d" % n
		v.add_child(pivot)
		pivot.position = Vector3(cos(a)*0.41,0.45,sin(a)*0.41)
		segment(pivot,Vector3.ZERO,Vector3(cos(a)*0.38,-0.28,sin(a)*0.38),0.15,dark)
		segment(pivot,Vector3(cos(a)*0.38,-0.28,sin(a)*0.38),Vector3(cos(a)*0.60,-0.38,sin(a)*0.60),0.10,dark)
		var spot := sphere(v,Vector3(cos(a)*0.43,0.93,sin(a)*0.43),Vector3(0.21,0.19,0.21),Color("c0dc64"))
		spot.material_override = luminous(Color("b8d95e"))
	creature_eyes(v,0.91,-0.55,0.20,Color("f5dd5c"))

func bar_quad(parent: Node3D, size: Vector2,color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var key := "bar_"+str(size)
	if not mesh_cache.has(key):
		var q := QuadMesh.new()
		q.size = size
		mesh_cache[key] = q
	m.mesh = mesh_cache[key]
	var mk := "bar_mat_"+color.to_html()
	if not materials.has(mk):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.no_depth_test = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		materials[mk] = material
	m.material_override = materials[mk]
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

func make_enemy_health(body: CharacterBody3D, giant: bool) -> void:
	var bar := MeshInstance3D.new()
	bar.name = "HealthBar"
	var key := "health_quad"
	if not mesh_cache.has(key):
		var q := QuadMesh.new()
		q.size = Vector2(1.40,0.25)
		mesh_cache[key] = q
	bar.mesh = mesh_cache[key]
	if bar_shader == null:
		bar_shader = Shader.new()
		bar_shader.code = """
shader_type spatial;
render_mode unshaded, depth_test_disabled, cull_disabled, shadows_disabled;
uniform float fraction = 1.0;
void fragment() {
	vec2 uv = UV;
	vec3 c = vec3(0.055,0.065,0.085);
	if (uv.x>0.055 && uv.x<0.945 && uv.y>0.16 && uv.y<0.84) {
		c = vec3(0.15,0.17,0.21);
		if ((uv.x-0.055)/0.89 < fraction) {
			c = mix(vec3(0.64,0.025,0.045),vec3(1.0,0.15,0.19),1.0-uv.y);
		}
	}
	ALBEDO = c;
}
"""
	var m := ShaderMaterial.new()
	m.shader=bar_shader
	m.set_shader_parameter("fraction",1.0)
	bar.material_override=m
	bar.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(bar)
	bar.position=Vector3(0,2.0 if giant else 1.32,-0.94 if giant else -0.82)
	bar.rotation_degrees.x=-64.0
	if giant: bar.scale=Vector3.ONE*1.3

func update_enemy_health(body: CharacterBody3D) -> void:
	var bar: MeshInstance3D=body.get_node("HealthBar")
	var fraction:=clampf(float(body.get_meta("hp"))/float(body.get_meta("max_hp")),0.0,1.0)
	var material: ShaderMaterial=bar.material_override
	material.set_shader_parameter("fraction",fraction)

func make_creature(pos: Vector3,kind: int) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	body.collision_layer = 2
	body.collision_mask = 1 | 2 | 4
	add_child(body)
	body.position = pos
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.90 if kind==4 else 0.57
	cap.height = 2.4 if kind==4 else 1.7
	col.shape = cap
	col.position.y = 0.85
	body.add_child(col)
	var v := Node3D.new()
	v.name = "Visual"
	v.set_meta("creature",kind)
	body.add_child(v)
	match kind:
		0: make_imported_spider(v,0)
		1: scorpion_model(v)
		2: make_imported_spider(v,1)
		3: beast_model(v,false)
		4: beast_model(v,true)
		_: aberration_model(v)
	var health_values := [60.0,85.0,45.0,100.0,180.0,75.0]
	var speeds := [3.8,2.8,5.0,3.4,2.0,3.0]
	var total: float = health_values[kind]*(1.0+0.18*(stage-1))
	body.set_meta("hp",total)
	body.set_meta("max_hp",total)
	body.set_meta("ability",rng.randf_range(2.0,5.0))
	body.set_meta("route",PackedVector3Array())
	body.set_meta("knock",Vector3.ZERO)
	body.set_meta("speed",speeds[kind])
	body.set_meta("kind",kind)
	actor_shadow(body,1.24 if kind==4 else 0.93)
	make_enemy_health(body,kind==4)
	return body

func animate_creature(v: Node3D,moving: bool) -> void:
	if v.has_node("ImportedSpider"):
		var model: Node3D=v.get_node("ImportedSpider")
		var t:=float(Time.get_ticks_msec())*0.013+float(v.get_instance_id()%13)
		model.rotation.z=sin(t)*0.055 if moving else 0.0
		model.position.y=absf(sin(t))*0.07 if moving else 0.0
		return
	var phase := float(Time.get_ticks_msec())*0.014+float(v.get_instance_id()%19)*0.5
	var n := 0
	for child in v.get_children():
		if child is Node3D and String(child.name).begins_with("Step_"):
			child.rotation.y = sin(phase+float(n)*PI)*0.26 if moving else 0.0
			child.rotation.x = cos(phase+float(n)*PI)*0.12 if moving else 0.0
			n += 1
	if v.has_node("Tail"):
		v.get_node("Tail").rotation.z = sin(phase*0.37)*0.13

# Five physical sectors per chapter. No timed or random-location waves.
func sector_center(n: int) -> float:
	return 40.0-float(n-1)*20.0

func sector_exit_z(n: int) -> float:
	return sector_center(n)-10.0 if n<5 else -46.0

func setup_sector_gates() -> void:
	for n in range(1,5):
		var z := sector_exit_z(n)
		var gate := block(self,Vector3(0,0.9,z),Vector3(20.0,1.8,0.60),Color("263e50"),true)
		block(gate,Vector3(0,0.94,0),Vector3(20.05,0.12,0.68),Color("a07131"))
		for k in range(-4,5):
			var strip := block(gate,Vector3(k*2.0,0.99,0),Vector3(0.95,0.05,0.25),Color("e9aa48"))
			strip.material_override=luminous(Color("e9aa48"))
		sector_gates[n]=gate
	exit_marker=Node3D.new()
	add_child(exit_marker)
	var pad := block(exit_marker,Vector3(0,0.045,0),Vector3(3.8,0.025,1.5),Color("3cbb92"))
	pad.material_override=luminous(Color("3cbb92"))
	for side in [-1,1]:
		var arrow := block(exit_marker,Vector3(side*0.38,0.07,0.0),Vector3(0.13,0.025,0.95),Color("e4fff2"))
		arrow.rotation.y=side*0.60
	exit_label=Label3D.new()
	exit_label.font_size=50
	exit_label.pixel_size=0.014
	exit_label.outline_size=5
	exit_label.modulate=Color("92ffd5")
	exit_label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	exit_label.no_depth_test=true
	exit_marker.add_child(exit_label)
	exit_label.position=Vector3(0,1.0,0)
	exit_marker.hide()

func valid_sector_spawn(wanted: Vector3,anchor: Vector3) -> Vector3:
	var center := sector_center(wave)
	var cell: Vector2i=systems.nearest_cell(wanted)
	var candidate:=Vector3(cell.x,0,cell.y)
	if absf(candidate.z-center)<9.0 and not systems.grid.is_point_solid(cell) and systems.route(anchor,candidate).size()>0:
		return candidate
	# Deterministic fallback to a connected central corridor tile.
	for dz in [6,-6,3,-3,0]:
		for x in [-7,7,-4,4,0]:
			var p:=Vector3(x,0,center+dz)
			var c: Vector2i=systems.nearest_cell(p)
			var q:=Vector3(c.x,0,c.y)
			if absf(q.z-center)<9.0 and not systems.grid.is_point_solid(c) and systems.route(anchor,q).size()>0:
				return q
	return anchor

func spawn_sector() -> void:
	sector_cleared=false
	exit_marker.hide()
	var z:=sector_center(wave)
	var anchor:=Vector3(0,0,z+5.0)
	var slots: Array[Vector3] = [Vector3(-6,0,z-4),Vector3(6,0,z-5),Vector3(-16,0,z+1),Vector3(16,0,z+1),Vector3(-20,0,z+4),Vector3(20,0,z+4),Vector3(5,0,z+3),Vector3(-5,0,z+3),Vector3(0,0,z-7),Vector3(17,0,z-4),Vector3(-17,0,z-4),Vector3(7,0,z-7)]
	var count:=mini(slots.size(),5+wave+int((stage-1)/2))
	for n in range(count):
		var p:=valid_sector_spawn(slots[n],anchor)
		var kind:=int((n+wave+stage)%mini(6,2+wave))
		if wave==5 and n==0:
			var boss_kind: int=[4,2,1,5,4][stage-1]
			var boss:=make_creature(p,boss_kind)
			boss.set_meta("boss",true)
			boss.set_meta("hp",420.0+stage*100.0)
			boss.set_meta("max_hp",420.0+stage*100.0)
			boss.get_node("Visual").scale*=1.5
			var shape: CollisionShape3D=boss.get_child(0) as CollisionShape3D
			var capsule: CapsuleShape3D=shape.shape as CapsuleShape3D
			capsule.radius=1.0
			capsule.height=2.5
			var bar: MeshInstance3D=boss.get_node("HealthBar")
			bar.position=Vector3(0,2.1,-1.3)
			bar.scale=Vector3.ONE*1.55
			enemies.append(boss)
			systems.play("boss")
		else:
			enemies.append(make_creature(p,kind))
	message.text="AREA %d / 5 • %s" % [wave,SECTOR_NAMES[stage-1][wave-1]]
	objective_label.text="CLEAR THE AREA  •  %d REMAINING" % enemies.size()
	print("WARD13: area ",wave," enemies ",enemies.size())

func update_sector(dt: float) -> void:
	if mode!="run": return
	# Eliminate invalid references without losing legitimate enemies.
	for i in range(enemies.size()-1,-1,-1):
		if not is_instance_valid(enemies[i]) or enemies[i].is_queued_for_deletion():
			enemies.remove_at(i)
	if not sector_cleared and enemies.is_empty():
		sector_cleared=true
		if sector_gates.has(wave):
			var gate: Node3D=sector_gates[wave]
			gate.queue_free()
			sector_gates.erase(wave)
			navigation_dirty=true
		reserve+=mag_size()*2
		run_credits+=25
		exit_marker.position=Vector3(0,0,sector_exit_z(wave))
		exit_label.text="NEXT AREA" if wave<5 else "EXTRACTION"
		exit_marker.show()
		systems.play("upgrade")
		burst(exit_marker.position+Vector3.UP,Color("83ffd2"),8)
	if sector_cleared:
		message.text="AREA %d / 5  •  SECURED" % wave
		objective_label.text="GO NORTH  /  %s  /  %dm" % ["NEXT AREA" if wave<5 else "EXTRACTION",roundi(player.position.distance_to(exit_marker.position))]
		if wave<5 and player.position.z<sector_exit_z(wave)-2.0:
			wave+=1
			spawn_sector()
		elif wave==5 and player.position.distance_to(exit_marker.position)<2.8:
			finish(true)
		return
	objective_clock-=dt
	if objective_clock>0.0: return
	objective_clock=0.20
	message.text="AREA %d / 5 • %s" % [wave,SECTOR_NAMES[stage-1][wave-1]]
	var nearest: CharacterBody3D=null
	var best:=INF
	for enemy in enemies:
		var distance:=enemy.position.distance_to(player.position)
		if distance<best:
			best=distance
			nearest=enemy
	if nearest!=null:
		var d:=nearest.position-player.position
		var compass:=["N","NE","E","SE","S","SW","W","NW"]
		var index:=posmod(roundi(atan2(d.x,-d.z)/(PI/4.0)),8)
		objective_label.text="%d LEFT  •  NEAREST %s %dm" % [enemies.size(),compass[index],roundi(best)]

func clear_line(a: Vector3,b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a+Vector3.UP,b+Vector3.UP,1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# Auto fire only when the manually aimed direction meets a visible enemy.
func enemy_hit(direction: Vector3) -> Dictionary:
	var origin := player.position+Vector3.UP
	var query := PhysicsRayQueryParameters3D.create(origin,origin+direction*weapon_range(),3)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty(): return {}
	if not enemies.has(hit["collider"]): return {}
	return hit

func auto_fire_target() -> Dictionary:
	var direct := enemy_hit(facing)
	if not direct.is_empty():
		return {"direction":facing,"hit":direct}
	var best := aim_assist_angle
	var result: Dictionary = {}
	for enemy in enemies:
		var delta: Vector3 = enemy.position-player.position
		if delta.length()>weapon_range() or delta.length()<0.01: continue
		var direction := delta.normalized()
		var angle := facing.angle_to(direction)
		if angle>=best: continue
		var hit := enemy_hit(direction)
		if hit.is_empty(): continue
		best = angle
		result = {"direction":direction,"hit":hit}
	return result

func fire_at(shot_direction: Vector3, hit: Dictionary) -> void:
	var w: Dictionary = WEAPONS[equipped]
	ammo -= 1
	cooldown = float(w["delay"])/rate_mult
	systems.play(str(w["sound"]))
	var tint := Color(str(w["color"]))
	shooting_pose=0.25
	var origin := player.position+Vector3.UP
	var muzzle := origin+shot_direction*0.72
	var impact: Vector3 = hit["position"]
	var target: CharacterBody3D = hit["collider"]
	var damage := float(w["damage"])*damage_mult*(1.0+0.15*int(profile["levels"][equipped]))
	shot_fx(muzzle,impact,tint)
	var flash := sphere(self,muzzle,Vector3(0.35,0.28,0.75),tint)
	flash.material_override = luminous(tint)
	flash.rotation.y = atan2(-shot_direction.x,-shot_direction.z)
	effects.append([flash,0.09])
	var gun: Node3D = hero.get_node("Weapon")
	gun.position.z = -0.35
	create_tween().tween_property(gun,"position:z",-0.48,0.10)
	var shell := block(self,player.position+Vector3(0.48,0.9,0),Vector3(0.08,0.08,0.18),Color("c3a35a"))
	create_tween().tween_property(shell,"position",shell.position+Vector3(0.55,-0.83,0.32),0.28)
	effects.append([shell,0.8])
	match equipped:
		2:
			var hits: Dictionary = {}
			for n in range(-2,3):
				var d := shot_direction.rotated(Vector3.UP,float(n)*0.11)
				var pellet := enemy_hit(d)
				if not pellet.is_empty():
					shot_fx(muzzle,pellet["position"],tint)
					var victim: CharacterBody3D = pellet["collider"]
					hits[victim] = float(hits.get(victim,0.0))+damage
			for victim in hits: damage_enemy(victim,float(hits[victim]))
		3,4:
			damage_enemy(target,damage)
		5:
			for victim in enemies.duplicate():
				var delta: Vector3 = victim.position-player.position
				if delta.length()<weapon_range() and shot_direction.dot(delta.normalized())>0.988 and clear_line(player.position,victim.position):
					damage_enemy(victim,damage)
		6:
			explosion(impact,damage,3.1,tint)
		_:
			damage_enemy(target,damage)
	if explosive and equipped!=6:
		explosion(impact,damage*0.30,2.0,Color("ff9850"))

func _physics_process(dt: float) -> void:
	if ended or mode!="run": return
	if slow_time>0.0:
		slow_time -= dt
		dt *= 0.55
	var key := Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)),float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))-float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	var move := touch_move if touch_move.length()>0.05 else key.limit_length()
	var dir := Vector3(move.x,0,move.y)
	dash_time = maxf(0,dash_time-dt)
	dash_cooldown = maxf(0,dash_cooldown-dt)
	player.velocity = dir * (11.0 if dash_time>0 else 6.2)*speed_mult
	player.move_and_slide()
	var travel_speed:=player.get_real_velocity().length()
	if travel_speed>0.4:
		step_distance+=travel_speed*dt
		if step_distance>=1.7:
			step_distance=fmod(step_distance,1.7)
			systems.play("footstep",-28.0)
	else: step_distance=0.0
	if navigation_dirty:
		navigation_dirty=false
		refresh_navigation()
	# Twin stick aim: shortest-arc smoothing, independent of movement.
	aim_yaw = lerp_angle(aim_yaw,target_yaw,1.0-exp(-32.0*dt))
	facing = Vector3(-sin(aim_yaw),0,-cos(aim_yaw))
	hero.rotation.y = aim_yaw
	shooting_pose=maxf(0.0,shooting_pose-dt)
	animate_legs(hero,dir.length()>0.05)
	update_hero_animation(travel_speed>0.4)
	# Fixed overhead camera: follows only player translation, never aim input.
	camera.position = player.position + Vector3(0,35,17.07)
	cooldown = maxf(0,cooldown-dt)
	if reload_time>0:
		reload_time -= dt
		if reload_time<=0:
			var n := mini(mag_size()-ammo,reserve)
			ammo += n
			reserve -= n
	elif ammo == 0: reload()
	update_creatures(dt)
	update_exploration(dt)
	update_pickups(dt)
	update_hazards(dt)
	if hp>0 and mode=="run" and not sector_cleared and cooldown<=0 and reload_time<=0 and ammo>0:
		var shot: Dictionary = auto_fire_target()
		if not shot.is_empty():
			fire_at(shot["direction"],shot["hit"])
	for i in range(effects.size()-1,-1,-1):
		effects[i][1] -= dt
		if effects[i][1]<=0:
			effects[i][0].queue_free()
			effects.remove_at(i)
	if hp<=0 and mode=="run": finish(false)
	update_sector(dt)
	hud.text = "HP %d  •  KILLS %d\nAMMO %d / %d    MED %d" % [maxi(0,int(hp)),kills,ammo,reserve,medkits]
	hp_bar.max_value = max_hp
	hp_bar.value = maxf(0.0,hp)
	status_label.text = "%s  •  LV %d  •  +%d CR" % [WEAPONS[equipped]["name"],run_level,run_credits]
	xp_bar.max_value = xp_needed()
	xp_bar.value = xp
	if notice_time>0:
		notice_time -= dt
		if not sector_cleared: message.text = arena_notice
	

func animate_legs(v: Node3D, moving: bool) -> void:
	if v==hero and is_instance_valid(hero_model): return
	if v.has_meta("creature"):
		animate_creature(v,moving)
		return
	var phase := Time.get_ticks_msec()*0.013 + float(v.get_instance_id()%13)*0.4
	var swing := sin(phase)*0.55 if moving else 0.0
	var left: Node3D = v.get_node("LegL")
	var right: Node3D = v.get_node("LegR")
	left.rotation.x = swing
	right.rotation.x = -swing
	if v.has_meta("enemy"):
		v.get_node("ArmL").rotation.x = -swing*0.24
		v.get_node("ArmR").rotation.x = swing*0.24
		v.position.y = absf(sin(phase))*0.045 if moving else 0.0
	else:
		v.position.y = absf(sin(phase))*0.032 if moving else 0.0

func reload() -> void:
	if reload_time<=0 and ammo<mag_size() and reserve>0 and mode=="run":
		reload_time = 1.1
		systems.play("reload")

func heal() -> void:
	if medkits>0 and hp<max_hp and not ended and mode=="run":
		medkits -= 1
		hp = minf(max_hp,hp+45)
		systems.play("heal")
		burst(player.position+Vector3.UP,Color("6dff9e"),8)

func finish(win: bool) -> void:
	if ended: return
	ended = true
	mode = "result"
	profile["credits"] = int(profile["credits"])+run_credits+(120*stage if win else 0)
	profile["best"] = maxi(int(profile["best"]),kills)
	if win: profile["unlocked"] = maxi(int(profile["unlocked"]),mini(5,stage+1))
	save_profile()
	systems.play("win" if win else "lose")
	show_result(win)

func ui_style(fill: Color, edge: Color, radius: int = 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(2)
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0.04,0.08,0.12,0.38)
	style.shadow_size = 5
	style.shadow_offset = Vector2(0,3)
	return style

func hud_panel(root: Control, pos: Vector2, dimensions: Vector2, fill: Color, edge: Color) -> Panel:
	var p := Panel.new()
	root.add_child(p)
	p.position = pos
	p.size = dimensions
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel",ui_style(fill,edge))
	return p

func build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	layer.add_child(root)
	root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interface_root = root
	var stats := hud_panel(root,Vector2(18,20),Vector2(340,96),Color("172b3be8"),Color("4e90aa"))
	hud = Label.new()
	stats.add_child(hud)
	hud.position = Vector2(13,7)
	hud.layout_direction = Control.LAYOUT_DIRECTION_LTR
	hud.add_theme_font_size_override("font_size",22)
	hud.add_theme_color_override("font_color",Color("f4f7fa"))
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar = ProgressBar.new()
	stats.add_child(hp_bar)
	hp_bar.position = Vector2(13,72)
	hp_bar.size = Vector2(314,12)
	hp_bar.max_value = 100.0
	hp_bar.value = 100.0
	hp_bar.show_percentage = false
	hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_bar.add_theme_stylebox_override("background",ui_style(Color("101b27"),Color("405267"),5))
	hp_bar.add_theme_stylebox_override("fill",ui_style(Color("6aca59"),Color("8bf17a"),5))
	var wave_panel := hud_panel(root,Vector2(18,125),Vector2(340,48),Color("81333bea"),Color("e26a65"))
	message = Label.new()
	wave_panel.add_child(message)
	message.position = Vector2(10,4)
	message.size = Vector2(320,40)
	message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message.layout_direction = Control.LAYOUT_DIRECTION_LTR
	message.add_theme_font_size_override("font_size",17)
	message.add_theme_color_override("font_color",Color.WHITE)
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		var edge := Color("83cb69") if item == "HEAL" else (Color("e9bc56") if item == "DASH" else Color("54b9ec"))
		b.add_theme_stylebox_override("normal",ui_style(Color("1c2c3de8"),edge))
		b.add_theme_stylebox_override("pressed",ui_style(edge.darkened(0.55),edge.lightened(0.25)))
		b.add_theme_stylebox_override("hover",ui_style(Color("2d4050"),edge))
		b.add_theme_color_override("font_color",Color.WHITE)
		controls.add_child(b)
		action_buttons.append(b)
		if item == "HEAL": b.pressed.connect(heal)
		elif item == "DASH": b.pressed.connect(dash)
		else: b.pressed.connect(reload)
	var info := hud_panel(root,Vector2(18,180),Vector2(455,80),Color("172b3be8"),Color("4e90aa"))
	status_label = Label.new()
	info.add_child(status_label)
	status_label.position = Vector2(10,4)
	status_label.add_theme_font_size_override("font_size",18)
	status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xp_bar = ProgressBar.new()
	info.add_child(xp_bar)
	xp_bar.position = Vector2(10,32)
	xp_bar.size = Vector2(435,10)
	xp_bar.show_percentage = false
	xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_label=Label.new()
	info.add_child(objective_label)
	objective_label.position=Vector2(10,48)
	objective_label.add_theme_font_size_override("font_size",18)
	objective_label.add_theme_color_override("font_color",Color("9cf1d1"))
	objective_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	xp_bar.add_theme_stylebox_override("background",ui_style(Color("101b27"),Color("405267"),4))
	xp_bar.add_theme_stylebox_override("fill",ui_style(Color("58b9fa"),Color("8bdbff"),4))
	var pause_button := Button.new()
	root.add_child(pause_button)
	pause_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pause_button.offset_left=-112
	pause_button.offset_right=-18
	pause_button.offset_top=92
	pause_button.offset_bottom=148
	pause_button.text="PAUSE"
	pause_button.add_theme_font_size_override("font_size",19)
	pause_button.add_theme_stylebox_override("normal",ui_style(Color("20364c"),Color("7d9cb4")))
	pause_button.pressed.connect(show_pause)
	action_buttons.append(pause_button)
	make_pad(root,"MOVE",Vector2(0.0,1.0),Vector2(28,-205),Color("367b99"))
	pads["MOVE"].hide()
	make_pad(root,"AIM",Vector2(1.0,1.0),Vector2(-182,-205),Color("49758d"))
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
	style.bg_color = Color("233f5a85")
	style.set_corner_radius_all(75)
	style.set_border_width_all(4)
	style.border_color = Color("bdcdd9b5")
	style.shadow_color = Color("12223755")
	style.shadow_size = 9
	panel.add_theme_stylebox_override("panel",style)
	var knob := Panel.new()
	panel.add_child(knob)
	knob.size = Vector2(58,58)
	knob.position = Vector2(46,46)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ks := StyleBoxFlat.new()
	ks.bg_color = Color("506e8a")
	ks.set_corner_radius_all(29)
	ks.set_border_width_all(2)
	ks.border_color = Color("92afc5")
	knob.add_theme_stylebox_override("panel",ks)
	var label := Label.new()
	panel.add_child(label)
	label.text = title
	label.position = Vector2(0,112)
	label.size = Vector2(150,30)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",20)
	label.add_theme_color_override("font_color",Color.WHITE)
	label.add_theme_color_override("font_shadow_color",Color("1a2435"))
	label.add_theme_constant_override("shadow_offset_y",2)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pads[title] = panel
	knobs[title] = knob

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
	if ended or mode!="run" or pads.is_empty(): return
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
			elif event.position.x >= half and look_id == -1:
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
			if event.index == look_id:
				look_id = -1
				knobs["AIM"].position = Vector2(46,46)
				pads["AIM"].hide()
	elif event is InputEventScreenDrag:
		if event.index == touch_id:
			touch_move = move_vector(event.position)
		elif event.index == look_id:
			circular_aim(event.position,look_origin,"AIM")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_R: reload()
		if event.physical_keycode == KEY_H: heal()
		if event.physical_keycode == KEY_SPACE: dash()

func weapon_range() -> float:
	return float(WEAPONS[equipped]["range"])

func mag_size() -> int:
	return int(WEAPONS[equipped]["mag"])

func load_profile() -> void:
	var config := ConfigFile.new()
	if config.load("user://ward13_progress.cfg")==OK:
		for key in profile.keys(): profile[key] = config.get_value("progress",key,profile[key])
		profile["unlocked"] = clampi(int(profile["unlocked"]),1,5)
		profile["equipped"] = clampi(int(profile["equipped"]),0,6)
		if not profile["levels"] is Array or profile["levels"].size()!=7:
			profile["levels"] = [0,0,0,0,0,0,0]
	systems.set_muted(bool(profile["muted"]))

func save_profile() -> void:
	var config := ConfigFile.new()
	for key in profile.keys(): config.set_value("progress",key,profile[key])
	config.save("user://ward13_progress.cfg")

func reset_touches() -> void:
	touch_id = -1
	look_id = -1
	touch_move = Vector2.ZERO
	for key in pads:
		pads[key].hide()
		knobs[key].position = Vector2(46,46)

func make_overlay() -> VBoxContainer:
	reset_touches()
	if is_instance_valid(overlay):
		interface_root.remove_child(overlay)
		overlay.queue_free()
	overlay = Control.new()
	interface_root.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var backdrop := ColorRect.new()
	overlay.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color("091423ef")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	overlay.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left",36)
	margin.add_theme_constant_override("margin_right",36)
	margin.add_theme_constant_override("margin_top",42)
	margin.add_theme_constant_override("margin_bottom",36)
	var scroll := ScrollContainer.new()
	margin.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	scroll.add_child(box)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation",16)
	return box

func menu_label(box: VBoxContainer, value: String, size: int, tint: Color = Color.WHITE) -> Label:
	var label := Label.new()
	box.add_child(label)
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",tint)
	return label

func menu_button(box: VBoxContainer, value: String, action: Callable, color: Color = Color("61b8dc"), disabled: bool = false, height: int = 76) -> Button:
	var b := Button.new()
	box.add_child(b)
	b.text = value
	b.custom_minimum_size.y = height
	b.disabled = disabled
	b.add_theme_font_size_override("font_size",25)
	b.add_theme_stylebox_override("normal",ui_style(Color("20364c"),color,16))
	b.add_theme_stylebox_override("pressed",ui_style(color.darkened(0.60),color,16))
	b.add_theme_stylebox_override("hover",ui_style(Color("2d4d65"),color.lightened(0.18),16))
	b.add_theme_color_override("font_color",Color("f0f6fb"))
	b.add_theme_stylebox_override("disabled",ui_style(Color("1b2532"),Color("394b59"),16))
	b.pressed.connect(action)
	b.pressed.connect(func(): systems.play("click",-20.0))
	return b

func set_game_hud_visible(value: bool) -> void:
	for child in interface_root.get_children():
		if child is Control and child!=overlay:
			child.visible=value
	for key in pads: pads[key].hide()
	restart.hide()

func show_menu() -> void:
	mode="menu"
	menu_camera_active=true
	prepare_menu_scene()
	var box:=make_overlay()
	set_game_hud_visible(false)
	var backdrop: ColorRect=overlay.get_child(0)
	backdrop.color=Color("08152322")
	var margin: MarginContainer=overlay.get_child(1)
	margin.add_theme_constant_override("margin_top",40)
	box.add_theme_constant_override("separation",12)
	menu_label(box,"W A R D   /   1 3",24,Color("71d7ff"))
	menu_label(box,"CONTAINMENT",52,Color("f4f8ff"))
	menu_label(box,"OPERATION  /  NIGHTFALL",20,Color("e5b975"))
	var rule:=HSeparator.new()
	box.add_child(rule)
	var space:=Control.new()
	space.custom_minimum_size.y=460
	space.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_child(space)
	var title:=menu_label(box,"OPERATIVE  •  "+str(WEAPONS[int(profile["equipped"])]["name"]),25,Color("e9c77b"))
	menu_label(box,"CREDITS %d     •     BEST %d" % [profile["credits"],profile["best"]],22,Color("c9e1ed"))
	var play_button:=menu_button(box,"▶   START MISSION",show_stages,Color("6ce3b3"),false,96)
	menu_button(box,"ARMORY  /  WEAPON UPGRADES",show_armory,Color("eac06b"),false,82)
	menu_button(box,"SOUND: "+("OFF" if profile["muted"] else "ON"),toggle_audio,Color("78b9dc"),false,64)
	menu_label(box,"TWIN STICK  •  AUTO FIRE",17,Color("b6c8dc"))
	box.modulate.a=0.0
	var tween:=create_tween()
	tween.tween_property(box,"modulate:a",1.0,0.45)
	var pulse:=play_button.create_tween().set_loops()
	pulse.tween_property(play_button,"self_modulate",Color("c6ffe6"),0.85)
	pulse.tween_property(play_button,"self_modulate",Color.WHITE,0.85)
	var entrance:=box.create_tween().set_parallel(true)
	var delay:=0.0
	for child in box.get_children():
		if child is Button or child is Label:
			child.modulate.a=0.0
			entrance.tween_property(child,"modulate:a",1.0,0.34).set_delay(delay)
			delay+=0.055

func toggle_audio() -> void:
	profile["muted"] = not bool(profile["muted"])
	systems.set_muted(bool(profile["muted"]))
	save_profile()
	show_menu()

func show_stages() -> void:
	menu_camera_active=false
	var box := make_overlay()
	set_game_hud_visible(false)
	menu_label(box,"SELECT SECTOR",40,Color("78cde9"))
	for n in range(1,6):
		var locked := n>int(profile["unlocked"])
		menu_button(box,"%02d   %s%s" % [n,ZONES[n-1],"  /  LOCKED" if locked else ""],start_stage.bind(n),Color(ZONE_COLORS[n-1]),locked,105)
	menu_button(box,"BACK",show_menu)

func show_armory() -> void:
	menu_camera_active=false
	var box := make_overlay()
	set_game_hud_visible(false)
	menu_label(box,"ARMORY",46,Color("edc879"))
	menu_label(box,"CREDITS %d" % int(profile["credits"]),28)
	for n in range(WEAPONS.size()):
		var w: Dictionary = WEAPONS[n]
		var locked := int(w["unlock"])>int(profile["unlocked"])
		var level := int(profile["levels"][n])
		menu_label(box,"%s   /   LV %d" % [w["name"],level+1],26,Color(str(w["color"])))
		add_weapon_preview(box,n)
		menu_label(box,str(w["desc"])+" • DMG %d • MAG %d" % [int(w["damage"]*(1.0+0.15*level)),w["mag"]],20,Color("b6c8dc"))
		if locked:
			menu_button(box,"UNLOCK IN SECTOR %d" % int(w["unlock"]),show_armory,Color("687789"),true,56)
		else:
			menu_button(box,"EQUIPPED" if n==int(profile["equipped"]) else "EQUIP",equip_weapon.bind(n),Color("65bfa0"),n==int(profile["equipped"]),56)
			var cost := 80*(level+1)
			menu_button(box,"MAX LEVEL" if level>=5 else "UPGRADE  /  %d CR" % cost,upgrade_weapon.bind(n),Color("eac06b"),level>=5 or int(profile["credits"])<cost,56)
	menu_button(box,"BACK",show_menu)

func equip_weapon(n: int) -> void:
	if int(WEAPONS[n]["unlock"])>int(profile["unlocked"]): return
	profile["equipped"] = n
	save_profile()
	systems.play("click")
	show_armory()

func upgrade_weapon(n: int) -> void:
	if int(WEAPONS[n]["unlock"])>int(profile["unlocked"]): return
	var lv := int(profile["levels"][n])
	var cost := 80*(lv+1)
	if lv>=5 or int(profile["credits"])<cost: return
	profile["credits"] = int(profile["credits"])-cost
	profile["levels"][n] = lv+1
	save_profile()
	systems.play("upgrade")
	show_armory()

func start_stage(n: int) -> void:
	if n<1 or n>int(profile["unlocked"]) or mode!="menu": return
	mode="loading"
	var box := make_overlay()
	menu_label(box,"PREPARING SECTOR",40,Color("78cde9"))
	loading_label=menu_label(box,"BUILDING SECTOR  0%",26,Color("edc879"))
	menu_label(box,ZONES[n-1],23)
	await get_tree().process_frame
	await get_tree().process_frame
	print("WARD13: building sector ",n)
	stage=n
	menu_camera_active=false
	if is_instance_valid(menu_model): menu_model.hide()
	if is_instance_valid(menu_set): menu_set.hide()
	player.show()
	camera.size=21.5
	camera.rotation_degrees=Vector3(-64,0,0)
	camera.position=player.position+Vector3(0,35,17.07)
	if light!=null: light.light_energy=0.86
	for lamp in menu_lights: lamp.hide()
	equipped=clampi(int(profile["equipped"]),0,WEAPONS.size()-1)
	if int(WEAPONS[equipped]["unlock"])>int(profile["unlocked"]): equipped=0
	ammo=mag_size()
	reserve=mag_size()*6
	building_map=true
	await build_hospital()
	building_map=false
	loading_label.text="PREPARING NAVIGATION"
	await get_tree().process_frame
	build_equipped_weapon()
	for side in [-1,1]:
		for z in [-37,3,43]:
			spawn_crate(Vector3(side*17,0,z))
			spawn_breakable(Vector3(side*16,0,z-2),z==3)
		await get_tree().process_frame
	setup_sector_gates()
	refresh_navigation()
	loading_label.text="DEPLOYING CREATURES"
	await get_tree().process_frame
	spawn_sector()
	await get_tree().process_frame
	set_game_hud_visible(true)
	overlay.hide()
	mode="run"
	systems.play("click")
	print("WARD13: sector ready")

func show_result(win: bool) -> void:
	var box := make_overlay()
	menu_label(box,"SECTOR SECURED" if win else "MISSION FAILED",46,Color("73e7a6") if win else Color("f07976"))
	menu_label(box,"%s\nELIMINATIONS %d   /   LEVEL %d" % [ZONES[stage-1],kills,run_level],28)
	menu_label(box,"EARNED %d CR" % (run_credits+(120*stage if win else 0)),34,Color("edc879"))
	if win and stage<5:
		menu_label(box,"SECTOR %d UNLOCKED" % (stage+1),28,Color("78cde9"))
		for w in WEAPONS:
			if int(w["unlock"])==stage+1: menu_label(box,"NEW: "+str(w["name"]),24,Color("edc879"))
	menu_button(box,"RETURN TO COMMAND",func(): get_tree().reload_current_scene(),Color("68e3a6"),false,100)

func xp_needed() -> int:
	return 5+run_level*3

func offer_upgrade() -> void:
	if mode!="run" or xp<xp_needed(): return
	xp-=xp_needed()
	run_level+=1
	mode="upgrade"
	systems.play("upgrade")
	var box := make_overlay()
	menu_label(box,"LEVEL %d" % run_level,46,Color("edc879"))
	menu_label(box,"CHOOSE ONE FIELD UPGRADE",25)
	var choices := ["damage","rate","speed","armor","health","blast","supply"]
	choices.shuffle()
	for id in choices.slice(0,3):
		var title := ""
		match id:
			"damage": title="POWER CORE  /  +25% DAMAGE"
			"rate": title="RAPID FIRE  /  +20% RATE"
			"speed": title="SPRINTER  /  +15% SPEED"
			"armor": title="ARMOR  /  12% MORE RESISTANCE"
			"health": title="VITALITY  /  +25 MAX HP"
			"blast": title="BLAST ROUNDS  /  AREA DAMAGE" if not explosive else "BLAST CORE  /  +25% DAMAGE"
			"supply": title="SUPPLY DROP  /  AMMO + MEDKIT"
		menu_button(box,title,apply_upgrade.bind(id),Color("78cde9"),false,112)

func apply_upgrade(id: String) -> void:
	match id:
		"damage": damage_mult+=0.25
		"rate": rate_mult+=0.20
		"speed": speed_mult+=0.15
		"armor": armor=minf(0.60,armor+0.12)
		"health": max_hp+=25.0; hp=minf(max_hp,hp+40.0)
		"blast":
			if explosive: damage_mult+=0.25
			explosive=true
		"supply": reserve+=mag_size()*3; medkits+=1
	overlay.hide()
	mode="run"
	systems.play("click")

func dash() -> void:
	if mode!="run" or dash_cooldown>0.0: return
	dash_time=0.32
	dash_cooldown=2.0
	systems.play("dash")
	burst(player.position,Color("6dc5ef"),6)

func hurt(amount: float) -> void:
	if dash_time>0 or mode!="run": return
	hp -= amount*(1.0-armor)

func shot_fx(from: Vector3,to: Vector3,tint: Color) -> void:
	var length := from.distance_to(to)
	if length<0.05: return
	var beam := block(self,(from+to)*0.5,Vector3(0.065,0.065,1.0),tint)
	beam.material_override = luminous(tint)
	beam.look_at(to)
	beam.scale.z=length
	effects.append([beam,0.075])

func burst(pos: Vector3,tint: Color,count: int) -> void:
	for n in range(mini(count,maxi(0,120-effects.size()))):
		var p := sphere(self,pos,Vector3.ONE*rng.randf_range(0.10,0.23),tint)
		p.material_override=luminous(tint)
		var delta := Vector3(rng.randf_range(-1.0,1.0),rng.randf_range(0.1,0.8),rng.randf_range(-1.0,1.0))
		create_tween().tween_property(p,"position",pos+delta,0.22)
		effects.append([p,0.23])

func damage_number(pos: Vector3,amount: float) -> void:
	var label := Label3D.new()
	label.text=str(roundi(amount))
	label.font_size=52
	label.pixel_size=0.009
	label.modulate=Color("ffdb79")
	label.outline_size=5
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test=true
	add_child(label)
	label.position=pos+Vector3(0,1.6,0)
	var tween := create_tween()
	tween.tween_property(label,"position:y",label.position.y+1.25,0.48)
	tween.parallel().tween_property(label,"modulate:a",0.0,0.48)
	effects.append([label,0.5])

func explosion(pos: Vector3,amount: float,radius: float,tint: Color) -> void:
	burst(pos,tint,12)
	break_cover_near(pos,radius)
	var ring := cylinder_prop(Vector3(pos.x,0.045,pos.z),radius,0.025,tint)
	var material := StandardMaterial3D.new()
	material.albedo_color=Color(tint,0.27)
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.material_override=material
	effects.append([ring,0.18])
	for victim in enemies.duplicate():
		if victim.position.distance_to(Vector3(pos.x,0,pos.z))<radius and clear_line(Vector3(pos.x,0,pos.z),victim.position):
			damage_enemy(victim,amount)

func damage_enemy(target: CharacterBody3D, amount: float) -> void:
	if not is_instance_valid(target) or not enemies.has(target): return
	var health := float(target.get_meta("hp"))-amount
	target.set_meta("hp",health)
	update_enemy_health(target)
	damage_number(target.position,amount)
	burst(target.position+Vector3.UP,Color("ffbc65"),2)
	target.set_meta("knock",(target.position-player.position).normalized()*3.0)
	if health>0:
		if sound_clock<=0:
			systems.play("hit",-19.0)
			sound_clock=0.12
		return
	var p := target.position
	var kind := int(target.get_meta("kind"))
	var boss := bool(target.get_meta("boss",false))
	enemies.erase(target)
	gate_guards.erase(target)
	target.queue_free()
	kills+=1
	run_credits+=12 if boss else 2
	if kills%5==0: reserve+=mag_size()
	spawn_pickup(p,3 if boss else 1)
	burst(p+Vector3(0,0.55,0),Color("9bf176"),8 if boss else 4)
	systems.play("kill",-17.0)
	if boss:
		slow_time=0.8
		spawn_pickup(p+Vector3(1,0,0),3)
	elif kind==5 and enemies.size()<32 and not bool(target.get_meta("split_child",false)):
		for n in range(3):
			var pos := p+Vector3(cos(n*TAU/3.0),0,sin(n*TAU/3.0))*0.85
			var cell: Vector2i=systems.nearest_cell(pos)
			var child := make_creature(Vector3(cell.x,0,cell.y),2)
			child.set_meta("hp",22.0)
			child.set_meta("max_hp",22.0)
			child.set_meta("split_child",true)
			child.get_node("Visual").scale=Vector3.ONE*0.65
			enemies.append(child)

func spawn_pickup(pos: Vector3,value: int) -> void:
	var gem := block(self,pos+Vector3(0,0.38,0),Vector3.ONE*0.32,Color("55e5da"))
	gem.rotation=Vector3(0.7,0.3,0.7)
	gem.material_override=luminous(Color("58dcff"))
	pickups.append({"node":gem,"value":value})

func update_pickups(dt: float) -> void:
	for i in range(pickups.size()-1,-1,-1):
		var p: Dictionary = pickups[i]
		var gem: Node3D = p["node"]
		gem.rotation.y+=dt*3.0
		var target := player.position+Vector3(0,0.38,0)
		var distance := gem.position.distance_to(target)
		if distance<3.4: gem.position=gem.position.move_toward(target,dt*9.0)
		if distance<0.85:
			xp+=int(p["value"])
			gem.queue_free()
			pickups.remove_at(i)
			systems.play("collect",-18)
	if xp>=xp_needed() and mode=="run": offer_upgrade()

func spawn_poison(pos: Vector3) -> void:
	var patch := cylinder_prop(Vector3(pos.x,0.055,pos.z),1.7,0.03,Color("6bce4c"))
	var mat_poison := StandardMaterial3D.new()
	mat_poison.albedo_color=Color(0.32,0.9,0.14,0.40)
	mat_poison.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_poison.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	patch.material_override=mat_poison
	hazards.append({"node":patch,"time":4.2,"warning":0.7})
	systems.play("poison",-18)

func update_hazards(dt: float) -> void:
	for i in range(hazards.size()-1,-1,-1):
		var h: Dictionary=hazards[i]
		var patch: Node3D=h["node"]
		h["time"]=float(h["time"])-dt
		h["warning"]=float(h["warning"])-dt
		if float(h["warning"])<=0 and player.position.distance_to(Vector3(patch.position.x,0,patch.position.z))<1.7: hurt(dt*13.0)
		if float(h["time"])<=0:
			patch.queue_free()
			hazards.remove_at(i)

func update_creatures(dt: float) -> void:
	sound_clock=maxf(0.0,sound_clock-dt)
	ai_clock+=dt
	var count := enemies.size()
	if count==0: return
	# Re-route a bounded subset per tick; direct pursuit only with clear sight.
	for index in range(count):
		var e: CharacterBody3D=enemies[index]
		var delta: Vector3 = player.position-e.position
		var distance := delta.length()
		var d := delta.normalized()
		var clear := clear_line(e.position,player.position)
		var walkable: bool = systems.walk_clear(e.position,player.position)
		var next_route := float(e.get_meta("next_route",0.0))-dt
		if not walkable:
			if next_route<=0.0:
				e.set_meta("route",systems.route(e.position,player.position))
				next_route=rng.randf_range(0.55,0.95)
			var path: PackedVector3Array=e.get_meta("route")
			while path.size()>0 and e.position.distance_to(path[0])<0.70: path.remove_at(0)
			e.set_meta("route",path)
			d=(path[0]-e.position).normalized() if path.size()>0 else Vector3.ZERO
		e.set_meta("next_route",next_route)
		var separation := Vector3.ZERO
		for other in enemies:
			if other==e: continue
			var gap: Vector3 = e.position-other.position
			if gap.length()>0.02 and gap.length()<1.35: separation+=gap.normalized()*0.55
		var kind := int(e.get_meta("kind"))
		var ability := float(e.get_meta("ability"))-dt
		var speed := float(e.get_meta("speed"))
		var boss := bool(e.get_meta("boss",false))
		if ability<=0 and clear and distance<11.0:
			var voice: String = ["spider","scorpion","spider","beast","beast","mutant"][kind]
			systems.play(voice,-20.0)
			match kind:
				0,2:
					e.set_meta("rush",0.40)
					burst(e.position,Color("c49cf3"),4)
				1:
					spawn_poison(player.position+player.velocity*0.35)
				3,4:
					e.set_meta("rush",0.80)
					burst(e.position,Color("ff9951"),5)
				5:
					spawn_poison(e.position)
			if boss and enemies.size()<18 and int(e.get_meta("summons",0))<2:
				e.set_meta("summons",int(e.get_meta("summons",0))+1)
				for n in range(2):
					var p := e.position+Vector3((n*2-1)*1.8,0,0)
					var spawn:=valid_sector_spawn(p,Vector3(0,0,sector_center(wave)+5.0))
					enemies.append(make_creature(spawn,0))
				systems.play("boss",-17)
			ability=rng.randf_range(3.3,5.7) if not boss else 2.8
		e.set_meta("ability",ability)
		var rush := maxf(0,float(e.get_meta("rush",0.0))-dt)
		e.set_meta("rush",rush)
		if kind in [3,4] and rush>0.0 and breakable_cover.size()>0:
			break_cover_near(e.position,1.5)
		if kind==1 and clear and distance<3.0 and distance>1.2:
			d=-d*0.55
		elif kind in [0,2] and walkable and distance>4.0 and distance<9.0 and rush<=0.0:
			var flank := d.rotated(Vector3.UP,0.36 if e.get_instance_id()%2==0 else -0.36)
			if systems.walk_clear(e.position,e.position+flank*1.7): d=flank
		var knock: Vector3=e.get_meta("knock")
		e.set_meta("knock",knock.move_toward(Vector3.ZERO,dt*15.0))
		var move := (d+separation).limit_length()
		e.velocity=move*speed*(2.3 if rush>0 else 1.0)+knock if distance>1.1 else knock
		e.move_and_slide()
		# A blocked creature must never hold the mission hostage.
		var stuck:=float(e.get_meta("stuck",0.0))
		if distance>2.5 and e.get_real_velocity().length()<0.20: stuck+=dt
		else: stuck=maxf(0.0,stuck-dt*2.0)
		if stuck>5.0:
			var recovery:=recover_enemy_position(e.position)
			if recovery.distance_to(e.position)>0.5:
				e.position=recovery
				e.set_meta("next_route",0.0)
				stuck=0.0
			else:
				e.set_meta("next_route",0.0)
		e.set_meta("stuck",stuck)
		var visual: Node3D=e.get_node("Visual")
		if d.length()>0.01: visual.rotation.y=atan2(-d.x,-d.z)
		animate_legs(visual,e.velocity.length()>0.2)
		if kind in [0,2]: visual.position.y = sin(clampf(rush/0.4,0.0,1.0)*PI)*0.65
		if distance<1.45 and clear: hurt(dt*(17.0 if rush>0 else 9.0))

func zone_room(side: int,z: int) -> void:
	var tint := Color(ZONE_COLORS[stage-1])
	if stage==2 or stage==4:
		for dx in [15,20]:
			var x := float(side*dx)
			var base := cylinder_prop(Vector3(x,0.28,z-4),0.95,0.56,Color("344a57"))
			block(self,Vector3(x,0.8,z-4),Vector3(1.4,1.6,1.4),tint.darkened(0.25),true)
			var core := sphere(self,Vector3(x,1.5,z-4),Vector3(1.25,1.65,1.25),tint)
			core.material_override=luminous(tint)
			cylinder_prop(Vector3(x,2.2,z-4),0.76,0.18,Color("344a57"))
	elif stage==3:
		for dx in [15,20]:
			var x := float(side*dx)
			block(self,Vector3(x,0.42,z-4),Vector3(1.5,0.84,4.0),Color("495849"),true)
			for n in range(6):
				block(self,Vector3(x,0.87,z-5.5+n*0.54),Vector3(1.47,0.05,0.16),Color("839476"))
	else:
		for dx in [15,20]:
			var x := float(side*dx)
			block(self,Vector3(x,0.9,z-4),Vector3(1.8,1.8,2.3),Color("634d42"),true)
			light_strip(Vector3(x,1.84,z-4),Vector3(1.4,0.08,1.8),tint)
	medicine_cart(side*21.8,z+4.6)

func spawn_crate(pos: Vector3) -> void:
	var crate := block(self,pos+Vector3(0,0.40,0),Vector3(1.0,0.8,0.85),Color("ae813a"))
	block(crate,Vector3(0,0.44,0),Vector3(1.05,0.08,0.90),Color("e7bc65"))
	block(crate,Vector3(0,0.16,-0.44),Vector3(0.22,0.24,0.06),Color("4b5361"))
	destructibles.append(crate)

func update_exploration(dt: float) -> void:
	if dash_time>0.0:
		break_cover_near(player.position,1.65)
	for i in range(destructibles.size()-1,-1,-1):
		var crate: Node3D=destructibles[i]
		if player.position.distance_to(crate.position)<1.4:
			var p := crate.position
			crate.queue_free()
			destructibles.remove_at(i)
			run_credits+=15
			reserve+=mag_size()*2
			if rng.randf()<0.5: medkits+=1
			spawn_pickup(Vector3(p.x,0,p.z),2)
			burst(p,Color("e9c470"),8)
			systems.play("collect")
			arena_notice="SECRET SUPPLY CACHE"
			notice_time=2.0
	# Optional rooms remain open; sector gates alone control campaign progression.

func show_pause() -> void:
	if mode!="run": return
	mode="pause"
	var box:=make_overlay()
	menu_label(box,"MISSION PAUSED",44,Color("78cde9"))
	menu_button(box,"RESUME",resume_run,Color("68e3a6"),false,100)
	menu_button(box,"RETURN TO COMMAND",func(): finish(false),Color("eac06b"),false,90)

func resume_run() -> void:
	overlay.hide()
	mode="run"

func build_equipped_weapon() -> void:
	var gun: Node3D=hero.get_node("Weapon")
	if is_instance_valid(hero_model):
		select_model_weapon(hero_model,equipped)
		gun.hide()
		return
	for child in gun.get_children():
		gun.remove_child(child)
		child.queue_free()
	var metal:=Color("283745")
	var trim:=Color("8495a2")
	var grip:=Color("141c25")
	var tint:=Color(str(WEAPONS[equipped]["color"]))
	match equipped:
		0:
			block(gun,Vector3(0,0,-0.12),Vector3(0.22,0.22,0.44),metal)
			block(gun,Vector3(0,-0.18,0.02),Vector3(0.14,0.34,0.17),grip)
			block(gun,Vector3(0,0.09,-0.20),Vector3(0.20,0.08,0.50),trim)
		1,2:
			block(gun,Vector3(0,0,-0.10),Vector3(0.26,0.25,0.68),metal)
			block(gun,Vector3(0,-0.18,-0.07),Vector3(0.16,0.31,0.22),grip)
			block(gun,Vector3(0,0,-0.60),Vector3(0.15 if equipped==1 else 0.24,0.15,0.62),trim)
			block(gun,Vector3(0,0.16,-0.14),Vector3(0.16,0.14,0.25),grip)
		3,4,5,6:
			block(gun,Vector3(0,0,-0.20),Vector3(0.32,0.30,0.82),metal)
			block(gun,Vector3(0,-0.18,-0.05),Vector3(0.17,0.28,0.25),grip)
			var barrel:=sphere(gun,Vector3(0,0,-0.66),Vector3(0.32 if equipped!=6 else 0.50,0.32 if equipped!=6 else 0.50,0.64),trim)
			var core:=sphere(gun,Vector3(0,0,-0.92),Vector3(0.22,0.22,0.23),tint)
			core.material_override=luminous(tint)
			for side in [-1,1]:
				var stripe:=block(gun,Vector3(side*0.17,0.07,-0.22),Vector3(0.035,0.10,0.42),tint)
				stripe.material_override=luminous(tint)

func spawn_breakable(pos: Vector3,glass: bool) -> void:
	var size:=Vector3(1.15,1.15,0.42) if glass else Vector3(0.95,0.95,0.95)
	var cover:=block(self,pos+Vector3.UP*size.y*0.5,size,Color("85b7ce") if glass else Color("88765a"),true)
	if glass:
		var m:=StandardMaterial3D.new()
		m.albedo_color=Color(0.28,0.62,0.76,0.58)
		m.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness=0.22
		cover.material_override=m
		block(cover,Vector3(0,size.y*0.5,0),Vector3(size.x+0.1,0.08,size.z+0.1),Color("547282"))
	else:
		for y in [-0.31,0.31]:
			block(cover,Vector3(0,y,0),Vector3(size.x+0.03,0.1,size.z+0.03),Color("b29b72"))
	var rect:=Rect2(Vector2(pos.x-size.x*0.5,pos.z-size.z*0.5),Vector2(size.x,size.z))
	breakable_cover.append({"node":cover,"rect":rect,"glass":glass})

func refresh_navigation() -> void:
	var all_rects: Array[Rect2]=obstacles.duplicate()
	for obj in breakable_cover:
		all_rects.append(obj["rect"])
	for gate in room_gates:
		all_rects.append(Rect2(Vector2(gate.position.x-0.225,gate.position.z-2.5),Vector2(0.45,5.0)))
	for gate in sector_gates.values():
		all_rects.append(Rect2(Vector2(-10.0,gate.position.z-0.30),Vector2(20.0,0.60)))
	systems.rebuild_navigation(all_rects)
	for enemy in enemies: enemy.set_meta("next_route",0.0)

func break_cover_near(pos: Vector3,radius: float) -> void:
	var changed:=false
	for i in range(breakable_cover.size()-1,-1,-1):
		var obj: Dictionary=breakable_cover[i]
		var cover: Node3D=obj["node"]
		if cover.position.distance_to(pos)>radius: continue
		burst(cover.position,Color("a4dff4") if obj["glass"] else Color("c6a26b"),9)
		cover.queue_free()
		breakable_cover.remove_at(i)
		changed=true
		systems.play("hit")
	if changed: navigation_dirty=true

func recover_enemy_position(old_pos: Vector3) -> Vector3:
	var z:=sector_center(wave)
	var best:=old_pos
	var best_distance:=INF
	for dz in [-6,0,6]:
		for x in [-7,0,7]:
			var candidate:=Vector3(x,0,z+dz)
			var distance:=candidate.distance_to(player.position)
			if distance<4.0 or distance>=best_distance: continue
			var cell: Vector2i=systems.nearest_cell(candidate)
			if systems.grid.is_point_solid(cell): continue
			var p:=Vector3(cell.x,0,cell.y)
			if p.distance_to(player.position)<3.5: continue
			if systems.route(p,player.position).is_empty(): continue
			best=p
			best_distance=distance
	return best

# Imported skinned game character, with original animations and separate weapon meshes.
const SOLDIER_PATH = "res://assets/models/soldier.glb"
const MODEL_WEAPON_NAMES = ["AK","GrenadeLauncher","Knife_1","Knife_2","Pistol","Revolver","Revolver_Small","RocketLauncher","ShortCannon","Shotgun","Shovel","SMG","Sniper","Sniper_2"]

func model_animation(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer: return root as AnimationPlayer
	for child in root.get_children():
		var found:=model_animation(child)
		if found!=null: return found
	return null

func select_model_weapon(root: Node, slot: int) -> void:
	var selected: String=["Pistol","AK","Shotgun","SMG","AK","Sniper","RocketLauncher"][slot]
	for child in root.get_children():
		if child is MeshInstance3D:
			var name_str:=String(child.name)
			for weapon_name in MODEL_WEAPON_NAMES:
				if name_str==weapon_name:
					child.visible=name_str==selected
					break
		select_model_weapon(child,slot)

func play_model_animation(anim: AnimationPlayer, wanted: String) -> void:
	if anim==null: return
	var chosen:=StringName("")
	for name_id in anim.get_animation_list():
		var name_str:=String(name_id)
		if name_str==wanted or name_str.ends_with("/"+wanted):
			chosen=name_id
			break
	if chosen==StringName(""): return
	if anim.current_animation==chosen and anim.is_playing(): return
	var clip:=anim.get_animation(chosen)
	if clip!=null: clip.loop_mode=Animation.LOOP_LINEAR
	anim.play(chosen,0.13)

func load_soldier(parent: Node3D, slot: int) -> Node3D:
	if not ResourceLoader.exists(SOLDIER_PATH): return null
	var scene:=load(SOLDIER_PATH) as PackedScene
	if scene==null: return null
	var model:=scene.instantiate() as Node3D
	if model==null: return null
	parent.add_child(model)
	model.rotation.y=PI
	var boxes: Array[AABB]=[]
	collect_model_bounds(model,model,boxes)
	var height:=1.9
	if not boxes.is_empty():
		var bounds: AABB=boxes[0]
		for n in range(1,boxes.size()): bounds=bounds.merge(boxes[n])
		height=maxf(0.3,bounds.size.y)
	model.scale=Vector3.ONE*clampf(2.35/height,0.15,3.0)
	select_model_weapon(model,slot)
	return model

func install_hero_model() -> void:
	hero_model=load_soldier(hero,0)
	if hero_model==null: return
	for child in hero.get_children():
		if child!=hero_model and child is Node3D: child.hide()
	hero_animation=model_animation(hero_model)
	play_model_animation(hero_animation,"Idle_Shoot")

func update_hero_animation(moving: bool) -> void:
	if hero_animation==null: return
	var name_str: String="Run_Shoot" if moving and shooting_pose>0.0 else ("Run_Gun" if moving else ("Idle_Shoot" if shooting_pose>0.0 else "Idle"))
	if reload_time>0.0: name_str="Run_Gun" if moving else "Idle"
	play_model_animation(hero_animation,name_str)

func prepare_menu_scene() -> void:
	player.hide()
	build_menu_set()
	if not is_instance_valid(menu_model):
		menu_model=load_soldier(self,int(profile["equipped"]))
		if menu_model!=null:
			menu_model.position=Vector3(0,0.12,36)
			menu_animation=model_animation(menu_model)
			play_model_animation(menu_animation,"Idle_Shoot")
	if is_instance_valid(menu_model):
		menu_model.show()
		select_model_weapon(menu_model,int(profile["equipped"]))
	else:
		player.show()
		hero.rotation.y=PI
	camera.size=4.7
	camera.position=Vector3(0,2.65,41.4)
	camera.look_at(Vector3(0,1.06,36))
	for lamp in menu_lights: lamp.show()
	if light!=null: light.light_energy=1.12

func _process(delta: float) -> void:
	if mode=="menu" and menu_camera_active:
		menu_phase+=delta
		if is_instance_valid(menu_model): menu_model.rotation.y=PI+sin(menu_phase*0.48)*0.48
		camera.position.x=sin(menu_phase*0.30)*0.48
		camera.look_at(Vector3(0,1.06,36))
		if is_instance_valid(menu_scan): menu_scan.position.y=0.3+fmod(menu_phase*0.55,2.8)
		for n in range(menu_lights.size()):
			menu_lights[n].light_energy=0.65+0.24*sin(menu_phase*1.6+float(n)*PI)
		if is_instance_valid(menu_dust):
			for n in range(menu_dust_positions.size()):
				var p: Vector3=menu_dust_positions[n]
				p.y=fmod(p.y+menu_phase*0.18,3.2)
				p.x+=sin(menu_phase*0.7+float(n))*0.12
				menu_dust.multimesh.set_instance_transform(n,Transform3D(Basis.IDENTITY,p))

func build_menu_set() -> void:
	if is_instance_valid(menu_set):
		menu_set.show()
		return
	menu_set=Node3D.new()
	menu_set.name="CommandBay"
	add_child(menu_set)
	menu_set.position=Vector3(0,0,36)
	var base:=block(menu_set,Vector3(0,-0.13,0),Vector3(9.0,0.25,8.0),Color("243b50"))
	var backdrop:=block(menu_set,Vector3(0,2.0,-2.7),Vector3(9.0,4.3,0.24),Color("142636"))
	for n in range(-4,5):
		block(menu_set,Vector3(n*0.95,2.0,-2.52),Vector3(0.05,4.0,0.07),Color("263f53"))
	for y in [0.35,1.1,1.85,2.6,3.35]:
		block(menu_set,Vector3(0,y,-2.5),Vector3(8.5,0.04,0.07),Color("263f53"))
	menu_scan=block(menu_set,Vector3(0,0.4,-2.4),Vector3(5.0,0.025,0.035),Color("2c8cac"))
	menu_scan.material_override=luminous(Color("2c8cac"))
	for side in [-1,1]:
		block(menu_set,Vector3(side*2.4,1.5,-1.65),Vector3(0.38,3.0,0.48),Color("3d596b"))
		var beam:=block(menu_set,Vector3(side*2.16,1.55,-1.38),Vector3(0.06,2.85,0.06),Color("54c9f8"))
		beam.material_override=luminous(Color("54c9f8"))
		block(menu_set,Vector3(side*1.85,0.05,0.25),Vector3(0.14,0.025,3.5),Color("bb9349"))
	var panel:=block(menu_set,Vector3(0,0.06,0.02),Vector3(2.7,0.12,2.1),Color("3c566d"))
	var rim:=block(menu_set,Vector3(0,0.025,0.03),Vector3(2.95,0.06,2.35),Color("54c9f8"))
	rim.material_override=luminous(Color("54c9f8"))
	for side in [-1,1]:
		var lamp:=OmniLight3D.new()
		menu_set.add_child(lamp)
		lamp.position=Vector3(side*1.8,2.4,0.9)
		lamp.light_color=Color("55caff") if side<0 else Color("ffc58d")
		lamp.light_energy=0.75
		lamp.omni_range=5.0
		lamp.shadow_enabled=false
		menu_lights.append(lamp)
	menu_dust=MultiMeshInstance3D.new()
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	var dot:=SphereMesh.new()
	dot.radius=0.012
	dot.height=0.024
	dot.radial_segments=6
	dot.rings=3
	mm.mesh=dot
	mm.instance_count=28
	menu_dust.multimesh=mm
	menu_dust.material_override=luminous(Color("75c6ef"))
	menu_set.add_child(menu_dust)
	for n in range(mm.instance_count):
		var p:=Vector3(rng.randf_range(-2.4,2.4),rng.randf_range(0.0,3.2),rng.randf_range(-1.5,1.4))
		menu_dust_positions.append(p)
		mm.set_instance_transform(n,Transform3D(Basis.IDENTITY,p))
	if is_instance_valid(menu_model): menu_model.position.y=0.12

func add_weapon_preview(box: VBoxContainer, slot: int) -> void:
	var name_str: String=["pistol","ak","shotgun","","rifle","",""][slot]
	if name_str.is_empty(): return
	var path: String="res://assets/models/"+name_str+".png"
	if not ResourceLoader.exists(path): return
	var tex:=load(path) as Texture2D
	if tex==null: return
	var view:=TextureRect.new()
	box.add_child(view)
	view.texture=tex
	view.custom_minimum_size=Vector2(0,120)
	view.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.mouse_filter=Control.MOUSE_FILTER_IGNORE

func collect_model_bounds(node: Node, root: Node3D, boxes: Array[AABB]) -> void:
	if node is MeshInstance3D:
		var mesh_node:=node as MeshInstance3D
		if mesh_node.mesh!=null:
			var relative: Transform3D=root.global_transform.affine_inverse()*mesh_node.global_transform
			boxes.append(relative*mesh_node.get_aabb())
	for child in node.get_children(): collect_model_bounds(child,root,boxes)

func imported_prop(path: String, parent: Node3D, pos: Vector3, height: float) -> Node3D:
	if not ResourceLoader.exists(path): return null
	var scene:=load(path) as PackedScene
	if scene==null: return null
	var model:=scene.instantiate() as Node3D
	if model==null: return null
	var wrapper:=Node3D.new()
	parent.add_child(wrapper)
	wrapper.add_child(model)
	var boxes: Array[AABB]=[]
	collect_model_bounds(model,wrapper,boxes)
	if boxes.is_empty():
		wrapper.queue_free()
		return null
	var bounds: AABB=boxes[0]
	for n in range(1,boxes.size()): bounds=bounds.merge(boxes[n])
	var factor:=height/maxf(0.01,bounds.size.y)
	wrapper.scale=Vector3.ONE*factor
	model.position-=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	wrapper.position=pos
	return wrapper

func make_imported_spider(v: Node3D, variant: int) -> void:
	var model:=imported_prop("res://assets/models/spider.glb",v,Vector3.ZERO,0.86 if variant==0 else 0.72)
	if model==null:
		spider_model(v,variant)
		return
	model.name="ImportedSpider"
	model.rotation.y=PI
	if variant==1:
		var light_dot:=sphere(v,Vector3(0,0.78,0.30),Vector3(0.18,0.12,0.20),Color("b955f2"))
		light_dot.material_override=luminous(Color("b955f2"))
