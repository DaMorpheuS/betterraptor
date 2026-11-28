extends Node3D
## Rotates itself around a local axis (propellers, rotors, cogs).

var axis: Vector3 = Vector3.UP
var speed: float = 20.0


func _process(delta: float) -> void:
	rotate_object_local(axis, speed * delta)
