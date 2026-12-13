class_name ClassList
extends Resource
## Every class the player may choose (on the CHARACTER tab, once). Until
## then the player plays default_class.

@export var classes: Array[ClassDef] = []
@export var default_class: int = 0
