class_name BossConfig
extends Resource
## Camp bosses: how tough they are, their ground slam, their second move
## and their rewards.

## A boss's second move, alternating with the slam (BossSystem). Each
## dungeon and the bigger regions name one (DungeonDef / RegionDef.boss_move).
enum Move {
	NONE,
	SUMMON,     ## Calls awake adds around itself.
	CHARGE,     ## Braces, then rushes at the player.
	ERUPTION,   ## Fire bursts under and around the player after a warning.
	SHOT_NOVA,  ## Fires a ring of shots in every direction.
}

@export var display_name: String = "Camp Warlord"
## Index of the boss in SwarmConfig.enemy_types.
@export var type_index: int = 2
## Most bosses in the swarm at once (camps streamed in near the player).
@export var max_active: int = 8
## Boss health multiplies by (1 + this) per camp level above 1.
@export var health_growth: float = 0.3

@export_group("Slam")
## Starts a slam when the player is this close.
@export var slam_trigger_range: float = 6.0
@export var slam_radius: float = 4.5
## Time between the warning ring appearing and the hit. Match the
## telegraph effect's duration.
@export var slam_windup: float = 1.1
@export var slam_cooldown: float = 4.0
@export var slam_damage: float = 32.0
@export var telegraph_effect: EffectType

@export_group("Second move")
## Display names per Move (0 unused), for the HUD.
@export var move_names: PackedStringArray = ["", "Summon", "Charge", "Eruption", "Shot Nova"]
## Seconds between second moves (the first comes sooner), and how close the
## player must be.
@export var move_cooldown: float = 7.0
@export var move_range: float = 18.0
## SUMMON: adds per cast, each with this share of the boss's full health.
@export var summon_count: int = 5
@export var summon_health_share: float = 0.04
@export var summon_radius: float = 3.0
## CHARGE: brace time (stunned, warning ring), rush speed and time, damage
## if it runs into the player.
@export var charge_windup: float = 0.8
@export var charge_speed: float = 16.0
@export var charge_time: float = 0.7
@export var charge_damage: float = 26.0
@export var charge_hit_radius: float = 1.6
## ERUPTION: spots (the first under the player), their radius, warning time
## and damage.
@export var eruption_count: int = 3
@export var eruption_radius: float = 2.6
@export var eruption_spread: float = 4.0
@export var eruption_windup: float = 1.1
@export var eruption_damage: float = 30.0
## SHOT_NOVA: brace time, then a ring of shots.
@export var nova_windup: float = 0.6
@export var nova_shots: int = 16
@export var nova_shot_damage: float = 14.0
@export var nova_shot_speed: float = 9.0
@export var nova_shot_range: float = 20.0
@export var nova_shot_color: Color = Color(1.0, 0.35, 0.2)
## Warning for the charge brace (eruptions use the slam telegraph, so match
## eruption_windup to it); a mark where each add appears.
@export var move_telegraph_effect: EffectType
@export var summon_effect: EffectType

@export_group("Rewards")
@export var extra_drops: int = 2
## 0 common, 1 magic, 2 rare.
@export var min_drop_rarity: int = 2
## Geon in the pile a slain boss drops, at level 1 (grows like other piles).
@export var geon: int = 12
## The boss health bar shows while an awake boss is this close.
@export var hud_range: float = 30.0
