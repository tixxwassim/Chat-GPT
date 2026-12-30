class_name PlanarReflection
extends Node
## Cheap planar reflection for the wet road. A low-resolution camera, mirrored under the road
## surface, renders the nearby scene (buildings, lamps, windows, sky) into a SubViewport every few
## frames; the road shader samples that image with screen coordinates, so lights and neon signs
## appear mirrored in the asphalt. Costs one extra low-res render: it can be turned off in the menu.

const PLANE_Y := 0.06
const WIDTH := 384
const EVERY_N_FRAMES := 3

var enabled: bool = false

var _vp: SubViewport
var _cam: Camera3D
var _frame: int = 0


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(WIDTH, 176)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_vp.msaa_3d = Viewport.MSAA_DISABLED
	_vp.transparent_bg = false
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.near = 0.2
	_cam.far = 80.0
	_vp.add_child(_cam)
	_cam.current = true
	Mats.get_road_mat().set_shader_parameter("reflect_tex", _vp.get_texture())
	set_enabled(GameState.reflections)


func set_enabled(v: bool) -> void:
	enabled = v
	Mats.get_road_mat().set_shader_parameter("reflect_on", 1.0 if v else 0.0)
	if not v and _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _process(_delta: float) -> void:
	if not enabled or _vp == null:
		return
	_frame += 1
	if _frame % EVERY_N_FRAMES != 0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	var f := -cam.global_transform.basis.z
	if absf(f.y) > 0.995:
		return
	# mirror the camera about the road plane
	var pm := Vector3(p.x, 2.0 * PLANE_Y - p.y, p.z)
	var fm := Vector3(f.x, -f.y, f.z)
	_cam.global_position = pm
	_cam.look_at(pm + fm, Vector3.UP)
	_cam.fov = cam.fov
	var vs := get_viewport().get_visible_rect().size
	var h := maxi(64, int(round(float(WIDTH) * vs.y / maxf(vs.x, 1.0))))
	if _vp.size.y != h:
		_vp.size = Vector2i(WIDTH, h)
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
