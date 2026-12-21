extends Node

func _ready() -> void:
	# Web browsers require pointer lock to start inside a user gesture.
	if not OS.has_feature("web"):
		$Distrito.get_node("Explorador").call_deferred("set_locked", true)
