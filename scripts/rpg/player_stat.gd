class_name PlayerStat
extends RefCounted
## The stats that skills and items can raise. Percent stats are summed and
## applied as (1 + total); flat stats are added to the base value.

enum Id {
	MAX_HEALTH,
	MAX_MANA,
	HEALTH_REGEN,
	MANA_REGEN,
	MOVE_SPEED,
	BOLT_DAMAGE,
	FIRE_RATE,
	NOVA_DAMAGE,
	NOVA_RADIUS,
	LURE_RADIUS,
	MANA_PER_KILL,
	DODGE_COOLDOWN,
	ARMOR,
	EVASION,
	FROST_SLOW,
}

const COUNT := 15
const NAMES: PackedStringArray = [
	"max health", "max mana", "health per second", "mana regeneration", "move speed",
	"attack damage", "attack speed", "nova damage", "nova radius", "lure radius",
	"mana per kill", "dodge cooldown reduction", "damage reduction", "evasion",
	"frost slow",
]
## 1 where the stat is a percentage (stored as 0.12 for +12%).
const IS_PERCENT: PackedByteArray = [0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 0, 1, 1, 1, 1]
## Highest total allowed, so stacking can't break the game.
const CAPS: PackedFloat32Array = [
	1e9, 1e9, 1e9, 1e9, 1.0, 1e9, 2.0, 1e9, 1.0, 1.5, 1e9, 0.6, 0.75, 0.85, 0.6,
]


## The size of a change, signed: "+4%", "-12", "+0.15".
static func describe_delta(stat: int, delta: float) -> String:
	if IS_PERCENT[stat] != 0:
		return ("+" if delta >= 0.0 else "-") + percent(absf(delta)) + "%"
	return ("+" if delta >= 0.0 else "-") + String.num(absf(delta), 2)


static func describe(stat: int, value: float) -> String:
	if IS_PERCENT[stat] != 0:
		return "+%s%% %s" % [percent(value), NAMES[stat]]
	# Up to two decimals, trailing zeros dropped: 15, 1.5, 0.15.
	return "+%s %s" % [String.num(value, 2), NAMES[stat]]


## A share as a percentage without the sign: 0.12 is "12", 0.004 is "0.4".
static func percent(share: float) -> String:
	var p := share * 100.0
	if absf(p) >= 10.0 or is_equal_approx(p, roundf(p)):
		return str(roundi(p))
	return String.num(p, 1)
