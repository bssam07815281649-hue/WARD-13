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
var generating_audio := false
var step_index := -1
var step_keys: Array[String] = []

func setup_audio() -> void:
	rng.randomize()
	for i in range(8):
		var voice := AudioStreamPlayer.new()
		add_child(voice)
		voice.volume_db = -11.0
		voices.append(voice)
	music = AudioStreamPlayer.new()
	add_child(music)
	music.volume_db = -32.0
	pending_samples.assign(["click","hit","collect","kill","heal","dash","upgrade","boss","win","lose","poison","spider","scorpion","beast","mutant","music"])
	for key in ["pistol","rifle","shotgun","ak","smg","rocket","reload","sniper","footstep","footstep2","footstep3"]:
		var path: String = "res://assets/audio/" + str(key) + ".wav"
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				samples[key]=stream
				pending_samples.erase(key)
	for key in ["footstep","footstep2","footstep3"]:
		if samples.has(key): step_keys.append(key)
	# Do not substitute impact effects or synthesized thumps for footsteps.
	if step_keys.is_empty(): print("WARD13: recorded footsteps unavailable")
	audio_ready = true
	set_process(true)

func _process(_delta: float) -> void:
	if not audio_ready or pending_samples.is_empty():
		set_process(false)
		return
	if generating_audio: return
	generating_audio = true
	var key: String = pending_samples.pop_front()
	var sample: AudioStreamWAV = await make_sample(key)
	if key == "music":
		music.stream = sample
		if not muted: music.play()
	else:
		samples[key] = sample
	generating_audio = false

# Layered SFX: transient, filtered noise, mechanical action, body and short room tail.
# Original synthesized audio; intentionally no network downloads or licensed samples.
func make_sample(key: String) -> AudioStreamWAV:
	var rate := 22050
	var duration := 0.24
	var freq := 180.0
	var decay := 15.0
	var family := "ui"
	match key:
		"pistol": duration=0.34; freq=145.0; decay=19.0; family="gun"
		"rifle": duration=0.29; freq=110.0; decay=23.0; family="gun"
		"shotgun": duration=0.51; freq=78.0; decay=12.0; family="gun"
		"rocket": duration=0.72; freq=48.0; decay=7.0; family="gun"
		"flame": duration=0.30; freq=72.0; decay=7.0; family="air"
		"shock": duration=0.36; freq=360.0; decay=9.0; family="electric"
		"laser": duration=0.30; freq=670.0; decay=14.0; family="electric"
		"hit": duration=0.20; freq=94.0; decay=25.0; family="impact"
		"kill": duration=0.37; freq=62.0; decay=11.0; family="impact"
		"reload": duration=0.61; freq=850.0; family="metal"
		"dash": duration=0.35; freq=130.0; decay=8.0; family="air"
		"footstep": duration=0.18; freq=100.0; decay=32.0; family="impact"
		"spider": duration=0.43; freq=440.0; decay=6.0; family="creature"
		"scorpion": duration=0.48; freq=175.0; decay=6.0; family="creature"
		"beast": duration=0.83; freq=60.0; decay=4.0; family="creature"
		"mutant": duration=0.55; freq=95.0; decay=5.0; family="creature"
		"boss": duration=1.2; freq=42.0; decay=2.8; family="creature"
		"poison": duration=0.42; freq=180.0; decay=6.0; family="air"
		"collect": duration=0.22; freq=660.0
		"upgrade": duration=0.65; freq=390.0
		"heal": duration=0.44; freq=520.0
		"win": duration=1.15; freq=330.0
		"lose": duration=0.95; freq=120.0
		"click": duration=0.10; freq=780.0
		"music": duration=8.0; rate=11025; family="music"
	var count := int(rate*duration)
	var waveform := PackedFloat32Array()
	waveform.resize(count)
	var smooth := 0.0
	var low := 0.0
	var phase := 0.0
	var notes := [55.0,55.0,65.406,49.0]
	var melody := [1.0,1.5,2.0,1.2,1.0,1.5,1.8,1.5]
	for i in range(count):
		var t := float(i)/float(rate)
		var x := t/duration
		var noise := rng.randf_range(-1.0,1.0)
		smooth=lerpf(smooth,noise,0.16)
		low=lerpf(low,noise,0.035)
		var bright := noise-smooth
		var sample := 0.0
		var attack := minf(t*700.0,1.0)
		var end_fade := minf(1.0,(duration-t)*45.0)
		match family:
			"gun":
				# Broadband pressure crack + sub impact + metal slide and enclosure tail.
				var blast := (bright*0.63+smooth*0.65)*exp(-t*decay*2.5)
				var thump := sin(TAU*freq*(t-0.42*t*t/duration))*exp(-t*decay)*0.65
				var mechanism := exp(-absf(t-0.075)*125.0)*(bright*0.32+sin(TAU*1700.0*t)*0.14)
				var tail := smooth*exp(-t*decay*0.45)*0.32
				sample=blast+thump+mechanism+tail
				if key=="shotgun": sample+=low*exp(-t*8.0)*1.15
				if key=="rocket": sample+=sin(TAU*31.0*t)*exp(-t*5.0)*0.42+low*exp(-t*4.0)
			"impact":
				sample=(low*1.15+smooth*0.48+sin(TAU*freq*t)*0.46)*exp(-t*decay)
				sample+=bright*exp(-t*90.0)*0.20
			"metal":
				for click in [0.035,0.18,0.32,0.48]:
					var q: float=t-float(click)
					if q>=0:
						sample+=(bright*0.58+sin(TAU*(freq+click*650.0)*q)*0.28)*exp(-q*43.0)
			"electric":
				phase+=TAU*(freq*(1.8-1.35*x)+sin(t*52.0)*freq*0.18)/rate
				sample=(sin(phase)*0.44+sin(phase*2.73)*0.18+bright*0.28*sin(t*145.0))*exp(-t*decay)
			"air":
				sample=(smooth*0.9+bright*0.22+low*0.65)*sin(PI*x)*exp(-t*decay*0.35)
				sample+=sin(TAU*freq*(t-0.3*t*t/duration))*0.18*exp(-t*decay)
			"creature":
				phase+=TAU*freq*(1.0+sin(t*21.0)*0.25-0.35*x)/rate
				var growl := sin(phase)+0.42*sin(phase*2.03)+0.23*sin(phase*3.01)
				var shape := minf(t*22.0,1.0)*exp(-t*decay)*(0.70+0.30*sin(t*45.0))
				sample=(growl*0.35+smooth*0.45+bright*0.15)*shape
			"music":
				var f: float=notes[int(t/2.0)%4]
				var step:=fmod(t,0.5)
				var beat:=sin(TAU*(51.0*step+32.0*(1.0-exp(-step*18.0))/18.0))*exp(-step*16.0)
				var eighth:=fmod(t,0.25)
				var arp_freq: float=f*4.0*float(melody[int(t/0.25)%8])
				var arp: float=(sin(TAU*arp_freq*eighth)+sin(TAU*arp_freq*2.0*eighth)*0.16)*exp(-eighth*10.0)
				var drone:=sin(TAU*f*t)*0.12+sin(TAU*f*1.501*t)*0.065
				var hats:=bright*exp(-eighth*50.0)*0.07
				sample=beat*0.32+drone+arp*0.10+hats
				attack=minf(t*8.0,1.0)
				end_fade=minf(1.0,(duration-t)*8.0)
			_:
				var step:=fmod(t,0.13)
				var note_index:=mini(int(t/0.13),3)
				var ratios: Array=[1.0,1.25,1.5,2.0] if key!="lose" else [1.5,1.25,1.0,0.75]
				var f: float=freq*ratios[note_index]
				sample=(sin(TAU*f*step)*0.55+sin(TAU*f*2.0*step)*0.13)*exp(-step*15.0)*exp(-t*1.7)
		# Compact room reflections, with no additional audio bus dependencies.
		if family!="music":
			var echo_a:=i-int(rate*0.047)
			var echo_b:=i-int(rate*0.091)
			if echo_a>=0: sample+=waveform[echo_a]*0.13
			if echo_b>=0: sample+=waveform[echo_b]*0.06
		waveform[i]=clampf(sample*attack*end_fade,-1.2,1.2)
		if i>0 and i%4096==0: await get_tree().process_frame
	var data := PackedByteArray()
	data.resize(count*2)
	for i in range(count):
		var sample:=tanh(waveform[i]*1.5)*0.88
		data.encode_s16(i*2,int(sample*32767.0))
		if i>0 and i%8192==0: await get_tree().process_frame
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	if key=="music":
		wav.loop_mode=AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin=0
		wav.loop_end=count
	return wav

func play(key: String, volume: float = -11.0) -> void:
	if muted or voices.is_empty(): return
	if key=="footstep":
		if step_keys.is_empty(): return
		var next_index:=rng.randi_range(0,step_keys.size()-1)
		if next_index==step_index and step_keys.size()>1: next_index=(next_index+1)%step_keys.size()
		step_index=next_index
		key=step_keys[step_index]
		volume=minf(volume,-28.0)
	if not samples.has(key): return
	var voice: AudioStreamPlayer = voices[voice_index%voices.size()]
	# Keep the recorded footsteps isolated from gunfire and UI playback.
	if key.begins_with("footstep"):
		voice=voices[0]
	else:
		voice=voices[1+voice_index%(voices.size()-1)]
		voice_index += 1
	voice.stream = samples[key]
	voice.volume_db = volume
	voice.pitch_scale = rng.randf_range(0.97,1.03)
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
