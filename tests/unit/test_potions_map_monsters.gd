extends TestSuite
## Potions, the world map's fast travel, the new monsters and elite packs.

const WORLD := "res://data/world/world.tres"


func _belt(inventory: Inventory) -> PotionBelt:
	return PotionBelt.new(load("res://data/rpg/potions.tres") as PotionConfig, inventory)


func _vitals() -> PlayerVitals:
	var progress := PlayerProgress.new(load("res://data/rpg/progression.tres") as ProgressionConfig,
			load("res://data/rpg/skills.tres") as SkillTree)
	var stats := PlayerStats.new(progress, load("res://data/rpg/skills.tres") as SkillTree,
			Inventory.new(4), load("res://data/rpg/progression.tres") as ProgressionConfig)
	return PlayerVitals.new(load("res://data/player.tres") as PlayerConfig, stats)


func _swarm() -> SwarmManager:
	var swarm := SwarmManager.new()
	swarm.config = load("res://data/swarm.tres") as SwarmConfig
	swarm.setup(72.0, null, null, 256, 8)
	return swarm


func _type_named(name: String) -> int:
	var types := (load("res://data/swarm.tres") as SwarmConfig).enemy_types
	for t in types.size():
		if types[t].display_name == name:
			return t
	return -1


func test_a_new_belt_gets_starting_potions_once() -> void:
	var inventory := Inventory.new(8)
	var belt := _belt(inventory)
	check_eq(inventory.potion_count(PotionBelt.Kind.HEALTH), 0, "no potions before filling")
	check(belt.fill_starting(), "a new belt is filled")
	check_eq(inventory.potion_count(PotionBelt.Kind.HEALTH), belt.config.starting_count, "health")
	check_eq(inventory.potion_count(PotionBelt.Kind.MANA), belt.config.starting_count, "mana")
	inventory.add_potions(PotionBelt.Kind.HEALTH, -inventory.potion_count(0), belt.config.max_carry)
	check(not belt.fill_starting(), "an emptied belt is not refilled for free")
	check_eq(inventory.potion_count(PotionBelt.Kind.HEALTH), 0, "still empty")


func test_drinking_restores_and_has_a_cooldown() -> void:
	var inventory := Inventory.new(8)
	var belt := _belt(inventory)
	belt.fill_starting()
	var vitals := _vitals()
	vitals.health = 1.0
	var start := inventory.potion_count(PotionBelt.Kind.HEALTH)
	check(belt.drink(PotionBelt.Kind.HEALTH, vitals), "drank")
	check(vitals.health > 1.0, "health came back (%.1f)" % vitals.health)
	check_eq(inventory.potion_count(PotionBelt.Kind.HEALTH), start - 1, "one used")
	var after := vitals.health
	check(not belt.drink(PotionBelt.Kind.HEALTH, vitals), "cooling down")
	check_eq(vitals.health, after, "nothing more restored")
	belt.cooldowns[PotionBelt.Kind.HEALTH].tick(belt.config.cooldown + 0.1)
	check(belt.drink(PotionBelt.Kind.HEALTH, vitals), "ready again")
	# Mana works the same way.
	vitals.mana = 0.0
	check(belt.drink(PotionBelt.Kind.MANA, vitals), "drank mana")
	check(vitals.mana > 0.0, "mana came back")


func test_an_empty_belt_says_so() -> void:
	var inventory := Inventory.new(8)
	var belt := _belt(inventory)
	inventory.add_potions(PotionBelt.Kind.MANA, 0, belt.config.max_carry)
	var ran_out := [0]
	belt.ran_out.connect(func(_kind: int) -> void: ran_out[0] += 1)
	check(not belt.drink(PotionBelt.Kind.MANA, _vitals()), "nothing to drink")
	check_eq(ran_out[0], 1, "ran_out fired")


func test_buying_costs_geon_and_respects_the_limit() -> void:
	var inventory := Inventory.new(8)
	var belt := _belt(inventory)
	belt.fill_starting()
	check(belt.price(30) > belt.price(1), "potions cost more at higher levels")
	inventory.stones = 0
	check_eq(belt.buy(PotionBelt.Kind.HEALTH, 1), 0, "no Geon, no potions")
	inventory.stones = 100000
	var before := inventory.potion_count(PotionBelt.Kind.HEALTH)
	var bought := belt.buy(PotionBelt.Kind.HEALTH, 1)
	check_eq(bought, belt.config.buy_amount, "bought a batch")
	check_eq(inventory.potion_count(PotionBelt.Kind.HEALTH), before + bought, "added")
	check_eq(inventory.stones, 100000 - belt.price(1) * bought, "paid")
	inventory.add_potions(PotionBelt.Kind.HEALTH, 1000, belt.config.max_carry)
	check_eq(inventory.potion_count(PotionBelt.Kind.HEALTH), belt.config.max_carry, "capped")
	check_eq(belt.buy(PotionBelt.Kind.HEALTH, 1), 0, "a full belt buys nothing")


func test_monsters_drop_potions_now_and_then() -> void:
	var inventory := Inventory.new(8)
	var belt := _belt(inventory)
	belt.fill_starting()
	var found := belt.roll_drops(20000)
	check(found[0] > 0 and found[1] > 0, "both kinds drop (%d, %d)" % [found[0], found[1]])
	check(found[0] + found[1] < 2000, "but rarely (%d)" % (found[0] + found[1]))
	check(inventory.potion_count(0) <= belt.config.max_carry, "never past the limit")


func test_potions_and_visited_regions_save() -> void:
	var progress := PlayerProgress.new(load("res://data/rpg/progression.tres") as ProgressionConfig,
			load("res://data/rpg/skills.tres") as SkillTree)
	var inventory := Inventory.new(8)
	inventory.potions = PackedInt32Array([7, 3])
	check(progress.visit(4), "first visit")
	check(not progress.visit(4), "second visit is not new")
	progress.visit(11)
	var text := JSON.stringify(SaveCodec.encode(progress, inventory, 1))
	var p2 := PlayerProgress.new(load("res://data/rpg/progression.tres") as ProgressionConfig,
			load("res://data/rpg/skills.tres") as SkillTree)
	var inv2 := Inventory.new(8)
	SaveCodec.decode(JSON.parse_string(text), p2, inv2, load("res://data/rpg/jobs.tres") as JobTree,
			50, 10)
	check_eq(inv2.potions[0], 7, "health potions")
	check_eq(inv2.potions[1], 3, "mana potions")
	check(p2.has_visited(4) and p2.has_visited(11), "visited regions")
	check(not p2.has_visited(5), "only those")
	# A save from before potions still gets the starting ones.
	var old := Inventory.new(8)
	SaveCodec.decode({"version": 1}, p2, old, load("res://data/rpg/jobs.tres") as JobTree, 50, 10)
	check(_belt(old).fill_starting(), "an old save gets starting potions")


func test_fast_travel_lands_clear_of_camps() -> void:
	var config := load(WORLD) as WorldConfig
	var map := WorldMap.new(config)
	for region in config.regions.size():
		var at := map.waypoint(region)
		check_eq(map.region_at(at), region, "region %d's waypoint is inside it" % region)
		for s in map.overworld_sites.size():
			check(map.overworld_sites.centers[s].distance_to(at) >= config.keep_clear_radius,
					"no camp on region %d's waypoint" % region)
		if config.regions[region].is_town:
			check_eq(at, map.town_spawn(), "the town's waypoint is the spawn")


func test_new_monsters_charge_cast_and_burst() -> void:
	var types := (load("res://data/swarm.tres") as SwarmConfig).enemy_types
	var hound := _type_named("Gorehound")
	var caster := _type_named("Hexcaller")
	var bloater := _type_named("Blightbloater")
	check(hound >= 0 and caster >= 0 and bloater >= 0, "the three new monsters exist")
	check(types[hound].charge_multiplier > 1.0, "hounds charge")
	check(types[caster].shot_damage > 0.0 and types[caster].hold_range > 0.0, "casters shoot from range")
	check(types[bloater].burst_damage > 0.0, "bloaters burst")
	var config := load(WORLD) as WorldConfig
	var specials := {}
	for r in config.regions:
		if r.special_type >= 0:
			specials[r.special_type] = true
	check(specials.size() == 3, "every new monster appears in some region (%d)" % specials.size())


func test_a_bloater_bursts_on_a_player_standing_close() -> void:
	var types := (load("res://data/swarm.tres") as SwarmConfig).enemy_types
	var bloater := _type_named("Blightbloater")
	var bursts := DeathBursts.new(types)
	var state := SwarmState.new(16)
	state.spawn(Vector2(1, 0), bloater, 10.0)
	state.spawn(Vector2(40, 0), bloater, 10.0)
	state.spawn(Vector2(0, 1), 0, 10.0)  # a goblin: no burst
	for i in state.count:
		state.health[i] = 0.0
	var dead := state.remove_dead()
	check_eq(dead, 3, "all three died")
	var taken := bursts.burst(state, dead, Vector2.ZERO, 0.5, 2.0)
	check_near(taken, types[bloater].burst_damage * 2.0, 0.001, "only the near bloater hurts")
	check_near(bursts.burst(state, dead, Vector2(200, 0), 0.5, 1.0), 0.0, 0.001, "far away is safe")


func test_casters_shoot_the_player_in_range() -> void:
	var swarm := _swarm()
	var caster := _type_named("Hexcaller")
	var shots := EnemyShots.new()
	shots.setup(load("res://data/abilities/enemy_shots.tres") as EnemyShotConfig,
			swarm.config.enemy_types, null)
	var vitals := _vitals()
	for k in 6:
		swarm.spawn_at(Vector2(6, 0).rotated(k), caster, -1, true)
	var taken := 0.0
	var fired := 0
	for n in 300:
		swarm.simulate(1.0 / 60.0, Vector2.ZERO, 0.5)
		swarm.resolve_deaths()
		taken += shots.tick(1.0 / 60.0, swarm, Vector2.ZERO, 0.5, vitals, 1.0)
		fired = maxi(fired, shots.active_count())
	check(fired > 0, "casters fired")
	check(taken > 0.0, "shots hit the player (%.1f)" % taken)
	shots.clear()
	check_eq(shots.active_count(), 0, "cleared")
	shots.free()
	swarm.free()


func test_elite_packs_are_tougher_bigger_and_led_by_a_champion() -> void:
	var config := load(WORLD) as WorldConfig
	var elites := config.elites
	check(elites != null, "the world has elite tuning")
	var swarm := _swarm()
	var director := CampDirector.new(config, swarm)
	var sites := CampSites.new()
	var plain := sites.add(Vector2(-10, 0), 6, 5, 0.0)
	sites.set_types(plain, 0, 0)
	var elite := sites.add(Vector2(10, 0), 6, 5, 0.0)
	sites.set_types(elite, 0, 0)
	sites.elite[elite] = EliteConfig.Affix.SWIFT
	director.use_sites(sites)
	var woke := [0]
	director.elite_woke.connect(func(_camp: int) -> void: woke[0] += 1)
	swarm.simulate(0.1, Vector2(0, 60), 0.5)
	director.tick(Vector2(0, 60))
	var state := swarm.state
	var plain_health := 0.0
	var champions := 0
	var members := 0
	for i in state.count:
		if state.camp_ids[i] == plain:
			plain_health = state.health[i]
			check_eq(state.elite[i], 0, "plain members are not elite")
			check_near(state.scale[i], 1.0, 0.001, "plain size")
	for i in state.count:
		if state.camp_ids[i] != elite:
			continue
		members += 1
		check(state.elite[i] > 0, "elite member glows")
		check(state.scale[i] > 1.0, "elite member is bigger")
		check(state.power[i] > 1.0, "elite member hits harder")
		check(state.speed_scale[i] > 1.0, "swift members are faster")
		check(state.health[i] > plain_health * 1.5, "elite member is tougher")
		if state.elite[i] == 2:
			champions += 1
	check_eq(members, 6, "the whole elite pack spawned")
	check_eq(champions, 1, "one champion")
	director.lure(Vector2(10, 0), 3.0)
	check_eq(woke[0], 1, "waking the pack announces it")
	check(elites.health_for(EliteConfig.Affix.STALWART, false)
			> elites.health_for(EliteConfig.Affix.SWIFT, false), "stalwart is tougher")
	check(elites.damage_for(EliteConfig.Affix.BRUTAL, false)
			> elites.damage_for(EliteConfig.Affix.SWIFT, false), "brutal hits harder")
	swarm.free()


func test_the_world_rolls_some_elite_camps() -> void:
	var map := WorldMap.new(load(WORLD) as WorldConfig)
	var sites := map.overworld_sites
	var elite := 0
	for s in sites.size():
		if sites.elite[s] != 0:
			elite += 1
			check_eq(sites.has_boss[s], 0, "boss camps are never elite")
	check(elite > 0 and elite < sites.size() / 3, "a few elite camps (%d of %d)" % [elite,
			sites.size()])
