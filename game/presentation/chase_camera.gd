extends Camera3D

const Runner = preload("res://infrastructure/runner.gd")

var yaw := 0.0
var pitch := 0.41
var distance := 6.7
var arm := 6.7
var height := 1.55
var probe := PhysicsShapeQueryParameters3D.new()

func _ready() -> void:
    var sphere := SphereShape3D.new()
    sphere.radius = 0.23
    probe.shape = sphere
    probe.collision_mask = 1
    near = 0.055

func orbit(delta: Vector2) -> void:
    yaw -= delta.x
    pitch = clampf(pitch + delta.y,-0.22,1.22)

func follow(body: Runner, dt: float) -> void:
    # Dampen vertical motion without letting the pivot drop into a platform.
    var pos: Vector3 = body.global_position
    height = maxf(pos.y+1.1,lerpf(height,pos.y+1.55,1-exp(-12*dt)))
    if body.sliding: height = pos.y + 0.84
    var pivot := Vector3(pos.x,height,pos.z)
    var back := Vector3(0,sin(pitch),cos(pitch)).rotated(Vector3.UP,yaw)
    probe.transform = Transform3D(Basis.IDENTITY,pivot)
    probe.motion = back*distance
    var safe := get_world_3d().direct_space_state.cast_motion(probe)[0] * distance
    arm = minf(safe,lerpf(arm,distance,1-exp(-9*dt)))
    global_position = pivot + back*arm
    rotation = Vector3(-pitch,yaw,0)
    var speed: float = body.velocity.slide(Vector3.UP).length()
    fov = lerpf(fov,72+clampf((speed-8)*0.46,0,10),1-exp(-9*dt))
