extends SceneTree
# Headless smoke test. Run only with a separate user-data directory.
func _initialize() -> void:
	call_deferred("run_test")

func run_test() -> void:
	var packed := load("res://Main.tscn") as PackedScene
	if packed == null:
		push_error("SMOKE: scene not loadable")
		quit(1)
		return
	var game: Node = packed.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	if game.get("mode") != "menu" or game.get("hero_model") == null:
		push_error("SMOKE: menu or imported hero missing")
		quit(1)
		return
	await game.call("start_stage",1)
	await physics_frame
	if game.get("mode") != "run" or game.get("enemies").size() == 0:
		push_error("SMOKE: sector did not start")
		quit(1)
		return
	for n in range(90):
		await physics_frame
	print("SMOKE PASS: imported character, menu, first sector and combat loop")
	quit(0)
