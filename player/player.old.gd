# ========================================================
# player.gd
# ========================================================
extends CharacterBody2D
class_name Player
signal died

# ========================================================
# enums
# ========================================================
enum PlayerState {IDLE, RUN, JUMP, DASH, HURT, DEAD}

# ========================================================
# variables
# ========================================================
@export var gravity = 750
@export var run_speed = 150
@export var jump_speed = -300
@export var max_jumps = 2
@export var double_jump_factor = 1.5
@export var wall_jump_speed_x = 250.0
@export var wall_jump_speed_y = -300.0
@export var wall_coyote_time = 0.15
@export var enable_debug_cheats = true
@export var debug_fly_speed = 300.0
var debug_invincible = false
var debug_fly = false
var facing_direction: float = 1.0
@export var buster_projectile_scene: PackedScene
@export var buster_max_charge_time = 2
@export var buster_cooldown = 0.12
var buster_charge = 0.0
var is_charging_buster = false # used for charging animation
var is_shooting = false # used for player blaster animation
var player_state = PlayerState.IDLE
var jump_count = 0
var invincible = false
var wall_coyote_timer: float = 0.0
var last_wall_direction: int = 0
#@export var dash_speed: float = 350.0
#@export var dash_duration: float = 0.2
#var dash_timer: float = 0.0
#var dash_direction: float = 1.0


# ========================================================
# Inititialize, Get Lives and Health
# ========================================================
func get_lives() -> int:
	return GameState.lives

func get_health() -> int:
	return GameState.health

func _ready():
	GameState.on_trigger_player_spawn.connect(_on_spawn)
	change_state(PlayerState.IDLE)


# ========================================================
# Physics
# ========================================================
func _physics_process(delta: float) -> void:
	
	if is_on_floor():
		jump_count = 0
	
	if debug_fly:
		var fly_input = Input.get_vector("left", "right", "up", "down")
		velocity = fly_input * debug_fly_speed
		move_and_slide()
		return
	
#	if Input.is_action_just_pressed("dash"):
#		if player_state != PlayerState.HURT \
#		and player_state != PlayerState.DEAD \
#		and player_state != PlayerState.DASH:
#			change_state(PlayerState.DASH)
	
	match player_state:
		PlayerState.IDLE:
			idle_state(delta)
		PlayerState.RUN:
			run_state(delta)
		PlayerState.JUMP:
			jump_state(delta)
		PlayerState.DASH:
			pass
#			dash_state(delta)
		PlayerState.HURT:
			hurt_state(delta)
		PlayerState.DEAD:
			dead_state(delta)
	
	update_wall_state(delta)
	update_animation()
	move_and_slide()


# ========================================================
# State Machine
# ========================================================
func change_state(new_state: PlayerState) -> void:
	if player_state == new_state:
		return
	player_state = new_state
	
	match player_state:
		PlayerState.DASH:
			pass
#			dash_timer = dash_duration
#			var direction := Input.get_axis("left", "right")
#			if direction != 0:
#				dash_direction = signf(direction)
#			else:
#				dash_direction = facing_direction
#			velocity.y = 0
		PlayerState.HURT:
			pass
			$AnimationPlayer.play("hurt")
		PlayerState.DEAD:
			velocity = Vector2.ZERO
			died.emit()

func idle_state(delta: float) -> void:
	velocity.y += gravity * delta
	velocity.x = move_toward(velocity.x, 0, run_speed * 10 * delta)
	var direction := Input.get_axis("left", "right")
	if direction != 0:
		change_state(PlayerState.RUN)
		return
	if Input.is_action_just_pressed("jump"):
		jump_count = 1
		velocity.y = jump_speed
		change_state(PlayerState.JUMP)

func run_state(delta: float) -> void:
	velocity.y += gravity * delta
	var direction := Input.get_axis("left", "right")
	velocity.x = direction * run_speed
	if direction != 0:
		facing_direction = signf(direction)
	if direction == 0:
		change_state(PlayerState.IDLE)
		return
	if not is_on_floor():
		change_state(PlayerState.JUMP)
		return
	if Input.is_action_just_pressed("jump"):
		jump_count = 1
		velocity.y = jump_speed
		change_state(PlayerState.JUMP)

func jump_state(delta: float) -> void:
	velocity.y += gravity * delta
	var direction := Input.get_axis("left", "right")
	velocity.x = direction * run_speed
	if direction != 0:
		facing_direction = signf(direction)
	# Wall jump
	if Input.is_action_just_pressed("jump") and wall_coyote_timer > 0:
		velocity.x = last_wall_normal.x * wall_jump_speed_x
		velocity.y = wall_jump_speed_y
		facing_direction = signf(velocity.x)
		jump_count = 1
		wall_coyote_timer = 0.0
		return
	# Double jump
	if Input.is_action_just_pressed("jump") and jump_count < max_jumps:
		velocity.y = jump_speed * double_jump_factor
		jump_count += 1
	# Landing
	if is_on_floor():
		if direction == 0:
			change_state(PlayerState.IDLE)
		else:
			change_state(PlayerState.RUN)

#func dash_state(delta: float) -> void:
#	dash_timer -= delta
#	velocity.x = dash_direction * dash_speed
#	velocity.y = 0
#	if dash_timer <= 0:
#		if is_on_floor():
#			if Input.get_axis("left", "right") == 0:
#				change_state(PlayerState.IDLE)
#			else:
#				change_state(PlayerState.RUN)
#		else:
#			change_state(PlayerState.JUMP)

func hurt_state(delta: float) -> void:
	hurt_timer -= delta
	velocity.y += gravity * delta
	velocity.x = move_toward(velocity.x, 0, run_speed * 5 * delta)
	if hurt_timer <= 0:
		if is_on_floor():
			change_state(PlayerState.IDLE)
		else:
			change_state(PlayerState.JUMP)

func dead_state(_delta: float) -> void:
	velocity = Vector2.ZERO


# ========================================================
# Buster System
# ========================================================
func update_buster(delta):
	buster_cooldown = max(buster_cooldown - delta, 0.0)
	
	if Input.is_action_pressed("attack"):
		is_charging_buster = true
		is_shooting = true
		buster_charge = min(
			buster_charge + delta,
			buster_max_charge_time
			)
		$AnimationPlayer.play("charging")
		await get_tree().create_timer(buster_max_charge_time).timeout
		$AnimationPlayer.play("charged")
	
	if Input.is_action_just_released("attack"):
		if buster_charge >= buster_max_charge_time:
			fire_buster(true)
		else:
			fire_buster(false)
		is_charging_buster = false
		is_shooting = false
		buster_charge = 0.0

func fire_buster(charged: bool):
	var shot = buster_projectile_scene.instantiate()
	var direction = -1 if $AnimatedSprite2D.flip_h else 1
	shot.direction = direction
	shot.charged = charged
	get_tree().current_scene.add_child(shot)
	shot.global_position = global_position + Vector2(16 * direction, -16)


# ========================================================
# Input Handling
# ========================================================
func get_input(delta):
	if player_state == PlayerState.DEAD:
		cancel_buster_charge()
		return
	
	var right = Input.is_action_pressed("right")
	var left = Input.is_action_pressed("left")
	var jump = Input.is_action_just_pressed("jump")
	
	velocity.x = 0
	if right:
		velocity.x += run_speed
		$AnimatedSprite2D.flip_h = false
		$Dust.position = Vector2(-8, -10)
	if left:
		velocity.x -= run_speed
		$AnimatedSprite2D.flip_h = true
		$Dust.position = Vector2(8, -10)
	
	# handles jump input
	if jump:
		if wall_jump():
			pass
		elif is_on_floor():
			change_state(PlayerState.JUMP)
			$JumpSound.play()
			velocity.y = jump_speed
		elif player_state == PlayerState.JUMP and jump_count < max_jumps and jump_count > 0:
			if is_shooting == true:
				$AnimatedSprite2D.play("jump_up_buster")
			if is_shooting == false:
				$AnimatedSprite2D.play("jump_up")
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
	
	if player_state == PlayerState.DEAD:
		cancel_buster_charge()
		return
	
	buster_cooldown = max(buster_cooldown - delta, 0.0)
	
	if Input.is_action_pressed("attack"):
		is_charging_buster = true
		is_shooting = true
		buster_charge = min(
			buster_charge + delta,
			buster_max_charge_time
			)
		$AnimationPlayer.play("charging")
		await get_tree().create_timer(buster_max_charge_time).timeout
		$AnimationPlayer.play("charged")
	
	if Input.is_action_just_released("attack"):
		if buster_charge >= buster_max_charge_time:
			fire_buster(true)
		else:
			fire_buster(false)
		is_charging_buster = false
		is_shooting = false
		buster_charge = 0.0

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





# ========================================================
# Animation System
# ========================================================
func update_animation() -> void:
	var animation_name: String = ""
	match player_state:
		PlayerState.IDLE:
			if is_shooting:
				animation_name = "idle_buster"
			if not is_shooting:
				animation_name = "idle"
		PlayerState.RUN:
			if is_shooting:
				animation_name = "run_buster"
			if not is_shooting:
				animation_name = "run"
		PlayerState.JUMP:
			if velocity.y < 0:
				if is_shooting:
					animation_name = "jump_up_buster"
				if not is_shooting:
					animation_name = "jump_up"
			else:
				if is_shooting:
					animation_name = "jump_down_buster"
				if not is_shooting:
					animation_name = "jump_down"
		PlayerState.DASH:
			pass
		PlayerState.HURT:
			animation_name = "hurt"
		PlayerState.DEAD:
			pass
	play_player_animation(animation_name)

func play_player_animaion(animation_name: String) -> void:
	if animation_name == "":
		return
	if not $AnimatedSprite2D.has_animation(animation_name):
		return

	if $AnimatedSprite2D.current_animation != animation_name:
		$AnimatedSprite2D.play(animation_name)

func update_facing(direction: float) -> void:
	if direction != 0:
		facing_direction = signf(direction)
		$AnimatedSprite2D.flip_h = facing_direction < 0
		$Sprite2D.flip_h = facing_direction < 0



func get_input(delta):
	if player_state == PlayerState.DEAD:
		cancel_buster_charge()
		return
	
	var right = Input.is_action_pressed("right")
	var left = Input.is_action_pressed("left")
	var jump = Input.is_action_just_pressed("jump")
	
	velocity.x = 0
	if right:
		velocity.x += run_speed
		$AnimatedSprite2D.flip_h = false
		$Dust.position = Vector2(-8, -10)
	if left:
		velocity.x -= run_speed
		$AnimatedSprite2D.flip_h = true
		$Dust.position = Vector2(8, -10)
	
	# handles jump input
	if jump:
		if wall_jump():
			pass
		elif is_on_floor():
			change_state(PlayerState.JUMP)
			$JumpSound.play()
			velocity.y = jump_speed
		elif player_state == PlayerState.JUMP and jump_count < max_jumps and jump_count > 0:
			if is_shooting == true:
				$AnimatedSprite2D.play("jump_up_buster")
			if is_shooting == false:
				$AnimatedSprite2D.play("jump_up")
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
	
	if player_state == PlayerState.DEAD:
		cancel_buster_charge()
		return
	
	buster_cooldown = max(buster_cooldown - delta, 0.0)
	
	if Input.is_action_pressed("attack"):
		is_charging_buster = true
		is_shooting = true
		buster_charge = min(
			buster_charge + delta,
			buster_max_charge_time
			)
		$AnimationPlayer.play("charging")
		await get_tree().create_timer(buster_max_charge_time).timeout
		$AnimationPlayer.play("charged")
	
	if Input.is_action_just_released("attack"):
		if buster_charge >= buster_max_charge_time:
			fire_buster(true)
		else:
			fire_buster(false)
		is_charging_buster = false
		is_shooting = false
		buster_charge = 0.0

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

# Fires a buster projectile

#
func cancel_buster_charge():
	is_charging_buster = false
	buster_charge = 0.0

#


# spawn
func _on_spawn(position: Vector2, direction: String):
	global_position = position
	$AnimatedSprite2D.play("idle" + direction)
	$AnimatedSprite2D.stop()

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
	$AnimatedSprite2D.show()
	$AnimatedSprite2D.flip_h = false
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
	var knockback_direction = -1 if not $AnimatedSprite2D.flip_h else 1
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
	is_charging_buster = false
	is_shooting = false
	buster_charge = 0.0
	change_state(PlayerState.DEAD)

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
