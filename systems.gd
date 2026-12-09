extends Node
# Lightweight local audio and navigation; no network or imported assets.

var grid := AStarGrid2D.new()
var blocked: Array[Rect2] = []
var samples: Dictionary = {}
var voices: Array[AudioStreamPlayer] = []
var music: AudioStreamPlayer
var voice_index := 0
var rng := RandomNumberGenerator.new()
var muted := false
var pending_samples: Array[String] = []
var audio_ready := false

func setup_audio() -> void:
	rng.randomize()
	for i in range(8):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voice.volume_db = -11.0
		voices.append(voice)
	music = AudioStreamPlayer.new()
	add_child(music)
	music.volume_db = -24.0
	pending_samples.assign(["click","pistol","hit","collect","reload","footstep","kill","heal","dash","rifle","shotgun","flame","shock","laser","rocket","upgrade","boss","win","lose","poison","spider","scorpion","beast","mutant","music"])
	audio_ready = true
	set_process(true)

func _process(_delta: float) -> void:
	if not audio_ready or pending_samples.is_empty():
		set_process(false)
		return
	var key: String = pending_samples.pop_front()
	var sample: AudioStreamWAV = make_sample(key)
	if key == "music":
		music.stream = sample
		if not muted: music.play()
	else:
		samples[key] = sample

func make_sample(key: String) -> AudioStreamWAV:
	var rate := 11025
	var duration := 0.24
	var freq := 180.0
	var noise_mix := 0.3
	match key:
		"pistol": duration=0.12; freq=170.0; noise_mix=0.76
		"rifle": duration=0.10; freq=105.0; noise_mix=0.84
		"shotgun": duration=0.29; freq=75.0; noise_mix=0.91
		"flame": duration=0.20; freq=75.0; noise_mix=0.93
		"shock": duration=0.24; freq=640.0; noise_mix=0.40
		"laser": duration=0.15; freq=920.0; noise_mix=0.08
		"rocket": duration=0.55; freq=65.0; noise_mix=0.82
		"hit": duration=0.09; freq=115.0; noise_mix=0.65
		"kill": duration=0.20; freq=90.0; noise_mix=0.50
		"collect": duration=0.12; freq=820.0; noise_mix=0.02
		"upgrade": duration=0.60; freq=500.0; noise_mix=0.02
		"reload": duration=0.22; freq=310.0; noise_mix=0.65
		"heal": duration=0.30; freq=620.0; noise_mix=0.02
		"dash": duration=0.25; freq=140.0; noise_mix=0.60
		"boss": duration=1.1; freq=60.0; noise_mix=0.25
		"win": duration=1.0; freq=380.0; noise_mix=0.01
		"lose": duration=0.8; freq=110.0; noise_mix=0.12
		"click": duration=0.07; freq=580.0; noise_mix=0.08
		"poison": duration=0.28; freq=210.0; noise_mix=0.65
		"spider": duration=0.17; freq=760.0; noise_mix=0.58
		"scorpion": duration=0.32; freq=280.0; noise_mix=0.72
		"beast": duration=0.48; freq=72.0; noise_mix=0.45
		"mutant": duration=0.36; freq=130.0; noise_mix=0.56
		"footstep": duration=0.07; freq=105.0; noise_mix=0.70
		"music": duration=4.0
	var count := int(rate*duration)
	var data := PackedByteArray()
	data.resize(count*2)
	for i in range(count):
		var t := float(i)/rate
		var x := t/duration
		var value := 0.0
		if key=="music":
			var pulse := fmod(t,0.5)
			var beat := sin(TAU*55.0*pulse)*exp(-pulse*18.0)
			var notes := [55.0,65.406,49.0,73.416]
			var f: float = notes[int(t/2.0)%4]
			var step := fmod(t,0.25)
			var arp := sin(TAU*f*4.0*step)*exp(-step*13.0)
			value = beat*0.32+sin(TAU*f*t)*0.14+arp*0.12
			value *= minf(1.0,minf(t*20.0,(duration-t)*20.0))
		else:
			var envelope := minf(t*180.0,1.0)*pow(maxf(0.0,1.0-x),2.4)
			var phase := TAU*freq*(t-0.35*t*t/duration)
			if key in ["collect","upgrade","win","heal"]:
				phase = TAU*freq*t*(1.0+0.5*x)
			value = (sin(phase)*(1.0-noise_mix)+rng.randf_range(-1.0,1.0)*noise_mix)*envelope
		data.encode_s16(i*2,int(clampf(value,-1.0,1.0)*28000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	if key=="music":
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	return wav

func play(key: String, volume: float = -11.0) -> void:
	if muted or voices.is_empty(): return
	if not samples.has(key): return
	var voice: AudioStreamPlayer = voices[voice_index%voices.size()]
	voice_index += 1
	voice.stream = samples[key]
	voice.volume_db = volume
	voice.pitch_scale = rng.randf_range(0.94,1.06)
	voice.play()

func set_muted(value: bool) -> void:
	muted = value
	if music != null:
		if value: music.stop()
		elif music.stream != null and not music.playing: music.play()
	if value:
		for voice in voices: voice.stop()

func rebuild_navigation(rectangles: Array[Rect2]) -> void:
	blocked = rectangles.duplicate()
	grid.region = Rect2i(-23,-49,47,99)
	grid.cell_size = Vector2.ONE
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	# Rasterize only the obstacle footprints instead of testing every cell against every prop.
	for rect in blocked:
		var expanded: Rect2 = rect.grow(0.64)
		var x0: int = maxi(-23,ceili(expanded.position.x))
		var z0: int = maxi(-49,ceili(expanded.position.y))
		var x1: int = mini(23,floori(expanded.end.x))
		var z1: int = mini(49,floori(expanded.end.y))
		for x in range(x0,x1+1):
			for z in range(z0,z1+1):
				grid.set_point_solid(Vector2i(x,z),true)

func nearest_cell(p: Vector3) -> Vector2i:
	var center := Vector2i(clampi(roundi(p.x),-23,23),clampi(roundi(p.z),-49,49))
	if not grid.is_point_solid(center): return center
	var best := center
	var distance := INF
	for x in range(-3,4):
		for y in range(-3,4):
			var c := center+Vector2i(x,y)
			if grid.is_in_boundsv(c) and not grid.is_point_solid(c):
				var d := Vector2(c).distance_squared_to(Vector2(p.x,p.z))
				if d<distance:
					best=c
					distance=d
	return best

func route(from: Vector3,to: Vector3) -> PackedVector3Array:
	var a := nearest_cell(from)
	var b := nearest_cell(to)
	var result := PackedVector3Array()
	if grid.is_point_solid(a) or grid.is_point_solid(b): return result
	for p in grid.get_id_path(a,b):
		result.append(Vector3(p.x,0,p.y))
	return result

func walk_clear(from: Vector3,to: Vector3) -> bool:
	var delta := Vector2(to.x-from.x,to.z-from.z)
	var steps := maxi(1,ceili(delta.length()/0.7))
	for n in range(1,steps+1):
		var p := Vector2(from.x,from.z)+delta*(float(n)/steps)
		var cell := Vector2i(roundi(p.x),roundi(p.y))
		if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell): return false
	return true
