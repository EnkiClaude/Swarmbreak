class_name ProgressionConfig
extends Resource
## XP curve and what each level gives.

## XP to leave a level: xp_first_level * level^xp_power * xp_growth^(level - 1).
## The power keeps early levels quick; the gentle growth stretches the late
## ones, so kills per level climb smoothly all the way to max_level.
@export var xp_first_level: float = 16.0
@export var xp_power: float = 1.4
@export var xp_growth: float = 1.03
@export var max_level: int = 80
## Dying costs this share of the XP the current level needs; XP never drops
## below the start of the level, so a death never costs a level.
@export var death_xp_loss: float = 0.04
@export var skill_points_per_level: int = 1
@export var health_per_level: float = 6.0
@export var mana_per_level: float = 4.0
@export var level_up_color: Color = Color(0.6, 1.0, 0.5)
