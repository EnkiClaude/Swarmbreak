class_name PotionConfig
extends Resource
## Health and mana potions (PotionBelt): what one restores, the shared
## cooldown, how many fit in the belt, what they cost in town and how often
## monsters drop them.

@export var health_name: String = "Health Potion"
@export var mana_name: String = "Mana Potion"
@export var health_color: Color = Color(0.95, 0.32, 0.3)
@export var mana_color: Color = Color(0.38, 0.62, 1.0)
## One potion restores this share of the maximum, plus a flat amount.
@export var restore_fraction: float = 0.4
@export var restore_flat: float = 30.0
## Seconds before the same kind can be drunk again.
@export var cooldown: float = 1.5
## Most of each kind the belt holds.
@export var max_carry: int = 99
## A new character starts with this many of each.
@export var starting_count: int = 5

@export_group("Shop")
## Geon per potion at level 1, growing per player level by price_growth.
@export var price_base: int = 12
@export var price_growth: float = 0.15
## How many one BUY press gets.
@export var buy_amount: int = 5

@export_group("Drops")
## Chance per kill that a potion drops into the belt; mana_share of them are
## mana potions.
@export var drop_chance: float = 0.012
@export var mana_share: float = 0.4
