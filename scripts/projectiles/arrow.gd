class_name Arrow
extends Projectile
## A shot whose model points along its flight (the forest archers' arrows). arrow.tscn turns the
## model so its tip is on -Z, the way look_at() turns a node.

func launch(from: Vector3, dir: Vector3) -> void:
	super(from, dir)
	# look_at needs a direction that is not straight up or down
	if direction.length_squared() > 0.0 and absf(direction.normalized().dot(Vector3.UP)) < 0.99:
		look_at(global_position + direction, Vector3.UP)
