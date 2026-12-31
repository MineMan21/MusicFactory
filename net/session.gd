class_name Session
extends Node
## The only way for a player's actions to reach the world.
##
## Every action is a request to the host. Playing alone means being a host with
## no guests, so requests are answered straight away. Later, a guest's requests
## will travel over the network, so don't rely on an instant answer: listen to
## [signal answered] instead.

signal answered(command: Dictionary, result: Dictionary)

const HOST := 1

var world: World
var local_player: int = HOST


func start_host(p_world: World) -> void:
	world = p_world
	world.add_player(local_player)


func request(command: Dictionary) -> void:
	answered.emit(command, world.apply(local_player, command))


func inventory() -> Inventory:
	return world.inventories[local_player]


func carried() -> Array:
	return world.carried[local_player]
