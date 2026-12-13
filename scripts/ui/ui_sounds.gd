extends Node
## Autoload UiSounds (scenes/systems/ui_sounds.tscn, so the click can be set in the inspector):
## a click on every Button in any scene, menus and pause included.

@export var click_sound: AudioStream

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if click_sound == null:
		push_warning("UiSounds: click_sound is not set, buttons stay silent")
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		(node as BaseButton).pressed.connect(_play_click.bind(node))

func _play_click(_button: Node) -> void:
	# use `self` (autoload always in tree): navigation or list rebuilds may free `_button` mid-click
	Sfx.play(click_sound, self, true)
