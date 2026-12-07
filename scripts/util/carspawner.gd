extends Node3D

## attaches to marker 3D nodes (rename to Slot1 Slot2 etc..)

@export var car_scene: PackedScene 
@onready var start_grid: Node3D = $Track/StartGrid 

func spawn_cars(grid_order: Array) -> void:
    var slots := start_grid.get_children()
    for i in grid_order.size():
        var car = car_scene.instantiate()
        add_child(car)
        car.global_transform = slots[i].global_transform 
        car.racer_name = grid_order[i].name 
        car.grid_position = i + 1