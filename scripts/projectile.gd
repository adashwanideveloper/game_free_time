## A grenade in the air or a rocket on its way.
extends Node3D

signal burst(at: Vector3, id: String)
signal bounced(at: Vector3)

const Body := preload("res://scripts/body.gd")

var id := ""
var velocity := Vector3.ZERO
var _fuse := 2.6


func launch(kind: String, from: Vector3, speed: Vector3) -> void:
	id = kind
	velocity = speed
	add_child(Body.prop("rocket" if kind == "launcher" else "grenade"))
	global_position = from
	if kind == "launcher":
		_fuse = 4.0
		var light := OmniLight3D.new()
		light.light_color = Color("ffa040")
		light.light_energy = 3.0
		light.omni_range = 7.0
		add_child(light)


func _physics_process(delta: float) -> void:
	_fuse -= delta
	if id == "grenade":
		velocity.y -= 11.0 * delta
	var next := global_position + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, next, 1 | 4 if id == "launcher" else 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		next = hit["position"] + hit["normal"] * 0.06
		if id == "launcher":
			_fuse = 0.0
		else:
			if velocity.length() > 2.0:
				bounced.emit(next)
			velocity = velocity.bounce(hit["normal"]) * 0.38
	global_position = next
	if id == "launcher":
		look_at(global_position - velocity)
	elif velocity.length() > 1.0:
		rotate_x(delta * 9.0)
	if _fuse <= 0.0:
		burst.emit(global_position, id)
		queue_free()
