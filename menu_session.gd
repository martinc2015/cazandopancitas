extends Node

func _ready() -> void:
	$Distrito.get_node("Explorador").call("set_locked", true)
