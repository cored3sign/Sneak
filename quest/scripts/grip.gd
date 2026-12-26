class_name Grip
extends Node3D
## Something a hand can take hold of: with thumb and finger (trigger), or with the whole
## hand (grip). Its owner says what holding it does, through the callables.

static var all: Array[Grip] = []
static var close: Array[Grip] = []  # those near by, see gather()

var size := Vector3(0.05, 0.05, 0.05)  # the box to reach into
var enabled := true
var held_by: Hand
var on_take := Callable()  # (hand)
var on_hold := Callable()  # (hand, delta), every frame while held
var on_drop := Callable()  # (hand)
var on_far := Callable()  # (hand): pointed at from further away, and pulled
var glow := Callable()  # (on: bool): a hand is close


func setup(box: Vector3) -> Grip:
	size = box
	return self


func _enter_tree() -> void:
	all.append(self)


func _exit_tree() -> void:
	all.erase(self)
	close.erase(self)
	if is_instance_valid(held_by) and held_by.holding == self:
		held_by.holding = null
	held_by = null


func usable() -> bool:
	return enabled and is_visible_in_tree()


static func gather(head: Vector3) -> void:
	close.clear()
	for g in all:
		if g.is_visible_in_tree() and g.global_position.distance_squared_to(head) < 9.0:
			close.append(g)


## Metres from a point to this thing.
func away(from: Vector3) -> float:
	var p := global_transform.affine_inverse() * from
	return p.distance_to(p.clamp(-size / 2.0, size / 2.0))


## Distance along a ray to this thing, or -1.
func hit(from: Vector3, dir: Vector3) -> float:
	var inv := global_transform.affine_inverse()
	var o := inv * from
	var fat := size + Vector3.ONE * 0.05  # easier to point at
	var p: Variant = AABB(-fat / 2.0, fat).intersects_ray(o, inv.basis * dir)
	return -1.0 if p == null else o.distance_to(p)


func take(hand: Hand) -> void:
	if held_by and held_by != hand:
		held_by.holding = null
	held_by = hand
	hand.holding = self
	if on_take.is_valid():
		on_take.call(hand)


func hold(hand: Hand, delta: float) -> void:
	if on_hold.is_valid():
		on_hold.call(hand, delta)


func drop() -> void:
	var hand := held_by
	held_by = null
	if hand:
		hand.holding = null
		if on_drop.is_valid():
			on_drop.call(hand)
