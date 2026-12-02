extends AudioStreamPlayer


func _ready() -> void:
	finished.connect(_replay_music)
	play()


func _replay_music() -> void:
	play()
