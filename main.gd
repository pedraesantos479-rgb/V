extends Node2D

const TILE := 48
const W := 30
const H := 20
const SPEED := 220.0
const START := Vector2(144, 144)

var player_pos := START
var hp := 100
var max_hp := 100
var level := 1
var xp := 0
var atk_cd := 0.0
var hurt_cd := 0.0
var slash_t := 0.0
var spawn_t := 0.0
var facing := Vector2.DOWN
var enemies: Array = []
var npc_pos := Vector2(TILE * 6.5, TILE * 4.5)
var quest_state := 0
var kills := 0
var dialog_lines: Array = []
var move_vec := Vector2.ZERO
var joy_touch := -1
var joy_origin := Vector2.ZERO
var walls := {}
var rng := RandomNumberGenerator.new()
var cam: Camera2D
var joy: Joy
var lbl_status: Label
var lbl_dialog: Label
var panel_dialog: Panel


func _ready() -> void:
	rng.seed = 7
	for x in W:
		for y in H:
			var edge := x == 0 or y == 0 or x == W - 1 or y == H - 1
			var p := Vector2(x * TILE + TILE * 0.5, y * TILE + TILE * 0.5)
			var free_zone := p.distance_to(START) < 160 or p.distance_to(npc_pos) < 110
			if edge or (rng.randf() < 0.08 and not free_zone):
				walls[Vector2i(x, y)] = true
	for i in 6:
		spawn_enemy()
	cam = Camera2D.new()
	cam.limit_left = 0
	cam.limit_top = 0
	cam.limit_right = W * TILE
	cam.limit_bottom = H * TILE
	add_child(cam)
	build_ui()


func build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	joy = Joy.new()
	joy.set_anchors_preset(Control.PRESET_FULL_RECT)
	joy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(joy)

	lbl_status = Label.new()
	lbl_status.position = Vector2(20, 10)
	lbl_status.add_theme_font_size_override("font_size", 24)
	lbl_status.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl_status.add_theme_constant_override("outline_size", 6)
	ui.add_child(lbl_status)

	var btn := Button.new()
	btn.text = "A"
	btn.add_theme_font_size_override("font_size", 48)
	btn.anchor_left = 1.0
	btn.anchor_right = 1.0
	btn.anchor_top = 1.0
	btn.anchor_bottom = 1.0
	btn.offset_left = -190
	btn.offset_right = -40
	btn.offset_top = -190
	btn.offset_bottom = -40
	btn.pressed.connect(on_action)
	ui.add_child(btn)

	panel_dialog = Panel.new()
	panel_dialog.anchor_left = 0.0
	panel_dialog.anchor_right = 1.0
	panel_dialog.anchor_top = 1.0
	panel_dialog.anchor_bottom = 1.0
	panel_dialog.offset_left = 40
	panel_dialog.offset_right = -220
	panel_dialog.offset_top = -190
	panel_dialog.offset_bottom = -40
	panel_dialog.visible = false
	panel_dialog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(panel_dialog)

	lbl_dialog = Label.new()
	lbl_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl_dialog.offset_left = 20
	lbl_dialog.offset_top = 15
	lbl_dialog.offset_right = -20
	lbl_dialog.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_dialog.add_theme_font_size_override("font_size", 28)
	panel_dialog.add_child(lbl_dialog)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		on_action()
	var half := get_viewport_rect().size.x * 0.5
	if event is InputEventScreenTouch:
		if event.pressed and event.position.x < half and joy_touch == -1:
			joy_touch = event.index
			joy_origin = event.position
			joy.set_state(true, joy_origin, joy_origin)
		elif not event.pressed and event.index == joy_touch:
			joy_touch = -1
			move_vec = Vector2.ZERO
			joy.set_state(false, Vector2.ZERO, Vector2.ZERO)
	elif event is InputEventScreenDrag and event.index == joy_touch:
		var d: Vector2 = event.position - joy_origin
		move_vec = (d / 70.0).limit_length(1.0)
		joy.set_state(true, joy_origin, joy_origin + d.limit_length(70.0))


func _process(delta: float) -> void:
	atk_cd = max(0.0, atk_cd - delta)
	hurt_cd = max(0.0, hurt_cd - delta)
	slash_t = max(0.0, slash_t - delta)

	var mv := move_vec
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		mv.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		mv.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		mv.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		mv.y += 1
	mv = mv.limit_length(1.0)
	if mv.length() > 0.1 and not panel_dialog.visible:
		facing = mv.normalized()
		var step := mv * SPEED * delta
		if not blocked(player_pos + Vector2(step.x, 0)):
			player_pos.x += step.x
		if not blocked(player_pos + Vector2(0, step.y)):
			player_pos.y += step.y

	for e in enemies:
		var d: Vector2 = player_pos - e["pos"]
		var dist := d.length()
		if dist < 260 and dist > 4:
			var np: Vector2 = e["pos"] + d.normalized() * 70.0 * delta
			if not is_wall(np):
				e["pos"] = np
		if dist < 32 and hurt_cd <= 0.0:
			hp -= 8
			hurt_cd = 0.8

	if hp <= 0:
		hp = max_hp
		player_pos = START

	spawn_t += delta
	if enemies.size() < 6 and spawn_t > 3.0:
		spawn_t = 0.0
		spawn_enemy()

	cam.position = player_pos
	lbl_status.text = "Nv %d   HP %d/%d   XP %d/%d\n%s" % [level, hp, max_hp, xp, level * 50, quest_text()]
	queue_redraw()


func quest_text() -> String:
	match quest_state:
		0:
			return "Missão: fale com o aldeão (!)"
		1:
			if kills >= 5:
				return "Missão: volte ao aldeão!"
			return "Missão: slimes %d/5" % kills
		_:
			return "Missão concluída"


func is_wall(p: Vector2) -> bool:
	return walls.has(Vector2i(int(floor(p.x / TILE)), int(floor(p.y / TILE))))


func blocked(p: Vector2) -> bool:
	var r := 14.0
	for o in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r)]:
		if is_wall(p + o):
			return true
	return false


func spawn_enemy() -> void:
	for i in 30:
		var t := Vector2i(rng.randi_range(2, W - 3), rng.randi_range(2, H - 3))
		var p := Vector2(t.x * TILE + TILE * 0.5, t.y * TILE + TILE * 0.5)
		if not walls.has(t) and p.distance_to(player_pos) > 300:
			enemies.append({"pos": p, "hp": 30})
			return


func on_action() -> void:
	if panel_dialog.visible:
		advance_dialog()
	elif player_pos.distance_to(npc_pos) < 90:
		talk()
	else:
		attack()


func attack() -> void:
	if atk_cd > 0.0:
		return
	atk_cd = 0.4
	slash_t = 0.15
	var dmg := 10 + level * 3
	for e in enemies.duplicate():
		var d: Vector2 = e["pos"] - player_pos
		var dist := d.length()
		if dist < 80 and (dist < 30 or d.normalized().dot(facing) > 0.2):
			e["hp"] -= dmg
			e["pos"] += d.normalized() * 20
			if e["hp"] <= 0:
				enemies.erase(e)
				kills += 1
				gain_xp(20)


func gain_xp(n: int) -> void:
	xp += n
	while xp >= level * 50:
		xp -= level * 50
		level += 1
		max_hp += 20
		hp = max_hp


func talk() -> void:
	match quest_state:
		0:
			quest_state = 1
			kills = 0
			show_dialog(["Aldeão: Herói! Slimes invadiram a vila.", "Derrote 5 slimes e volte aqui."])
		1:
			if kills >= 5:
				quest_state = 3
				gain_xp(100)
				show_dialog(["Aldeão: Você conseguiu! Toma 100 XP.", "A vila está salva!"])
			else:
				show_dialog(["Aldeão: Ainda faltam %d slimes." % (5 - kills)])
		_:
			show_dialog(["Aldeão: Obrigado, herói! Continue treinando."])


func show_dialog(lines: Array) -> void:
	dialog_lines = lines.duplicate()
	advance_dialog()


func advance_dialog() -> void:
	if dialog_lines.is_empty():
		panel_dialog.visible = false
		return
	lbl_dialog.text = dialog_lines.pop_front()
	panel_dialog.visible = true


func _draw() -> void:
	for x in W:
		for y in H:
			var c: Color = Color(0.25, 0.55, 0.25) if (x + y) % 2 == 0 else Color(0.23, 0.5, 0.23)
			draw_rect(Rect2(x * TILE, y * TILE, TILE, TILE), c)
	for t in walls:
		var ctr := Vector2(t.x * TILE + TILE * 0.5, t.y * TILE + TILE * 0.5)
		draw_circle(ctr, TILE * 0.45, Color(0.05, 0.35, 0.1))
		draw_circle(ctr + Vector2(-4, -4), TILE * 0.3, Color(0.1, 0.5, 0.15))
	# NPC
	draw_circle(npc_pos, 18, Color(0.95, 0.8, 0.2))
	if quest_state == 0 or (quest_state == 1 and kills >= 5):
		draw_string(ThemeDB.fallback_font, npc_pos + Vector2(-8, -28), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color.RED)
	# inimigos
	for e in enemies:
		var p: Vector2 = e["pos"]
		draw_circle(p, 18, Color(0.4, 0.9, 0.4))
		draw_circle(p + Vector2(-6, -4), 3, Color.BLACK)
		draw_circle(p + Vector2(6, -4), 3, Color.BLACK)
		draw_rect(Rect2(p.x - 18, p.y - 30, 36.0 * e["hp"] / 30.0, 5), Color.RED)
	# jogador
	var pc := Color(0.3, 0.5, 1.0) if hurt_cd <= 0.0 else Color(1, 0.4, 0.4)
	draw_circle(player_pos, 18, pc)
	draw_circle(player_pos + facing * 10, 5, Color.WHITE)
	if slash_t > 0.0:
		draw_arc(player_pos + facing * 40, 32, 0, TAU, 20, Color.WHITE, 4)


class Joy extends Control:
	var active := false
	var a := Vector2.ZERO
	var b := Vector2.ZERO

	func set_state(on: bool, base: Vector2, knob: Vector2) -> void:
		active = on
		a = base
		b = knob
		queue_redraw()

	func _draw() -> void:
		if active:
			draw_circle(a, 70, Color(1, 1, 1, 0.15))
			draw_circle(b, 30, Color(1, 1, 1, 0.4))
