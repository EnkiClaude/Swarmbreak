class_name SwarmTypeTable
extends RefCounted
## EnemyType tuning flattened into packed arrays so hot loops index by type id.

var types: Array[EnemyType]
var max_health: PackedFloat32Array
var xp: PackedFloat32Array
var max_speed: PackedFloat32Array
var acceleration: PackedFloat32Array
var body_radius: PackedFloat32Array
var separation_radius: PackedFloat32Array
var separation_strength: PackedFloat32Array
var contact_dps: PackedFloat32Array
var attack_reach: PackedFloat32Array
var knockback_resist: PackedFloat32Array
## Chargers (EnemyType.charge_*): range squared; multiplier 1 = no charge.
var charge_multiplier: PackedFloat32Array
var charge_period: PackedFloat32Array
var charge_time: PackedFloat32Array
var charge_range_sq: PackedFloat32Array
## Casters stop advancing inside this distance squared (0: never).
var hold_range_sq: PackedFloat32Array


func _init(p_types: Array[EnemyType]) -> void:
	types = p_types
	for t in types:
		max_health.append(t.max_health)
		xp.append(t.xp)
		max_speed.append(t.max_speed)
		acceleration.append(t.acceleration)
		body_radius.append(t.body_radius)
		separation_radius.append(t.separation_radius)
		separation_strength.append(t.separation_strength)
		contact_dps.append(t.contact_dps)
		attack_reach.append(t.attack_reach)
		knockback_resist.append(t.knockback_resist)
		charge_multiplier.append(t.charge_multiplier)
		charge_period.append(maxf(t.charge_period, 0.1))
		charge_time.append(t.charge_time)
		charge_range_sq.append(t.charge_range * t.charge_range)
		hold_range_sq.append(t.hold_range * t.hold_range)


func size() -> int:
	return types.size()
