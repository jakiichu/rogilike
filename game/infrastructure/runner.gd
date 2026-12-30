extends CharacterBody3D

const SPEED := 10.0
var run_speed := SPEED
const DASH_SPEED := 30.0
const DASH_TIME := 0.16
const COOLDOWN := 0.65
var dash_period := COOLDOWN
const JUMP := 12.0
const GRAVITY := 30.0

const MAX_SPEED := 24.0
const HOP_WINDOW := 0.1
const HOP_GAIN := 2.5
const SLIDE_MIN := 6.0
const WALL_TIME := 1.25
const SLAM_SPEED := 42.0

signal impact(radius: float, damage: int)
# Collision flags still describe the previous position until move_and_slide.
var contacts_valid := false
var wall_run_enabled := false
var running_wall := false
var wall_time := WALL_TIME
var wants_slam := false
var slamming := false
var slam_start := 0.0

var arena_limit := 20.0
var strafing := false
var headroom := PhysicsShapeQueryParameters3D.new()
var sliding := false
var slide_cooldown := 0.0
var landing_time := 0.0
var hops := 0
var shape := CollisionShape3D.new()
var capsule := CapsuleShape3D.new()
var visual := Node3D.new()

var jump_buffer := 0.0
var grace := 0.0
var wall_grace := 0.0
var wall := Vector3.ZERO
var dashed_this_tick := false
var dash_left := 0.0
var cooldown := 0.0
var air_dash := true
var facing := Vector3.FORWARD
var wants_dash := false
var wall_lock := 0.0

func _ready() -> void:
    var head := CapsuleShape3D.new()
    head.radius = 0.46
    head.height = 1.8
    headroom.shape = head
    headroom.collision_mask = 1
    collision_layer = 2
    floor_snap_length = 0.22
    add_child(visual)
    capsule.radius = 0.46
    capsule.height = 1.94
    shape.shape = capsule
    shape.position.y = capsule.height / 2
    add_child(shape)

func restart() -> void:
    run_speed = SPEED
    dash_period = COOLDOWN
    contacts_valid = false
    set_slide(false)
    running_wall = false
    wall_time = WALL_TIME
    slamming = false
    wants_slam = false
    visual.rotation.z = 0
    strafing = false
    slide_cooldown = 0
    landing_time = 0
    hops = 0
    position = Vector3.ZERO
    velocity = Vector3.ZERO
    facing = Vector3.FORWARD
    rotation.y = 0
    cooldown = 0
    dashed_this_tick = false
    dash_left = 0
    jump_buffer = 0
    grace = 0
    wall_grace = 0
    wall_lock = 0
    air_dash = true
    wants_dash = false
    reset_physics_interpolation()

func jump() -> void:
    jump_buffer = 0.14

func dash_ready() -> bool:
    return not slamming and cooldown <= 0 and (air_dash or is_on_floor())

func set_slide(active: bool) -> void:
    if active == sliding: return
    sliding = active
    capsule.height = 1.04 if sliding else 1.94
    shape.position.y = capsule.height / 2
    visual.scale.y = 0.54 if sliding else 1.0

# Turn without losing launch speed. Counter-steering still brakes.
func steer(flat: Vector3, wish: Vector3, rate: float, dt: float) -> Vector3:
    if wish.is_zero_approx(): return flat
    var angle := flat.signed_angle_to(wish, Vector3.UP)
    return flat.rotated(Vector3.UP,clampf(angle,-rate*dt,rate*dt))

func simulate(dt: float, wish: Vector3, slide_held := false, jump_held := false, lateral := 0.0, turn := 0.0) -> void:
    var grounded := is_on_floor()
    strafing = false
    var blocked := false
    if sliding:
        headroom.transform = Transform3D(Basis.IDENTITY,global_position+Vector3.UP*1.04)
        blocked = not get_world_3d().direct_space_state.intersect_shape(headroom,1).is_empty()
    slide_cooldown -= dt
    cooldown = maxf(0, cooldown - dt)
    wall_lock -= dt
    wall_grace -= dt
    grace -= dt
    if grounded:
        wall_time = WALL_TIME
        grace = 0.1
        air_dash = true
        wall_grace = 0
    elif contacts_valid and is_on_wall() and wall_lock <= 0:
        wall = get_wall_normal().slide(Vector3.UP).normalized()
        wall_grace = 0.12

    var flat := velocity.slide(Vector3.UP)
    if wants_slam and not grounded and not slamming and not blocked:
        slamming = true
        slam_start = position.y
        dash_left = 0
        flat *= 0.35
    wants_slam = false
    if wants_dash and not blocked and dash_ready():
        facing = wish.normalized() if wish.length_squared() > 0 else facing
        dash_left = DASH_TIME
        cooldown = dash_period
        air_dash = grounded
        velocity.y = 0
    wants_dash = false
    var jump_now := (jump_buffer > 0 and (grace > 0 or wall_grace > 0)) or (jump_held and grounded)
    if blocked or slamming: jump_now = false
    var along := flat.slide(wall) if wall.is_normalized() else Vector3.ZERO
    running_wall = (contacts_valid and wall_run_enabled and not grounded and is_on_wall() and wall_lock <= 0
        and not slamming and not jump_now and dash_left <= 0 and wall_time > 0
        and absf(get_wall_normal().y) < 0.15 and along.length() >= 5
        and wish.dot(along.normalized()) > 0.35 and wish.dot(wall) < 0.25)
    var chaining := grounded and landing_time > 0
    var carry := slide_held and grounded and flat.length() >= SLIDE_MIN
    dashed_this_tick = dash_left > 0 and not jump_now
    if slamming:
        velocity.y = -SLAM_SPEED
        jump_buffer = 0
    elif running_wall:
        wall_time -= dt
        # Slight inward pressure keeps the wall contact alive on parallel runs.
        flat = along.normalized()*clampf(along.length(),12,MAX_SPEED) - wall*1.5
        velocity.y = clampf(velocity.y - 3*dt,-1.5,4)
    elif dash_left > 0:
        set_slide(false)
        flat = facing * DASH_SPEED
        dash_left -= dt
    else:
        if flat.length() > MAX_SPEED + 0.01:
            flat = flat.limit_length(MAX_SPEED if carry else 16.0)
        if blocked:
            # Stay compact until the whole capsule clears the press.
            flat = steer(flat,wish,1.8,dt)
            if flat.length() < SLIDE_MIN: flat = flat.move_toward(wish*SLIDE_MIN,35*dt)
        elif carry:
            if not sliding and slide_cooldown <= 0:
                flat = (flat + flat.normalized()*4).limit_length(MAX_SPEED)
                slide_cooldown = 0.75
            set_slide(true)
            flat = steer(flat,wish,1.8,dt).move_toward(Vector3.ZERO,4*dt)
        else:
            set_slide(false)
            if grounded and not jump_now and not chaining:
                flat = flat.move_toward(wish*run_speed,85*dt)
            elif not grounded and flat.length() >= SLIDE_MIN and absf(lateral) > 0.3 and lateral*turn < 0 and flat.normalized().dot(wish) > -0.5:
                # Right input corresponds to negative yaw. Integrate the actual
                # angle turned, capped per physics tick to reject mouse flicks.
                var arc := clampf(turn,-3.5*dt,3.5*dt)
                var gain := absf(arc)*4.0*absf(lateral)
                flat = flat.rotated(Vector3.UP,arc).normalized()*minf(MAX_SPEED,flat.length()+gain)
                strafing = true
            elif flat.dot(wish) < 0:
                flat = flat.move_toward(wish*run_speed,30*dt)
            elif flat.length() < run_speed and not wish.is_zero_approx():
                flat = flat.move_toward(wish*run_speed,21*dt)
            else:
                flat = steer(flat,wish,3.8,dt)
        velocity.y = maxf(-38, velocity.y - GRAVITY * dt)

    if jump_now:
        if wall_grace > 0 and not grounded:
            flat = flat.slide(wall).limit_length(19) + wall * 12
            wall_time = WALL_TIME
            air_dash = true
            cooldown = 0
            wall_lock = 0.2
        elif chaining and flat.length() >= SLIDE_MIN and flat.dot(wish) > 0:
            flat += flat.normalized()*HOP_GAIN
            hops += 1
        velocity.y = JUMP
        flat = flat.limit_length(MAX_SPEED)
        set_slide(false)
        landing_time = 0
        jump_buffer = 0
        grace = 0
        wall_grace = 0
        dashed_this_tick = false
        dash_left = 0
    jump_buffer -= dt
    velocity.x = flat.x
    velocity.z = flat.z
    if flat.length_squared() > 0.1:
        facing = flat.normalized()
        rotation.y = lerp_angle(rotation.y, atan2(-facing.x,-facing.z), 1-exp(-20*dt))
    move_and_slide()
    contacts_valid = true
    running_wall = running_wall and is_on_wall() and not is_on_floor()
    var lean := wall.dot(global_basis.x)*0.32 if running_wall else 0.0
    visual.rotation.z = lerpf(visual.rotation.z,lean,1-exp(-14*dt))
    if slamming and is_on_floor():
        slamming = false
        var drop := clampf(slam_start-position.y,0,10)
        impact.emit(4.0+drop*0.6,roundi(65+drop*18))
    if is_on_wall():
        dash_left = 0
        hops = 0
    if is_on_floor() and not grounded:
        landing_time = HOP_WINDOW if flat.length() >= SLIDE_MIN else 0.0
    elif is_on_floor():
        landing_time -= dt
        if landing_time <= 0: hops = 0
    else:
        landing_time = 0
        if not blocked: set_slide(false)
    for axis in [Vector3.AXIS_X,Vector3.AXIS_Z]:
        if absf(position[axis]) > arena_limit:
            position[axis] = clampf(position[axis],-arena_limit,arena_limit)
            velocity[axis] = 0
            hops = 0
