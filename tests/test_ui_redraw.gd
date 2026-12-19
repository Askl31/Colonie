extends Node
## Dette UI : world_map_panel et TutorialHighlight ne redessinent plus à chaque
## frame (fermés/sans cible : 0 redraw ; ouverts : ~20 Hz au plus).

var failures := 0

func check(cond: bool, msg: String) -> void:
	print(("OK   " if cond else "FAIL ") + msg)
	if not cond:
		failures += 1

func _ready() -> void:
	Game.new_game(99)
	var root := Control.new()
	add_child(root)
	var wm := WorldMapPanel.new()
	root.add_child(wm)
	var tp := TutorialPanel.new()
	root.add_child(tp)
	var target := Control.new()
	target.custom_minimum_size = Vector2(50, 20)
	root.add_child(target)
	await get_tree().process_frame
	var f0 := Engine.get_process_frames()
	var wm0 := wm.redraw_count
	var hl0 := tp.highlight.redraw_count
	await get_tree().create_timer(1.0).timeout
	var frames := Engine.get_process_frames() - f0
	check(wm.redraw_count == wm0, "carte fermée : 0 redraw sur %d frames" % frames)
	check(tp.highlight.redraw_count == hl0, "highlight sans cible : 0 redraw sur %d frames" % frames)
	wm.open()
	var o0 := wm.redraw_count
	await get_tree().create_timer(1.0).timeout
	var n := wm.redraw_count - o0
	print("carte ouverte : %d redraws pour %d frames" % [n, Engine.get_process_frames() - f0 - frames])
	check(n >= 5 and n <= 25, "carte ouverte : animation ≤ 20 Hz (%d/s)" % n)
	wm.close()
	await get_tree().process_frame
	var c0 := wm.redraw_count
	await get_tree().create_timer(0.5).timeout
	check(wm.redraw_count == c0, "carte refermée : redraws arrêtés")
	tp.highlight.set_target(target)
	var h0 := tp.highlight.redraw_count
	await get_tree().create_timer(1.0).timeout
	var hn := tp.highlight.redraw_count - h0
	check(hn >= 5 and hn <= 25, "highlight avec cible visible ≤ 20 Hz (%d/s)" % hn)
	tp.highlight.set_target(null)
	var h1 := tp.highlight.redraw_count
	await get_tree().create_timer(0.5).timeout
	check(tp.highlight.redraw_count == h1, "highlight sans cible : arrêté")
	print("---- %s ----" % ("ÉCHEC" if failures > 0 else "SUCCÈS"))
	get_tree().quit(1 if failures > 0 else 0)
