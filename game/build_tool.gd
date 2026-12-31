class_name BuildTool
extends Node3D
## The held build tool: ghost previews, placing, piping and removing.

const GOOD := Color(0.35, 0.85, 0.5, 0.45)
const BAD := Color(0.95, 0.35, 0.4, 0.45)
const PORT_AIM := 0.45

var session: Session
var player: Player
var active := false
## Building kinds, plus "pipe".
var choices: Array[String] = []
var choice := 0
var turn := 0.0
## Why the current spot won't work, or "".
var problem := ""

var _ghost := MeshInstance3D.new()
var _good := ModelLibrary.ghost(GOOD)
var _bad := ModelLibrary.ghost(BAD)
var _markers: Array[MeshInstance3D] = []
var _marker_mesh := SphereMesh.new()
var _spot := {}
## Port the new pipe starts from, and the one being pointed at: [id, port] or [].
var _start := []
var _target := []


func _init() -> void:
	for kind in Tuning.building_kinds():
		if Tuning.building(kind, "buildable") and Tuning.building(kind, "offered", true):
			choices.append(kind)
	choices.insert(1, "pipe")
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)
	_marker_mesh.radius = 0.16
	_marker_mesh.height = 0.32


func label(kind: String) -> String:
	return "Pipe" if kind == "pipe" else Tuning.building(kind, "name")


func choose(change: int) -> void:
	choice = posmod(choice + change, choices.size())
	_start = []


func cancel() -> void:
	_start = []


func rotate_ghost() -> void:
	turn = wrapf(turn + (PI / 2 if Input.is_action_pressed("snap") else PI / 12), -PI, PI)


func click() -> void:
	if choices[choice] != "pipe":
		if not _spot.is_empty():
			session.request({"type": "place", "kind": choices[choice], "pos": _spot.pos, "yaw": _spot.yaw})
	elif not _target.is_empty():
		if _start.is_empty():
			_start = _target
		else:
			session.request({"type": "connect", "from": _start, "to": _target})
			_start = []


## Call every frame with what the player is looking at.
func refresh(looking_at: Dictionary) -> void:
	_ghost.visible = false
	_spot = {}
	_target = []
	problem = ""
	visible = active
	if not active:
		_start = []
		return
	if choices[choice] == "pipe":
		_preview_pipe(looking_at)
	else:
		_show_markers([])
		_preview_building(looking_at)


func _preview_building(looking_at: Dictionary) -> void:
	if looking_at.is_empty():
		return
	var kind := choices[choice]
	var pos: Vector3 = looking_at.position * Vector3(1, 0, 1)
	var yaw := turn
	var snapping := Input.is_action_pressed("snap")
	if snapping:
		pos = pos.snappedf(Tuning.value("world", "grid"))
		yaw = snappedf(yaw, PI / 2)
	if kind == "vacuum":
		var nest := _nest_near(pos)
		if nest:
			var away := (pos - nest.pos).normalized() if pos.distance_to(nest.pos) > 0.1 else Vector3.BACK
			yaw = atan2(away.x, away.z)
			if snapping:
				yaw = snappedf(yaw, PI / 2)
			else:
				pos = _beside_nest(nest, away, yaw)
	problem = session.world.placement_error(kind, pos, yaw)
	_spot = {"pos": pos, "yaw": yaw}
	_ghost.mesh = ModelLibrary.mesh(kind)
	_ghost.transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	_ghost.material_override = _bad if problem else _good
	_ghost.visible = true


func _nest_near(pos: Vector3) -> Nest:
	for building: Building in session.world.buildings.values():
		if building is Nest and building.pos.distance_to(pos) < 5.0:
			return building
	return null


## The closest spot to the nest that faces it without touching.
func _beside_nest(nest: Nest, away: Vector3, yaw: float) -> Vector3:
	var distance := 2.0
	while Footprint.gap(nest.pos + away * distance, yaw, Tuning.building("vacuum", "size"), nest.pos, nest.yaw, Tuning.building("nest", "size")) < 0.0:
		distance += 0.05
	return nest.pos + away * distance


func _preview_pipe(looking_at: Dictionary) -> void:
	var world := session.world
	if not _start.is_empty() and not world.buildings.has(_start[0]):
		_start = []
	var free := []
	var best := PORT_AIM
	for building: Building in world.buildings.values():
		for port in building.pipes.size():
			var at := building.port_position(port)
			var along := (at - player.eye()).dot(player.aim())
			if building.pipes[port] or world.is_port_covered(building, port) or along < 0.0 or along > Player.REACH:
				continue
			free.append([building.id, port])
			var off := at.distance_to(player.eye() + player.aim() * along)
			if off < best and [building.id, port] != _start:
				best = off
				_target = [building.id, port]
	_show_markers(free)
	if _start.is_empty():
		return
	var path: PipePath
	if _target:
		var plan := world.plan_pipe(_start, _target)
		problem = plan.error
		path = plan.path
	else:
		var from := world.buildings[_start[0]]
		var at := from.port_position(_start[1])
		var end: Vector3 = looking_at.get("position", player.eye() + player.aim() * 6.0)
		end.y = maxf(end.y, 1.0)
		path = PipePath.new(at, from.port_direction(_start[1]), end, end.direction_to(at))
	if path and path.length > 0.1:
		_ghost.mesh = PipeMesh.build(path)
		_ghost.transform = Transform3D.IDENTITY
		_ghost.material_override = _bad if problem else _good
		_ghost.visible = true


func _show_markers(ports: Array) -> void:
	while _markers.size() < ports.size():
		var marker := MeshInstance3D.new()
		marker.mesh = _marker_mesh
		marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(marker)
		_markers.append(marker)
	for i in _markers.size():
		_markers[i].visible = i < ports.size()
		if i < ports.size():
			_markers[i].position = session.world.buildings[ports[i][0]].port_position(ports[i][1])
			var picked: bool = ports[i] == _target or ports[i] == _start
			_markers[i].scale = Vector3.ONE * (1.6 if picked else 1.0)
			_markers[i].material_override = _good
