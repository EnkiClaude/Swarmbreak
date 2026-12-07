class_name EnemyShotConfig
extends Resource
## Monster attacks beyond touching: casters' shots (EnemyShots) and the
## bursts of exploding monsters (DeathBursts). Per-type damage, range and
## speed are on EnemyType; this holds the shared look and limits.

## Most shots in flight at once.
@export var capacity: int = 256
## Radius of a shot's glowing ball, how high it flies and how close it must
## pass the player's body to hit.
@export var size: float = 0.22
@export var height: float = 1.0
@export var hit_radius: float = 0.3
## Shots live this much longer than it takes them to cross their range.
@export var lifetime_margin: float = 1.3
## Casters are checked in turns, a share of the swarm per frame.
@export var scan_slices: int = 4
## Where a shot hits the player.
@export var hit_effect: EffectType
## An exploder's burst, sized to its burst_radius.
@export var burst_effect: EffectType
