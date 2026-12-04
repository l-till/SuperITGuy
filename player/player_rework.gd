# player_rework.gd
extends CharacterBody2D

# signals
signal life_changed
signal died

# constants
const BIG_SCALE = Vector2(1.25, 1.25)
@onready var sprite_base_pos = $Sprite2D.position
@onready var shape_base_pos = $CollisionShape2D.position

# export variables
@export var gravity = 750
@export var run_speed = 150
@export var jump_speed = -300
@export var max_jumps = 2
@export var double_jump_factor = 1.5
@export var wall_jump_speed_x = 250.0
@export var wall_jump_speed_y = -300.0
@export var wall_coyote_time = 0.15

# enums and variables
enum PlayerState {IDLE, RUN, JUMP, DASH, HURT, INVINCIBLE, DEAD}
var player_state = PlayerState.IDLE
var health = GameState.health
var lives = GameState.lives
var jump_count = 0
var invicible = false
var is_dead = false
var wall_coyote_timer: float = 0.0
var last_wall_direction: int = 0

# sets the players live
func get_lives() -> int:
	return GameState.lives

# sets player health
func get_health():
	return GameState.health

# ready function
func _ready():
	change_state(PlayerState.IDLE)


# handles character state
func change_state(new_state):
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
			velocity.y = -200
			velocity.x = -100 * sign(velocity.x)
			await get_tree().create_timer(0.5).timeout
			change_state(PlayerState.IDLE)
		PlayerState.INVINCIBLE:
			invicible = true
		PlayerState.DEAD:
			died.emit()
			hide()


#
func get_input():
	if player_state == PlayerState.DEAD:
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
		if wall_jump:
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
	velocity.y += gravity * delta
	update_wall_state(delta)
	get_input()
	move_and_slide()
	_check_block_hits()
	
	if player_state == PlayerState.DEAD:
		return
	for i in get_slide_collision_count():
		var collision = get_slide_collision(i)
		if collision.get_collider().is_in_group("danger"):
			player_state == PlayerState.DEAD
	# land
	if player_state == PlayerState.JUMP and is_on_floor():
		change_state(PlayerState.IDLE)
		$Dust.emitting = true
		jump_count = 0
	# fall
	if player_state == PlayerState.JUMP and velocity.y > 0:
		$AnimationPlayer.play("jump_down")

# resets the game
func reset(pos):
	position = pos
	is_dead = false

# Brief invicibility after getting hurt
#func _start_invincibility():
#	invincible = true
#	var tween = create_tween().set_loops(10)
#	tween.tween_property($Sprite2D, "modulate:a", 0.3, 0.1)
#	tween.tween_property($Sprite2D, "modulate:a", 1.0, 0.1)
#	await tween.finished
#	$Sprite2D.modulate.a = 1.0
#	invincible = false

# player hurt
func hurt(hurt_amount: int):
	if invicible or player_state == PlayerState.DEAD:
		return
	invicible = true
	GameState.health -= hurt_amount
	await get_tree().create_timer(1).timeout
	invicible = false
	if health <= 0:
		die()

# player dies
func die():
	change_state(PlayerState.DEAD)
