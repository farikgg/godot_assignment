class_name RewardButton
extends Button
## "Watch ad: +1 heart next level" (level select, win screen). Shown only when AdService has a
## rewarded ad ready or the bonus is already waiting; hidden wherever ads do not exist (desktop,
## editor). The heart comes only from the ad's earned-reward callback, never from this button.

const OFFER_KEY: StringName = &"ADS_REWARD_BUTTON"
const READY_KEY: StringName = &"ADS_REWARD_READY"

func _ready() -> void:
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pressed.connect(_on_pressed)
	AdService.reward_state_changed.connect(refresh)
	AdService.availability_changed.connect(func(_available: bool) -> void: refresh())
	refresh()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		refresh()

func refresh() -> void:
	visible = AdService.is_reward_offer_visible()
	disabled = not AdService.can_watch_reward()
	text = tr(READY_KEY if AdService.has_pending_bonus() else OFFER_KEY)

func _on_pressed() -> void:
	AdService.show_rewarded()
