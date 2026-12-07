class_name TouchConfig
extends Resource
## On-screen controls for touchscreens. Positions are fractions of the screen
## (0,0 top-left, 1,1 bottom-right); sizes are in viewport pixels at 1280x800.

## Show the controls even without a touchscreen (handy for testing on desktop).
@export var show_without_touchscreen: bool = false
## How far the thumb travels from where it landed for full deflection.
@export var stick_radius: float = 110.0
@export var knob_radius: float = 44.0
## Where the faint stick hints sit before a thumb lands.
@export var move_hint_position: Vector2 = Vector2(0.14, 0.74)
## Hold to fire bolts; drag from it to aim while firing.
@export var fire_button_position: Vector2 = Vector2(0.86, 0.76)
@export var fire_button_radius: float = 80.0
@export var nova_button_position: Vector2 = Vector2(0.75, 0.6)
@export var nova_button_radius: float = 58.0
@export var dodge_button_position: Vector2 = Vector2(0.71, 0.87)
@export var dodge_button_radius: float = 50.0
@export var lure_button_position: Vector2 = Vector2(0.9, 0.5)
@export var lure_button_radius: float = 50.0
@export var lure_color: Color = Color(1, 0.45, 0.3, 0.55)
@export var spawn_button_position: Vector2 = Vector2(0.6, 0.07)
@export var overlay_button_position: Vector2 = Vector2(0.4, 0.07)
@export var character_button_position: Vector2 = Vector2(0.5, 0.07)
@export var bag_button_position: Vector2 = Vector2(0.7, 0.07)
@export var zoom_button_position: Vector2 = Vector2(0.3, 0.07)
@export var small_button_radius: float = 38.0
## Health and mana potion buttons (left edge, above the move stick).
@export var health_potion_position: Vector2 = Vector2(0.05, 0.4)
@export var mana_potion_position: Vector2 = Vector2(0.05, 0.52)
@export var potion_button_radius: float = 32.0
## Active skill buttons (skill_1 .. skill_4), as screen fractions.
@export var skill_button_positions: PackedVector2Array = [
	Vector2(0.6, 0.86), Vector2(0.62, 0.71), Vector2(0.66, 0.5), Vector2(0.78, 0.36),
]
@export var skill_button_radius: float = 34.0
@export var skill_color: Color = Color(1, 0.55, 0.25, 0.5)
@export var color: Color = Color(1, 1, 1, 0.35)
@export var active_color: Color = Color(1, 1, 1, 0.7)
@export var nova_color: Color = Color(0.5, 0.85, 1, 0.55)
