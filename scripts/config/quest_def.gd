class_name QuestDef
extends Resource
## One quest: what to do, how many times, and what it gives. Quests run one
## after another (QuestList order), so the chain walks the player through
## the world: a region's camps, the dungeon behind its gate, a level to reach.

enum Goal {
	CLEAR_CAMPS,        ## Clear target camps (in region, if region >= 0).
	REACH_LEVEL,        ## Reach level target.
	VISIT_REGION,       ## Walk into region.
	SLAY_DUNGEON_BOSS,  ## Kill the boss of dungeon (target times).
	SLAY_ELITES,        ## Clear target elite packs, anywhere.
}
## EGG_CHOICE waits for the player to pick an egg on the PET tab; GIFTS are
## paid the moment the quest is done.
enum Reward { EGG_CHOICE, GIFTS }

@export var title: String = "Quest"
@export_multiline var description: String = ""
@export var goal: Goal = Goal.CLEAR_CAMPS
@export var target: int = 5
## CLEAR_CAMPS / VISIT_REGION: the region (-1: anywhere).
@export var region: int = -1
## SLAY_DUNGEON_BOSS: the dungeon.
@export var dungeon: int = -1
## What the count counts, for the HUD: "camps in Cedar Hollow".
@export var progress_label: String = "camps"
## The region the MAP tab marks for this quest (-1: none).
@export var map_region: int = -1
@export var reward: Reward = Reward.EGG_CHOICE
@export_group("Gifts")
@export var geon: int = 0
## XP as a share of the level the player is on (0.5 = half a level).
@export var xp_share: float = 0.0
## Potions of each kind.
@export var potions: int = 0
## An item of at least this rarity at the player's level (-1: none).
@export var item_rarity: int = -1
