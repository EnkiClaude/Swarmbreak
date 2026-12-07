class_name PotionBelt
extends RefCounted
## Drinks, buys and finds potions. The counts live in Inventory.potions (so
## they save with it); this owns the per-kind cooldowns and the rules:
## potion_health (D-pad up, R) and potion_mana (D-pad down, F) drink one,
## restoring a share of the maximum; buying works in town only (the menu
## checks); monsters drop them now and then (roll_drops()).

## A potion was drunk; amount is what it restored.
signal drunk(kind: int, amount: float)
## The button was pressed with none of that kind left.
signal ran_out(kind: int)

enum Kind { HEALTH, MANA }

const ACTIONS: PackedStringArray = ["potion_health", "potion_mana"]

var config: PotionConfig
var cooldowns: Array[Cooldown] = []

var _inventory: Inventory
var _rng := RandomNumberGenerator.new()


func _init(p_config: PotionConfig, inventory: Inventory) -> void:
	config = p_config
	_inventory = inventory
	for k in ACTIONS.size():
		cooldowns.append(Cooldown.new(config.cooldown))
	_rng.randomize()


## Counts cooldowns down and drinks on a button press.
func tick(delta: float, vitals: PlayerVitals) -> void:
	for k in cooldowns.size():
		cooldowns[k].tick(delta)
		if Input.is_action_just_pressed(ACTIONS[k]):
			drink(k, vitals)


## Drinks one of a kind if there is one and it's off cooldown. Returns
## whether it was drunk.
func drink(kind: int, vitals: PlayerVitals) -> bool:
	if vitals.is_dead() or not cooldowns[kind].is_ready():
		return false
	if _inventory.potion_count(kind) <= 0:
		ran_out.emit(kind)
		return false
	_inventory.add_potions(kind, -1, config.max_carry)
	cooldowns[kind].trigger()
	var amount: float
	if kind == Kind.HEALTH:
		amount = vitals.max_health * config.restore_fraction + config.restore_flat
		vitals.health = minf(vitals.health + amount, vitals.max_health)
	else:
		amount = vitals.max_mana * config.restore_fraction + config.restore_flat
		vitals.gain_mana(amount)
	drunk.emit(kind, amount)
	return true


## Geon for one potion at a player level.
func price(level: int) -> int:
	return roundi(config.price_base * (1.0 + config.price_growth * (level - 1)))


## How many one BUY gets: buy_amount, or fewer near the belt's limit.
func buy_amount(kind: int) -> int:
	return clampi(config.max_carry - _inventory.potion_count(kind), 0, config.buy_amount)


## Buys buy_amount() of a kind with Geon. Returns how many were bought.
func buy(kind: int, level: int) -> int:
	var amount := buy_amount(kind)
	var cost := price(level) * amount
	if amount <= 0 or _inventory.stones < cost:
		return 0
	_inventory.stones -= cost
	_inventory.add_potions(kind, amount, config.max_carry)
	return amount


## Rolls each kill for a potion and adds what dropped to the belt.
## Returns [health, mana] found.
func roll_drops(kills: int) -> PackedInt32Array:
	var found := PackedInt32Array([0, 0])
	for k in kills:
		if _rng.randf() < config.drop_chance:
			found[Kind.MANA if _rng.randf() < config.mana_share else Kind.HEALTH] += 1
	for kind in found.size():
		if found[kind] > 0:
			_inventory.add_potions(kind, found[kind], config.max_carry)
	return found


## A new character's belt (or an old save's first): kinds never given yet
## (-1) get starting_count. Returns whether any were given.
func fill_starting() -> bool:
	var given := false
	for kind in ACTIONS.size():
		if _inventory.potions[kind] < 0:
			_inventory.potions[kind] = config.starting_count
			given = true
	if given:
		_inventory.notify_changed()
	return given


func name_of(kind: int) -> String:
	return config.health_name if kind == Kind.HEALTH else config.mana_name


func color_of(kind: int) -> Color:
	return config.health_color if kind == Kind.HEALTH else config.mana_color
