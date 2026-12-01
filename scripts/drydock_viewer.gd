extends Node3D
## The drydock on its own: `-- --start=drydock`. A damaged ship flies in
## and lands, the shop cards appear, a part is fitted, the hull is repaired
## and the ship flies out (12 s).

const Drydock = preload("res://scripts/drydock.gd")
const Shop = preload("res://scripts/shop.gd")

var dock: Node3D
var layer: CanvasLayer
var shop: Control
var t: float = 0.0
var step: int = 0


func _ready() -> void:
	Run.new_run()
	Run.cogs = 400
	Run.sector = 1
	dock = Drydock.new()
	add_child(dock)
	dock.set_hull(0.3)
	layer = CanvasLayer.new()
	add_child(layer)


func _process(delta: float) -> void:
	t += delta
	if step == 0 and t > 4.2:
		step = 1
		shop = Shop.new()
		layer.add_child(shop)
	elif step == 1 and t > 6.0:
		step = 2
		dock.ship.set_weapons({"rivet": 1, "seeker": 1}, true)
		dock.fitted()
	elif step == 2 and t > 8.0:
		step = 3
		dock.set_hull(1.0)
	elif step == 3 and t > 9.8:
		step = 4
		shop.queue_free()
		dock.depart()
	elif step == 4 and t > 12.6:
		get_tree().quit()
