class_name Player
extends CharacterBody3D
## First-person walking and looking.

const WALK := 6.0
const RUN := 11.0
const JUMP := 6.5
const GRAVITY := 18.0
const REACH := 14.0
const LOOK_SPEED := 0.0022

var camera := Camera3D.new()


func _init() -> void:
	collision_layer = 4
	collision_mask = WorldView.LAYER_SOLID
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	shape.shape.radius = 0.35
	shape.shape.height = 1.7
	shape.position.y = 0.85
	add_child(shape)
	camera.position.y = 1.6
	camera.fov = 80.0
	add_child(camera)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * LOOK_SPEED
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * LOOK_SPEED, -1.5, 1.5)


func _physics_process(delta: float) -> void:
	var keys := Input.get_vector("left", "right", "forward", "back")
	var speed := RUN if Input.is_action_pressed("sprint") else WALK
	var wanted := (basis * Vector3(keys.x, 0, keys.y)) * speed
	var grip := 60.0 if is_on_floor() else 15.0
	velocity.x = move_toward(velocity.x, wanted.x, grip * delta)
	velocity.z = move_toward(velocity.z, wanted.z, grip * delta)
	velocity.y -= GRAVITY * delta
	if is_on_floor() and Input.is_action_pressed("jump"):
		velocity.y = JUMP
	move_and_slide()
	var half: float = Tuning.map("half_size")
	position.x = clampf(position.x, -half, half)
	position.z = clampf(position.z, -half, half)


func eye() -> Vector3:
	return camera.global_position


func aim() -> Vector3:
	return -camera.global_basis.z


## What the crosshair is on: {"id": building or pipe id or 0, "position": Vector3},
## or empty if nothing is in reach.
func look_at_world() -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(eye(), eye() + aim() * REACH, WorldView.LAYER_SOLID | WorldView.LAYER_PIPE)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	return {"id": hit.collider.get_meta("id", 0), "position": hit.position}
