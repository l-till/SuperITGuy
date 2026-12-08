# player.gd
extends CharacterBody2D
class_name Player

# signals
signal life_changed
signal died

# constants
const BIG_SCALE = Vector2(1.25, 1.25)

# enums
enum PlayerState {IDLE, RUN, JUMP, DASH, HURT, DEAD}

# base movement vaiables
@export var gravity = 750
@export var run_speed = 150
@export var jump_speed = -300
@export var max_jumps = 2
@export var double_jump_factor = 1.5

# wall jump variables
@export var wall_jump_speed_x = 250.0
@export var wall_jump_speed_y = -300.0
@export var wall_coyote_time = 0.15

# debug variables
@export var enable_debug_cheats = true
@export var debug_fly_speed = 300.0
var debug_invincible = false
var debug_fly = false

# misc variables
var player_state = PlayerState.IDLE
var jump_count = 0
var invincible = false
var wall_coyote_timer: float = 0.0
var last_wall_direction: int = 0

# sets the players live
func get_lives() -> int:
	return GameState.lives

# sets player health
func get_health() -> int:
	return GameState.health

# ready function
func _ready():
	change_state(PlayerState.IDLE)

# debug input
func _unhandled_input(event):
	if not enable_debug_cheats:
		return
	# toggle invincibility
	if event.is_action_pressed("debug_toggle_invincible") and not event.is_echo():
		debug_invincible = !debug_invincible
		print("Debug Invincibility: ", debug_invincible)
	# toggle fly / noclip
	if event.is_action_pressed("debug_toggle_fly") and not event.is_echo():
		debug_fly = !debug_fly
		# disable or restore player collision
		$CollisionShape2D.set_deferred("disabled", debug_fly)
		velocity = Vector2.ZERO
		print("Debug Fly: ", debug_fly)
		# restore a normal movement state
		if not debug_fly and player_state != PlayerState.DEAD:
			if is_on_floor():
				change_state(PlayerState.IDLE)
			else:
				change_state(PlayerState.JUMP)

# handles character state
func change_state(new_state):
	if player_state == new_state:
		return
	player_state = new_state
	
	match player_state:
		PlayerState.IDLE:
			$AnimationPlayer.play("idle")
		PlayerState.RUN:
			$AnimationPlayer.play("run")
		PlayerState.JUMP:
			$AnimationPlayer.play("jump_up")
			jump_count = 1
		PlayerState.DASH:
			pass
		PlayerState.HURT:
			$AnimationPlayer.play("hurt")
		PlayerState.DEAD:
			died.emit()
			hide()


#
func get_input():
	if player_state in [PlayerState.DEAD, PlayerState.HURT]:
		return
	
	var right = Input.is_action_pressed("right")
	var left = Input.is_action_pressed("left")
	var jump = Input.is_action_just_pressed("jump")
	
	velocity.x = 0
	if right:
		velocity.x += run_speed
		$Sprite2D.flip_h = false
		$Dust.position = Vector2(-8, -10)
	if left:
		velocity.x -= run_speed
		$Sprite2D.flip_h = true
		$Dust.position = Vector2(8, -10)
	
	if jump:
		if wall_jump():
			pass
		elif is_on_floor():
			change_state(PlayerState.JUMP)
			$JumpSound.play()
			velocity.y = jump_speed
		elif player_state == PlayerState.JUMP and jump_count < max_jumps and jump_count > 0:
			$AnimationPlayer.play("jump_up")
			$Dust.emitting = true
			velocity.y = jump_speed / double_jump_factor
			jump_count += 1
	
	# IDLE transitions to RUN when moving
	if player_state == PlayerState.IDLE and velocity.x != 0:
		change_state(PlayerState.RUN)
	
	# RUN transitions to IDLE when standing still
	if player_state == PlayerState.RUN and velocity.x == 0:
		change_state(PlayerState.IDLE)
	
	# transition to JUMP when in the air
	if player_state in [PlayerState.IDLE, PlayerState.RUN] and !is_on_floor():
		change_state(PlayerState.JUMP)

# wall jump
func wall_jump() -> bool:
	# touching a wall
	if is_on_wall():
		last_wall_direction = sign(get_wall_normal().x)
		velocity.x = wall_jump_speed_x * last_wall_direction
		velocity.y = wall_jump_speed_y
		wall_coyote_timer = 0.0
		change_state(PlayerState.JUMP)
		$JumpSound.play()
		return true
	# just left wall
	if wall_coyote_timer > 0.0 and last_wall_direction != 0 and not is_on_floor():
		velocity.x = wall_jump_speed_x * last_wall_direction
		velocity.y = wall_jump_speed_y
		wall_coyote_timer = 0.0
		change_state(PlayerState.JUMP)
		$JumpSound.play()
		return true
	return false

# tracks wall contact and coyote time
func update_wall_state(delta):
	if is_on_wall():
		last_wall_direction = sign(get_wall_normal().x)
		wall_coyote_timer = wall_coyote_time
	else:
		wall_coyote_timer -= delta
		wall_coyote_timer = max(wall_coyote_timer, 0.0)

# checks for interaction with blocks
func _check_block_hits() -> void:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var collider := c.get_collider()
		# Normal pointing down means we hit something with our head
		if c.get_normal().is_equal_approx(Vector2.DOWN) and collider.has_method("hit"):
			collider.hit(self)
			break

#
func _physics_process(delta):
	if player_state == PlayerState.DEAD:
		return
	
	# DEBUG FLY / NOCLIP
	if debug_fly:
		var fly_input = Input.get_vector("left", "right", "up", "down")
		velocity = fly_input * debug_fly_speed
		move_and_slide()
		return
	
	velocity.y += gravity * delta
	update_wall_state(delta)
	get_input()
	move_and_slide()
	_check_block_hits()
	
	for i in get_slide_collision_count():
		var collision = get_slide_collision(i)
		if collision.get_collider().is_in_group("danger"):
			die()
			return
	# landing
	if player_state == PlayerState.JUMP and is_on_floor():
		if velocity.x != 0:
			change_state(PlayerState.RUN)
		else:
			change_state(PlayerState.IDLE)
		$Dust.emitting = true
		jump_count = 0
	
	# falling animation
	if player_state == PlayerState.JUMP and velocity.y > 0:
		if $AnimationPlayer.current_animation != "jump_down":
			$AnimationPlayer.play("jump_down")

# resets the game
func reset(pos):
	position = pos
	velocity = Vector2.ZERO
	jump_count = 0
	wall_coyote_timer = 0.0
	last_wall_direction = 0
	invincible = false
	debug_fly = false
	$CollisionShape2D.set_deferred("disabled", false)
	$Sprite2D.show()
	$Sprite2D.flip_h = false
	show()
	change_state(PlayerState.IDLE)

# player hurt
func hurt(hurt_amount: int):
	if invincible or debug_invincible or player_state == PlayerState.DEAD:
		return
	invincible = true
	GameState.health -= hurt_amount
	if GameState.health <= 0:
		die()
		return
	# knockback
	var knockback_direction = -1 if not $Sprite2D.flip_h else 1
	velocity.x = 100 * knockback_direction
	velocity.y = -200
	change_state(PlayerState.HURT)
	# hurt animation / knockback duration
	await get_tree().create_timer(0.5).timeout
	if player_state != PlayerState.DEAD:
		velocity.x = 0
		if is_on_floor():
			change_state(PlayerState.IDLE)
		else:
			change_state(PlayerState.JUMP)
	# remaining invincibility time
	await get_tree().create_timer(0.5).timeout
	if player_state != PlayerState.DEAD:
		invincible = false

# player dies
func die():
	if player_state == PlayerState.DEAD:
		return
	change_state(PlayerState.DEAD)
