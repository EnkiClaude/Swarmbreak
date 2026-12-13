class_name ClassDef
extends Resource
## A character class: how its basic attack works (fire button), the stats it
## starts with, and which active skills it learns (ActiveSkillDef.class_tag
## == tag). The Frost Nova, the lure and the dodge belong to every class.

enum Attack {
	BOLTS,   ## Arcane bolts that burst on the first enemy (ProjectileSystem).
	CLEAVE,  ## A melee sweep in front of the player.
	ARROWS,  ## Fast bolts that pierce through enemies, with smaller bursts.
}

@export var display_name: String = "Class"
@export var tag: String = "mage"
@export_multiline var description: String = ""
@export var color: Color = Color.WHITE
@export var attack: Attack = Attack.BOLTS
@export var attack_name: String = "Arcane Bolts"
## Fire button: time between attacks and damage, times the bolt values.
@export var attack_interval_multiplier: float = 1.0
@export var attack_damage_multiplier: float = 1.0

@export_group("Cleave")
## The sweep lands this far ahead, hitting everything in its radius.
@export var cleave_reach: float = 1.8
@export var cleave_radius: float = 2.6
@export var cleave_knockback: float = 3.0
@export var cleave_effect: EffectType

@export_group("Arrows")
## Enemies an arrow bursts on before it stops, on top of job perks.
@export var arrow_pierce: int = 2
@export var arrow_burst_multiplier: float = 0.6

@export_group("Stats")
## Added to PlayerStats like job perks.
@export var stats: Array[PlayerStat.Id] = []
@export var values: PackedFloat32Array = []
