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
var fire_queued := false
var aim_assist_angle := 0.16
var spawn_points: Array[Vector3] = []
var effects: Array = []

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
		mesh.radial_segments = 16
		mesh.rings = 8
		mesh_cache["sphere"] = mesh
	obj.mesh = mesh_cache["sphere"]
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
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 42.0
	build_hospital()
	player = make_actor(false, Vector3(0,0,36))
	hero = player.get_node("Visual")
	camera = Camera3D.new()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 31.5
	camera.current = true
	camera.position = player.position + Vector3(0,35,17.07)
	camera.rotation_degrees = Vector3(-64,0,0)
	build_ui()
	spawn_wave()

# Shared low-cost emissive materials: no additional real-time lights.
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
	block(self,Vector3(x,1.81,z),Vector3(sx+0.065,0.035,sz+0.065),Color("537995"))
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
			bed(side*15,z-5)
			bed(side*20,z+5)
			medicine_cart(side*21.8,z-4.6)
			safety_props(side,z+7.0)
			hospital_sign(Vector3(side*12.0,0.065,z+2.0),"WARD %02d" % int((z+60)/20))
			spawn_points.append(Vector3(side*17,0,z+1))
			block(self,Vector3(side*12,0.6,z+6),Vector3(0.9,1.2,1.1),Color("a6c7d5"),true)
			doorway_detail(x,z+1.5,side)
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
			plant(px,z)
			block(self,Vector3(side*13,0.65,z+2),Vector3(1.5,1.3,0.65),Color("8c9dab"),true)
			block(self,Vector3(side*13,1.32,z+2),Vector3(1.55,0.08,0.7),Color("c4d1db"))
			for shelf in [0.45,0.9]:
				block(self,Vector3(side*13, shelf,z+2.34),Vector3(1.35,0.06,0.05),Color("526a75"))
				block(self,Vector3(side*13,shelf+0.13,z+2.37),Vector3(0.32,0.05,0.05),Color("d4e1e8"))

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
	var bar := Node3D.new()
	bar.name = "HealthBar"
	body.add_child(bar)
	bar.position = Vector3(0,2.0 if giant else 1.32,-0.94 if giant else -0.82)
	bar.rotation_degrees.x = -64.0
	if giant: bar.scale = Vector3.ONE*1.3
	bar_quad(bar,Vector2(1.36,0.25),Color("151820"))
	var fill := bar_quad(bar,Vector2(1.24,0.15),Color("e8474f"))
	fill.name = "Fill"
	fill.position.z = 0.01
	var shine := bar_quad(fill,Vector2(1.16,0.035),Color("ff8a87"))
	shine.position = Vector3(0,0.04,0.01)

func update_enemy_health(body: CharacterBody3D) -> void:
	var fill: MeshInstance3D = body.get_node("HealthBar/Fill")
	var fraction := clampf(float(body.get_meta("hp"))/float(body.get_meta("max_hp")),0.0,1.0)
	fill.scale.x = maxf(fraction,0.001)
	fill.position.x = -0.62*(1.0-fraction)
	fill.visible = fraction>0.0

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
		0: spider_model(v,0)
		1: scorpion_model(v)
		2: spider_model(v,1)
		3: beast_model(v,false)
		4: beast_model(v,true)
		_: aberration_model(v)
	var health_values := [60.0,85.0,45.0,100.0,180.0,75.0]
	var speeds := [3.8,2.8,5.0,3.4,2.0,3.0]
	body.set_meta("hp",health_values[kind])
	body.set_meta("max_hp",health_values[kind])
	body.set_meta("speed",speeds[kind])
	body.set_meta("kind",kind)
	actor_shadow(body,1.24 if kind==4 else 0.93)
	make_enemy_health(body,kind==4)
	return body

func animate_creature(v: Node3D,moving: bool) -> void:
	var phase := float(Time.get_ticks_msec())*0.014+float(v.get_instance_id()%19)*0.5
	var n := 0
	for child in v.get_children():
		if child is Node3D and String(child.name).begins_with("Step_"):
			child.rotation.y = sin(phase+float(n)*PI)*0.26 if moving else 0.0
			child.rotation.x = cos(phase+float(n)*PI)*0.12 if moving else 0.0
			n += 1
	if v.has_node("Tail"):
		v.get_node("Tail").rotation.z = sin(phase*0.37)*0.13

func spawn_wave() -> void:
	message.text = "WAVE %d / 5" % wave
	for i in range(5+wave*4):
		var p := spawn_points[rng.randi_range(0,spawn_points.size()-1)]
		# Spawn in the nearby central lane, avoiding unreachable closed rooms.
		p.x = rng.randf_range(-8,8)
		p.z = clampf(player.position.z + (rng.randf_range(12,23) * (-1 if i%3 else 1)), -47,47)
		var kind := 4 if wave >= 3 and i == 0 else rng.randi_range(0,mini(wave+1,3))
		if wave >= 2 and i%6 == 5: kind = 5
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
		var beam := block(self,(from+to)/2,Vector3(0.065,0.065,length),Color("ffdb52"))
		beam.material_override = luminous(Color("ffbc38"))
		beam.look_at(to)
		effects.append([beam,0.075])
	var flash := sphere(self,from,Vector3(0.35,0.28,0.75),Color("fff0a0"))
	flash.material_override = luminous(Color("ffc54d"))
	flash.rotation.y = atan2(-shot_direction.x,-shot_direction.z)
	effects.append([flash,0.07])
	var gun: Node3D = hero.get_node("Weapon")
	gun.position.z = -0.35
	create_tween().tween_property(gun,"position:z",-0.48,0.10)
	if hit.is_empty(): return
	var target = hit["collider"]
	if not target is CharacterBody3D or not enemies.has(target): return
	for n in range(3):
		var spark := sphere(self,to+Vector3(rng.randf_range(-0.19,0.19),rng.randf_range(-0.10,0.25),rng.randf_range(-0.19,0.19)),Vector3(0.14,0.14,0.14),Color("ffcf50"))
		spark.material_override = luminous(Color("ffb844"))
		effects.append([spark,0.10])
	var health: float = target.get_meta("hp")-30.0
	target.set_meta("hp",health)
	update_enemy_health(target)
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
	hp_bar.value = maxf(0.0,hp)

func animate_legs(v: Node3D, moving: bool) -> void:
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
	if reload_time<=0 and ammo<30 and reserve>0: reload_time = 1.1

func heal() -> void:
	if medkits>0 and hp<100 and not ended:
		medkits -= 1
		hp = minf(100,hp+45)

func finish(win: bool) -> void:
	ended = true
	message.text = "MISSION COMPLETE" if win else "MISSION FAILED"
	restart.show()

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
	message.add_theme_font_size_override("font_size",22)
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
	style.bg_color = Color("9e3329d9") if title == "FIRE" else Color("233f5a85")
	style.set_corner_radius_all(75)
	style.set_border_width_all(4)
	style.border_color = Color("ff9868") if title == "FIRE" else Color("bdcdd9b5")
	style.shadow_color = Color("ef573a85") if title == "FIRE" else Color("12223755")
	style.shadow_size = 9
	panel.add_theme_stylebox_override("panel",style)
	var knob := Panel.new()
	panel.add_child(knob)
	knob.size = Vector2(58,58)
	knob.position = Vector2(46,46)
	knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ks := StyleBoxFlat.new()
	ks.bg_color = Color("f07747") if title == "FIRE" else Color("506e8a")
	ks.set_corner_radius_all(29)
	ks.set_border_width_all(2)
	ks.border_color = Color("ffc19c") if title == "FIRE" else Color("92afc5")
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
