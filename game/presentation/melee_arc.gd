extends MeshInstance3D

const ARC := preload("res://art/vfx/melee_arc.gdshader")
var material := ShaderMaterial.new()
var animation: Tween
var heading: float
var reach: float

func _init() -> void:
    var plane := PlaneMesh.new()
    plane.size = Vector2.ONE*2.35
    mesh = plane
    material.shader = ARC
    material_override = material
    cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    position.y = 1.05
    hide()

func play(direction: Vector3, radius: float, spin: bool) -> void:
    stop()
    reach = radius
    heading = atan2(-direction.x,-direction.z)
    material.set_shader_parameter("spin",spin)
    advance(0.0)
    show()
    reset_physics_interpolation()
    animation = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    animation.tween_method(advance,0.0,1.0,0.24 if spin else 0.15)
    animation.tween_callback(hide)

func advance(t: float) -> void:
    # Inherit translation from the runner, keeping the attack direction fixed.
    var basis_world := Basis(Vector3.UP,heading)*Basis(Vector3.FORWARD,0.12)
    global_basis = basis_world.scaled(Vector3.ONE*reach)
    material.set_shader_parameter("progress",t)

func stop() -> void:
    if animation: animation.kill()
    hide()
