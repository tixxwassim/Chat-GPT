class_name Npc
extends Interactable
## Blocky humanoid used for townspeople, strange hotel guests, Adam, the shopkeeper and the
## fog creatures. Modes: idle, patrol, follow, hunter (repelled by light), watcher (moves only
## when you are not looking). Traits: red_eyes, one_leg, four_legs, mixed, long_arms, zombie, child.

var npc_id: String = ""
var outfit: String = "jacketman"
var spec: Dictionary = {}
var traits: Array = []
var talk: bool = false
var solid: bool = true
var mode: String = "idle"
var patrol_a: Vector3 = Vector3.ZERO
var patrol_b: Vector3 = Vector3.ZERO
var speed: float = 1.1
var look_at_player: bool = true

var _root: Node3D
var _legs: Array = []
var _arms: Array = []
var _knees: Array = []
var _elbows: Array = []
var _anim: AnimationPlayer
var _head: Node3D
var _lids: Array = []
var _talking: bool = false
var _blink_t: float = 3.0
var _blink_phase: float = 0.0
static var _shadow_mat: StandardMaterial3D
static var _shadow_mesh: QuadMesh
var _t: float = 0.0
var _phase: float = 0.0
var _target_b: bool = true
var _pause: float = 0.0
var _caught_cd: float = 0.0
var _moving: bool = false
var _scale: float = 1.0

static var _mats: Dictionary = {}


static func make_mat(c: Color, emit: bool = false) -> StandardMaterial3D:
	var k := "%s_%s" % [str(c), str(emit)]
	if _mats.has(k):
		return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	if emit:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.5
	_mats[k] = m
	return m


func setup(d: Dictionary) -> void:
	npc_id = str(d.get("id", ""))
	outfit = str(d.get("outfit", "jacketman"))
	spec = d
	traits = d.get("traits", [])
	talk = bool(d.get("talk", false))
	solid = bool(d.get("solid", true))
	mode = str(d.get("mode", "idle"))
	patrol_a = d.get("a", Vector3.ZERO)
	patrol_b = d.get("b", Vector3.ZERO)
	speed = float(d.get("speed", 1.1))
	look_at_player = bool(d.get("look", true))
	interact_range = 2.8


func _ready() -> void:
	_scale = 0.62 if traits.has("child") else 1.0
	_build()
	if not talk:
		remove_from_group("interactable")
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.3 * _scale
		cap.height = 1.7 * _scale
		cs.shape = cap
		cs.position = Vector3(0, 0.85 * _scale, 0)
		body.add_child(cs)
		add_child(body)
	_t = randf() * 6.0
	_add_blob_shadow()
	Dialogue.speaker_changed.connect(_on_speaker)


func _build() -> void:
	_root = Node3D.new()
	_root.scale = Vector3.ONE * _scale
	add_child(_root)
	# drop-in real model: assets/characters/<npc id>.glb (with "idle" / "walk" animations) replaces the built-in body
	var glb := "res://assets/characters/%s.glb" % npc_id
	if ResourceLoader.exists(glb):
		var inst := (load(glb) as PackedScene).instantiate()
		_root.add_child(inst)
		_anim = _find_anim(inst)
		return
	var d := spec.duplicate()
	d["outfit"] = outfit
	d["traits"] = traits
	var rig := CharacterBuilder.build(d)
	_root.add_child(rig["root"])
	_legs = rig["legs"]
	_knees = rig["knees"]
	_arms = rig["arms"]
	_elbows = rig["elbows"]
	_head = rig["head"]
	_lids = rig["lids"]
	if traits.has("one_leg"):
		_root.rotation.z = 0.06
	if traits.has("zombie"):
		(_arms[0] as Node3D).rotation.x = -1.15
		(_arms[1] as Node3D).rotation.x = -1.3


func _speaker_key() -> String:
	if npc_id.begins_with("guest"):
		return "guest"
	return npc_id


func _on_speaker(sp: String, active: bool) -> void:
	if sp == _speaker_key():
		_talking = active


## Soft dark blob under the feet (cheap contact shadow, grounds the character).
func _add_blob_shadow() -> void:
	if _shadow_mat == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.55))
		g.set_color(1, Color(0, 0, 0, 0.0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 64
		gt.height = 64
		_shadow_mat = StandardMaterial3D.new()
		_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shadow_mat.albedo_texture = gt
		_shadow_mesh = QuadMesh.new()
		_shadow_mesh.size = Vector2(1.0, 1.0)
	var mi := MeshInstance3D.new()
	mi.mesh = _shadow_mesh
	mi.material_override = _shadow_mat
	mi.rotation_degrees = Vector3(-90, 0, 0)
	mi.position = Vector3(0, 0.03, 0)
	mi.scale = Vector3(0.9, 0.9, 1.0) * _scale
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 40.0
	add_child(mi)


func _find_anim(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := _find_anim(c)
		if r != null:
			return r
	return null


# ---------------------------------------------------------------- behaviour
func interact_point() -> Vector3:
	return global_position + Vector3(0, 1.2 * _scale, 0)


func get_prompt() -> String:
	return Loc.t("p_talk") if talk else ""


func interact(_p: Node) -> void:
	if talk:
		GameState.npc_talked.emit(npc_id)


func face_point(p: Vector3, instant: bool = false) -> void:
	var d := p - global_position
	d.y = 0.0
	if d.length() < 0.05:
		return
	var yaw := atan2(-d.x, -d.z)
	rotation.y = yaw if instant else lerp_angle(rotation.y, yaw, 0.12)


func deactivate() -> void:
	set_physics_process(false)
	set_process(false)
	visible = false
	remove_from_group("interactable")


func _target_pos() -> Vector3:
	var veh: Node = GameState.vehicle
	if veh != null and is_instance_valid(veh) and veh.get("driver") != null:
		return (veh as Node3D).global_position
	return (GameState.player as Node3D).global_position


func _lit_and_seen() -> Array:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return [false, false]
	var to := global_position + Vector3(0, 1.0, 0) - cam.global_position
	var d := to.length()
	if d < 0.1:
		return [true, true]
	var facing := (-cam.global_transform.basis.z).dot(to / d)
	var seen := facing > 0.45 and d < 32.0
	var veh: Node = GameState.vehicle
	var driving := veh != null and is_instance_valid(veh) and veh.get("driver") != null
	var lit := false
	if driving:
		lit = (facing > 0.5 and d < 24.0) or d < 9.0
	else:
		var fl: Variant = (GameState.player as Node).get("flashlight")
		lit = fl != null and (fl as Node3D).visible and facing > 0.88 and d < 22.0
	return [lit, seen]


func _physics_process(delta: float) -> void:
	_t += delta
	_moving = false
	_caught_cd = maxf(0.0, _caught_cd - delta)
	if GameState.player == null:
		return
	var ppos := (GameState.player as Node3D).global_position
	if (mode == "patrol" or mode == "idle") and global_position.distance_squared_to(ppos) > 8100.0:
		return
	match mode:
		"patrol":
			_do_patrol(delta)
		"follow":
			var tp := ppos
			var d := tp - global_position
			d.y = 0.0
			if d.length() > 2.0:
				var step := minf(d.length() - 1.8, (4.4 if d.length() > 6.0 else 3.0) * delta)
				global_position += d.normalized() * step
				face_point(tp)
				_moving = true
		"hunter", "watcher":
			var tp2 := _target_pos()
			var d2 := tp2 - global_position
			d2.y = 0.0
			var dist := d2.length()
			var info := _lit_and_seen()
			var lit: bool = info[0]
			var seen: bool = info[1]
			if lit:
				if mode == "hunter" and dist < 14.0:
					global_position -= d2.normalized() * 2.2 * delta     # flee from the light
					face_point(tp2)
			elif mode == "watcher" and seen:
				pass                                                         # frozen while watched
			elif dist < 38.0:
				global_position += d2.normalized() * speed * delta
				_moving = true
				if dist < 1.25 and _caught_cd <= 0.0:
					_caught_cd = 3.0
					GameState.creature_caught.emit()
			if not lit:
				face_point(tp2)
		_:
			if look_at_player and ppos.distance_to(global_position) < 7.0:
				face_point(ppos)
	_animate(delta)


func _do_patrol(delta: float) -> void:
	if _pause > 0.0:
		_pause -= delta
		return
	var goal := patrol_b if _target_b else patrol_a
	var d := goal - global_position
	d.y = 0.0
	if d.length() < 0.4:
		_target_b = not _target_b
		_pause = randf_range(1.5, 4.0)
		return
	global_position += d.normalized() * speed * delta
	face_point(goal)
	_moving = true


func _animate(delta: float) -> void:
	if _anim != null:
		var want := "walk" if _moving else "idle"
		if _anim.has_animation(want) and _anim.current_animation != want:
			_anim.play(want)
		return
	# life: breathing, idle head movement, blinking, talking nods
	_blink_t -= delta
	if _blink_t <= 0.0:
		_blink_t = randf_range(2.5, 5.5)
		_blink_phase = 0.13
	_blink_phase = maxf(0.0, _blink_phase - delta)
	for lid in _lids:
		(lid as Node3D).visible = _blink_phase > 0.0
	_root.scale = Vector3.ONE * _scale * (1.0 + sin(_t * 1.7) * 0.004)
	if _head != null:
		var nod := sin(_t * 9.0) * 0.06 if _talking else sin(_t * 0.3) * 0.03
		_head.rotation.x = lerpf(_head.rotation.x, nod, 0.2)
		if not traits.has("zombie"):
			_head.rotation.y = lerpf(_head.rotation.y, sin(_t * 0.4) * 0.14 + (sin(_t * 5.0) * 0.05 if _talking else 0.0), 0.1)
	if _moving:
		_phase += delta * speed * 5.0
		var sw := sin(_phase) * 0.55
		for i in range(_legs.size()):
			var ph := sw if i % 2 == 0 else -sw
			(_legs[i] as Node3D).rotation.x = ph
			if i < _knees.size():
				(_knees[i] as Node3D).rotation.x = maxf(0.0, -ph) * 1.1
		if not traits.has("zombie"):
			for i in range(_arms.size()):
				(_arms[i] as Node3D).rotation.x = -sw * 0.7 if i % 2 == 0 else sw * 0.7
				if i < _elbows.size():
					(_elbows[i] as Node3D).rotation.x = -0.35
		_root.position.y = absf(sin(_phase)) * 0.03
	else:
		for i in range(_legs.size()):
			(_legs[i] as Node3D).rotation.x = lerpf((_legs[i] as Node3D).rotation.x, 0.0, 0.2)
			if i < _knees.size():
				(_knees[i] as Node3D).rotation.x = lerpf((_knees[i] as Node3D).rotation.x, 0.0, 0.2)
		if not traits.has("zombie"):
			for i in range(_arms.size()):
				var gesture := (-0.5 + sin(_t * 4.0) * 0.25) if (_talking and i == 1) else 0.0
				(_arms[i] as Node3D).rotation.x = lerpf((_arms[i] as Node3D).rotation.x, gesture, 0.15)
				if i < _elbows.size():
					var bend := -0.9 if (_talking and i == 1) else -0.12
					(_elbows[i] as Node3D).rotation.x = lerpf((_elbows[i] as Node3D).rotation.x, bend, 0.15)
		_root.position.y = sin(_t * 1.6) * 0.008
