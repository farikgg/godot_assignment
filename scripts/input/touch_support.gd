class_name TouchSupport
extends RefCounted
## Whether the on-screen touch controls are shown on this device. One rule for everyone: the
## touch controls layer and the Controls page's Touch layout section both ask here.

## Desktop builds show the touch controls too (needed for the course video); touch screens and
## phones always do. touch_controls.gd's show_on_desktop export defaults to this.
const SHOW_ON_DESKTOP: bool = true

## The rule on this device.
static func controls_visible(show_on_desktop: bool = SHOW_ON_DESKTOP) -> bool:
	return decide(show_on_desktop, DisplayServer.is_touchscreen_available(), OS.has_feature("mobile"))

## The rule itself, for tests: shown when allowed on desktop, or on a touch screen, or on a phone.
static func decide(show_on_desktop: bool, touchscreen: bool, mobile: bool) -> bool:
	return show_on_desktop or touchscreen or mobile
