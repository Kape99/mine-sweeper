class_name CellParticles
extends Node2D

## Lightweight single-node particle burst renderer for cell reveals, chords,
## and mine explosions. Capped at [constant MAX_PARTICLES] so large 50×50
## cascades never cause frame spikes, and disables [method _process] when idle.

const MAX_PARTICLES: int = 120

## Active particles: Array of Dictionaries {pos, vel, color, size, life, max_life}.
var _particles: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	z_index = 10
	_rng.randomize()
	set_process(false)


## Spawns [param count] particles radiating from [param origin] (in local space).
## No-op when [member Settings.effects_enabled] or the active theme's
## [member ColorScheme.particles_enabled] is false.
func burst(origin: Vector2, color: Color, count: int = 8, speed: float = 110.0, size: float = 3.5) -> void:
	if not Settings.effects_enabled or not GlobalState.scheme.particles_enabled:
		return
	var room: int = MAX_PARTICLES - _particles.size()
	var to_spawn: int = mini(count, room)
	if to_spawn <= 0:
		return
	for i: int in to_spawn:
		var angle: float = _rng.randf_range(0.0, TAU)
		var spd: float = _rng.randf_range(speed * 0.45, speed * 1.15)
		var life: float = _rng.randf_range(0.22, 0.42)
		_particles.append({
			"pos": origin,
			"vel": Vector2(cos(angle), sin(angle)) * spd,
			"color": color,
			"size": _rng.randf_range(size * 0.7, size * 1.3),
			"life": life,
			"max_life": life,
		})
	set_process(true)
	queue_redraw()


## Clears all active particles immediately (e.g. on board clear).
func clear() -> void:
	_particles.clear()
	set_process(false)
	queue_redraw()


func active_count() -> int:
	return _particles.size()


func _process(delta: float) -> void:
	var alive: Array[Dictionary] = []
	for p: Dictionary in _particles:
		p.life -= delta
		if p.life <= 0.0:
			continue
		p.pos += p.vel * delta
		p.vel *= pow(0.08, delta)  # smooth drag
		alive.append(p)
	_particles = alive
	if _particles.is_empty():
		set_process(false)
	queue_redraw()


func _draw() -> void:
	for p: Dictionary in _particles:
		var t: float = clampf(p.life / p.max_life, 0.0, 1.0)
		var col: Color = p.color
		col.a *= t
		draw_circle(p.pos, p.size * (0.4 + 0.6 * t), col)
