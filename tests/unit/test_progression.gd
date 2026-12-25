extends TestSuite


func _tree() -> SkillTree:
	return load("res://data/rpg/skills.tres") as SkillTree


func _progression() -> ProgressionConfig:
	return load("res://data/rpg/progression.tres") as ProgressionConfig


func _skill_index(tree: SkillTree, stat: int) -> int:
	for k in tree.skills.size():
		if tree.skills[k].stat == stat:
			return k
	return -1


func test_xp_levels_up_and_grants_points() -> void:
	var progress := PlayerProgress.new(_progression(), _tree())
	var first := progress.xp_to_next()
	check(first > 0.0, "xp needed for level 2")
	progress.add_xp(first * 0.5)
	check_eq(progress.level, 1, "half way is still level 1")
	progress.add_xp(first * 0.5 + 0.01)
	check_eq(progress.level, 2, "level 2")
	check_eq(progress.skill_points, 1, "one skill point")
	check(progress.xp_to_next() > first, "each level needs more")
	progress.add_xp(100000.0)
	check(progress.level > 5, "big xp gains several levels at once (%d)" % progress.level)


func test_skill_ranks_cap_and_cost_points() -> void:
	var tree := _tree()
	var progress := PlayerProgress.new(_progression(), tree)
	check(not progress.rank_up(0), "no points, no rank")
	progress.skill_points = 99
	for n in tree.skills[0].max_rank + 2:
		progress.rank_up(0)
	check_eq(progress.ranks[0], tree.skills[0].max_rank, "rank capped at max")
	check_eq(progress.skill_points, 99 - tree.skills[0].max_rank, "one point per rank")


func test_stats_combine_level_skills_and_items() -> void:
	var tree := _tree()
	var progression := _progression()
	var progress := PlayerProgress.new(progression, tree)
	var inventory := Inventory.new(4)
	var stats := PlayerStats.new(progress, tree, inventory, progression)
	var nova_skill := _skill_index(tree, PlayerStat.Id.NOVA_DAMAGE)
	progress.skill_points = 2
	progress.rank_up(nova_skill)
	progress.rank_up(nova_skill)
	var item := ItemData.new()
	item.slot = AffixDef.Slot.WEAPON
	item.stats = PackedInt32Array([PlayerStat.Id.NOVA_DAMAGE])
	item.values = PackedFloat32Array([0.1])
	inventory.add(item)
	progress.level = 3
	stats.recompute()
	check_near(stats.value(PlayerStat.Id.NOVA_DAMAGE), tree.skills[nova_skill].per_rank * 2 + 0.1,
			0.0001, "skills plus item")
	check_near(stats.value(PlayerStat.Id.MAX_HEALTH), progression.health_per_level * 2, 0.0001,
			"health from levels")


func test_vitals_follow_stats_and_armor() -> void:
	var tree := _tree()
	var progression := _progression()
	var progress := PlayerProgress.new(progression, tree)
	var inventory := Inventory.new(4)
	var stats := PlayerStats.new(progress, tree, inventory, progression)
	var config := load("res://data/player.tres") as PlayerConfig
	var vitals := PlayerVitals.new(config, stats)
	var armor := ItemData.new()
	armor.slot = AffixDef.Slot.ARMOR
	armor.stats = PackedInt32Array([PlayerStat.Id.MAX_HEALTH, PlayerStat.Id.ARMOR])
	armor.values = PackedFloat32Array([25.0, 0.5])
	inventory.add(armor)
	stats.recompute()
	vitals.refresh_maxima()
	check_near(vitals.max_health, config.max_health + 25.0, 0.001, "max health from item")
	vitals.reset()
	var taken := vitals.take_damage(10.0, 0.0)
	check_near(taken, 5.0, 0.001, "50% damage reduction")


func test_stat_descriptions_keep_small_decimals() -> void:
	check_eq(PlayerStat.describe(PlayerStat.Id.MANA_PER_KILL, 0.15), "+0.15 mana per kill",
			"two decimals")
	check_eq(PlayerStat.describe(PlayerStat.Id.MAX_HEALTH, 15.0), "+15 max health", "whole number")
	check_eq(PlayerStat.describe(PlayerStat.Id.NOVA_DAMAGE, 0.12), "+12% nova damage", "percent")
	check_eq(PlayerStat.describe(PlayerStat.Id.EVASION, 0.004), "+0.4% evasion",
			"small shares keep a decimal instead of showing +0%")
	check_eq(PlayerStat.describe_delta(PlayerStat.Id.EVASION, -0.003), "-0.3%", "small delta")


func test_deep_frost_raises_the_nova_slow() -> void:
	var tree := _tree()
	var k := _skill_index(tree, PlayerStat.Id.FROST_SLOW)
	check(k >= 0, "a frost slow skill")
	check(tree.skills[k].per_rank * tree.skills[k].max_rank > 0.0, "it adds slow")
	var nova := load("res://data/abilities/nova.tres") as NovaConfig
	var cap := PlayerStat.CAPS[PlayerStat.Id.FROST_SLOW]
	check(nova.slow_factor * (1.0 - cap) > 0.0, "enemies still crawl at the cap")
	check_eq(PlayerStat.NAMES.size(), PlayerStat.COUNT, "a name per stat")
	check_eq(PlayerStat.IS_PERCENT.size(), PlayerStat.COUNT, "a kind per stat")
	check_eq(PlayerStat.CAPS.size(), PlayerStat.COUNT, "a cap per stat")


func test_level_cap_reaches_the_world() -> void:
	var config := _progression()
	var world := load("res://data/world/world.tres") as WorldConfig
	var top := 0
	for r in world.regions:
		top = maxi(top, r.level)
	for d in world.dungeons:
		top = maxi(top, d.level)
	check(config.max_level >= top, "max level %d reaches the world's top level %d"
			% [config.max_level, top])


func test_kills_per_level_climb_smoothly() -> void:
	# Kills of an ordinary monster at the player's own level needed per level:
	# a few at first, a few thousand near the cap, and never a cliff.
	var world := load("res://data/world/world.tres") as WorldConfig
	var progress := PlayerProgress.new(_progression(), _tree())
	var last := 0.0
	var total := 0.0
	for level in range(1, _progression().max_level):
		progress.level = level
		var kills := progress.xp_to_next() / (1.0 + world.xp_growth * (level - 1))
		check(kills >= last * 0.95, "level %d needs no fewer kills than the last" % level)
		check(level < 8 or kills <= last * 1.15, "level %d is no cliff (%d after %d)"
				% [level, kills, last])
		last = kills
		total += kills
	check(last < 6000.0, "the last level takes %d kills, not an eternity" % last)
	check(total < 250000.0, "%d kills from 1 to the cap" % total)


func test_death_costs_some_xp_but_never_a_level() -> void:
	var config := _progression()
	var progress := PlayerProgress.new(config, _tree())
	progress.level = 10
	progress.xp = progress.xp_to_next() * 0.5
	var before := progress.xp
	var lost := progress.lose_death_xp()
	check_near(lost, progress.xp_to_next() * config.death_xp_loss, 0.001, "a small share lost")
	check_near(progress.xp, before - lost, 0.001, "taken from the bar")
	progress.xp = 1.0
	check_near(progress.lose_death_xp(), 1.0, 0.001, "only what the level holds")
	check_eq(progress.xp, 0.0, "the bar stops at empty")
	check_eq(progress.level, 10, "still level 10")


func test_banked_xp_turns_into_levels() -> void:
	var progress := PlayerProgress.new(_progression(), _tree())
	progress.level = 30
	progress.xp = progress.xp_to_next() * 3.0
	progress.add_xp(0.0)
	check(progress.level > 30, "an old save's banked XP becomes levels (%d)" % progress.level)
	check(progress.xp < progress.xp_to_next(), "and the bar is no longer overfull")


func test_big_breaks_pay_bonus_xp() -> void:
	var config := _progression()
	var min_kills := config.break_bonus_min_kills
	check_eq(PlayerProgress.break_bonus(config, 1), 0.0, "a single kill pays no bonus")
	check_eq(PlayerProgress.break_bonus(config, min_kills), 0.0, "nor a small break")
	check_near(PlayerProgress.break_bonus(config, min_kills + 10),
			10.0 * config.break_bonus_per_kill, 0.0001, "each kill past the minimum adds")
	check_near(PlayerProgress.break_bonus(config, 100000), config.break_bonus_max, 0.0001,
			"capped")
	check_eq(PlayerProgress.break_bonus(null, 500), 0.0, "no config, no bonus")
