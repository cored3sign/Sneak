class_name Guns
extends RefCounted
## The guards' guns, and how each is held. Every gun is one mesh with its colors in it.
## Its middle is where the right hand grips it, the barrel points to -z.

enum Kind { RIFLE, SHOTGUN, PISTOL }

const NAMES := ["AK-47", "shotgun", "handgun"]
const STEEL := Color(0.16, 0.165, 0.18)
const BLACK := Color(0.07, 0.072, 0.08)
const WOOD := Color(0.42, 0.22, 0.11)
const SHINE := Color(0.32, 0.33, 0.35)

## Where the gun is, on a guard who looks to -z: the grip, the way the barrel points and
## how far the chest turns, when carried and when aimed. `left` is the other hand's palm,
## from the grip.
const HOLDS := [
	{"carry": Vector3(0.13, 1.17, -0.25), "carry_to": Vector3(-0.55, -0.42, -0.72), "carry_turn": 0.32, "aim": Vector3(0.09, 1.40, -0.29), "aim_turn": 0.75, "left": Vector3(0, 0.035, -0.27)},
	{"carry": Vector3(0.13, 1.17, -0.25), "carry_to": Vector3(-0.55, -0.42, -0.72), "carry_turn": 0.32, "aim": Vector3(0.09, 1.40, -0.29), "aim_turn": 0.75, "left": Vector3(0, 0.025, -0.29)},
	{"carry": Vector3(0.02, 1.12, -0.33), "carry_to": Vector3(0.0, -0.62, -0.78), "carry_turn": 0.0, "aim": Vector3(0.01, 1.43, -0.44), "aim_turn": 0.0, "left": Vector3(-0.012, -0.012, -0.01)},
]

static var _meshes := {}


static func mesh(kind: Kind) -> ArrayMesh:
	if not _meshes.has(kind):
		var parts := []
		match kind:
			Kind.RIFLE:
				parts = [
					[Vector3(0.034, 0.105, 0.042), Vector3(0, -0.02, 0.012), BLACK, Vector3(-0.3, 0, 0)],  # grip
					[Vector3(0.042, 0.062, 0.27), Vector3(0, 0.065, -0.075), STEEL],  # receiver
					[Vector3(0.036, 0.022, 0.25), Vector3(0, 0.103, -0.07), BLACK],
					[Vector3(0.032, 0.07, 0.05), Vector3(0, 0.055, 0.085), WOOD, Vector3(0.12, 0, 0)],  # stock
					[Vector3(0.034, 0.095, 0.16), Vector3(0, 0.035, 0.18), WOOD, Vector3(0.16, 0, 0)],
					[Vector3(0.036, 0.115, 0.014), Vector3(0, 0.022, 0.262), BLACK, Vector3(0.16, 0, 0)],
					[Vector3(0.028, 0.075, 0.06), Vector3(0, 0.005, -0.125), BLACK, Vector3(0.18, 0, 0)],  # curved magazine
					[Vector3(0.028, 0.075, 0.058), Vector3(0, -0.055, -0.147), BLACK, Vector3(0.42, 0, 0)],
					[Vector3(0.028, 0.065, 0.056), Vector3(0, -0.11, -0.182), BLACK, Vector3(0.66, 0, 0)],
					[Vector3(0.046, 0.05, 0.17), Vector3(0, 0.063, -0.295), WOOD],  # handguard
					[Vector3(0.034, 0.026, 0.16), Vector3(0, 0.103, -0.285), WOOD],
					[Vector3(0.017, 0.017, 0.24), Vector3(0, 0.068, -0.49), SHINE],  # barrel
					[Vector3(0.022, 0.024, 0.05), Vector3(0, 0.098, -0.39), STEEL],
					[Vector3(0.012, 0.06, 0.018), Vector3(0, 0.1, -0.56), STEEL],  # sight
					[Vector3(0.024, 0.024, 0.04), Vector3(0, 0.068, -0.615), BLACK],
				]
			Kind.SHOTGUN:
				parts = [
					[Vector3(0.036, 0.075, 0.1), Vector3(0, 0.005, 0.03), BLACK, Vector3(0.62, 0, 0)],  # wrist of the stock
					[Vector3(0.036, 0.1, 0.18), Vector3(0, -0.005, 0.165), BLACK, Vector3(0.18, 0, 0)],
					[Vector3(0.038, 0.125, 0.018), Vector3(0, -0.02, 0.256), Color(0.3, 0.07, 0.05), Vector3(0.18, 0, 0)],
					[Vector3(0.042, 0.075, 0.21), Vector3(0, 0.058, -0.085), STEEL],  # receiver
					[Vector3(0.026, 0.026, 0.46), Vector3(0, 0.08, -0.41), SHINE],  # barrel
					[Vector3(0.026, 0.026, 0.38), Vector3(0, 0.046, -0.37), STEEL],  # magazine tube
					[Vector3(0.05, 0.048, 0.15), Vector3(0, 0.046, -0.31), BLACK],  # pump
					[Vector3(0.052, 0.05, 0.012), Vector3(0, 0.046, -0.27), STEEL],
					[Vector3(0.052, 0.05, 0.012), Vector3(0, 0.046, -0.35), STEEL],
					[Vector3(0.034, 0.064, 0.02), Vector3(0, 0.063, -0.545), STEEL],
					[Vector3(0.01, 0.012, 0.012), Vector3(0, 0.099, -0.625), Color(0.9, 0.75, 0.3)],
					[Vector3(0.012, 0.028, 0.05), Vector3(0, 0.01, -0.07), BLACK],  # trigger guard
				]
			Kind.PISTOL:
				parts = [
					[Vector3(0.034, 0.115, 0.05), Vector3(0, -0.015, 0.012), BLACK, Vector3(-0.22, 0, 0)],
					[Vector3(0.034, 0.042, 0.23), Vector3(0, 0.067, -0.075), SHINE],  # slide
					[Vector3(0.03, 0.026, 0.2), Vector3(0, 0.038, -0.07), BLACK],
					[Vector3(0.02, 0.02, 0.012), Vector3(0, 0.067, -0.196), BLACK],
					[Vector3(0.01, 0.01, 0.014), Vector3(0, 0.093, -0.175), BLACK],
					[Vector3(0.02, 0.012, 0.012), Vector3(0, 0.093, 0.03), BLACK],
					[Vector3(0.012, 0.03, 0.05), Vector3(0, 0.014, -0.05), BLACK],
				]
		_meshes[kind] = Shapes.boxes_mesh(parts.map(func(p: Array) -> Array: return [p[0], p[1], p[3] if p.size() > 3 else Vector3.ZERO, p[2]]))
	return _meshes[kind]


## The way a gun lies, with its barrel along `to` and its top up.
static func along(to: Vector3) -> Basis:
	return Basis.looking_at(to.normalized(), Vector3.UP)
