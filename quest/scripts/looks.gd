class_name Looks
extends RefCounted
## Makes every guard someone else: thin, broad or heavy, taller or shorter, in other
## clothes and with another gun. It depends on the building and the guard only, so a guard
## looks the same every time.

enum Build { USUAL, THIN, HEAVY }

const SHAPES := {Build.THIN: "res://models/guard_thin.res", Build.HEAVY: "res://models/guard_heavy.res"}  # made by tools/make-guards.gd
## Clothes, and what is worn over them.
const CLOTHES := [
	[Color(0.24, 0.27, 0.32), Color(0.09, 0.095, 0.105)], [Color(0.33, 0.32, 0.25), Color(0.12, 0.115, 0.095)],
	[Color(0.17, 0.2, 0.29), Color(0.17, 0.175, 0.19)], [Color(0.4, 0.38, 0.35), Color(0.13, 0.12, 0.12)],
	[Color(0.2, 0.26, 0.22), Color(0.08, 0.09, 0.08)], [Color(0.29, 0.22, 0.21), Color(0.1, 0.085, 0.085)],
]
const SKINS := [Color(0.72, 0.55, 0.44), Color(0.5, 0.34, 0.25), Color(0.8, 0.64, 0.54), Color(0.34, 0.23, 0.17), Color(0.62, 0.45, 0.33)]

## { build, tall, wide, clothes, skin, gun } of the n-th guard on a floor.
static func pick(salt: int, n: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	# Neighbors always differ: each starts somewhere else in the same order.
	var build := (rng.randi() + n) % 3
	var gun := (rng.randi() + n) % 3
	var clothes := (rng.randi() + n * (1 + rng.randi() % 2 * 4)) % CLOTHES.size()
	var skin := (rng.randi() + n * 2) % SKINS.size()
	var high: float = [0.0, 1.0, 0.35, 0.7][(rng.randi() + n) % 4]
	return {"build": build, "gun": gun, "tall": lerpf(0.93, 1.06, high), "clothes": CLOTHES[clothes], "skin": SKINS[skin]}


## Changes the model's meshes to another build.
static func shape(model: Node3D, build: Build) -> void:
	if not SHAPES.has(build):
		return
	var other: Resource = load(SHAPES[build])
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D"):
		part.mesh = other.get_meta(String(part.name))
