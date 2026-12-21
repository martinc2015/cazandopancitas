extends Node

const Touch := preload("res://touch_controls.gd")

func _ready() -> void:
	if OS.has_feature("web") and Touch.enabled():
		# The page started its native audio player inside the Jugar gesture.
		# Fall back to the game stream if the browser cannot use that track.
		_check_mobile_music()
	else:
		$Musica.play()
	# Web browsers require pointer lock to start inside a user gesture.
	if not OS.has_feature("web"):
		$Distrito.get_node("Explorador").call_deferred("set_locked", true)

func _check_mobile_music() -> void:
	var browser := JavaScriptBridge.get_interface("window")
	for attempt in range(8):
		var state: Variant = browser.call("cazandoMusic", "state")
		if state == "playing":
			return
		if state != "loading":
			break
		await get_tree().create_timer(0.5).timeout
	browser.call("cazandoMusic", "stop")
	$Musica.play()
