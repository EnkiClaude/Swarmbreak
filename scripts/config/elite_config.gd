class_name EliteConfig
extends Resource
## Elite packs: now and then a camp is elite. Every member is tougher,
## hits harder, is bigger and glows (SwarmState.elite); its first member is
## a champion, tougher and bigger still. Each elite pack has one affix
## (Swift, Brutal or Stalwart) and pays out more loot when cleared.

enum Affix { NONE, SWIFT, BRUTAL, STALWART }

## Chance a camp is elite: open world, dungeons (not boss camps or spawners).
@export var overworld_chance: float = 0.1
@export var dungeon_chance: float = 0.15
## Every member: health, damage and size multipliers.
@export var health_multiplier: float = 2.2
@export var damage_multiplier: float = 1.3
@export var size: float = 1.15
## The champion, on top of the members' multipliers.
@export var champion_health: float = 5.0
@export var champion_damage: float = 1.4
@export var champion_size: float = 1.3
## Affix names, indexed by Affix (0 unused), and what each does.
@export var affix_names: PackedStringArray = ["", "Swift", "Brutal", "Stalwart"]
@export var swift_speed: float = 1.35
@export var brutal_damage: float = 1.6
@export var stalwart_health: float = 1.8
@export var color: Color = Color(1.0, 0.55, 0.15)

@export_group("Rewards")
## Clearing an elite pack: this many more drops, a better minimum rarity and
## more Geon.
@export var extra_drops: int = 3
@export var rarity_bonus: int = 1
@export var geon_multiplier: float = 2.0
## Elite camps that never clear (dungeons): extra drop chance per kill.
@export var kill_drop_chance: float = 0.06


func affix_name(affix: int) -> String:
	return affix_names[affix] if affix > 0 and affix < affix_names.size() else ""


## Health multiplier of an elite member (or champion) of an affix.
func health_for(affix: int, champion: bool) -> float:
	var mult := health_multiplier * (stalwart_health if affix == Affix.STALWART else 1.0)
	return mult * (champion_health if champion else 1.0)


func damage_for(affix: int, champion: bool) -> float:
	var mult := damage_multiplier * (brutal_damage if affix == Affix.BRUTAL else 1.0)
	return mult * (champion_damage if champion else 1.0)


func speed_for(affix: int) -> float:
	return swift_speed if affix == Affix.SWIFT else 1.0


func size_for(champion: bool) -> float:
	return size * (champion_size if champion else 1.0)
