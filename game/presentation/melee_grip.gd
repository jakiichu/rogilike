extends SkeletonModifier3D

# The rig faces +Z. Both handles run along mesh +Y from the pommel.
const PALM := 0.084
const SPACING := 0.45
var holder: Node3D
var right: PackedInt32Array
var left: PackedInt32Array
var chest: int

func _ready() -> void:
    var rig := get_skeleton()
    chest = rig.find_bone("chest")
    for bone in ["upper_arm","forearm","hand"]:
        right.append(rig.find_bone(bone+".R"))
        left.append(rig.find_bone(bone+".L"))

func _process_modification() -> void:
    if not holder or not holder.get_child_count(): return
    var mesh := holder.get_child(0) as MeshInstance3D
    if not mesh or not mesh.mesh: return
    var kind := mesh.mesh.resource_name
    if kind!="stick" and kind!="hammer":
        holder.transform = Transform3D.IDENTITY
        return
    var rig := get_skeleton()
    var torso := rig.get_bone_global_pose(chest).basis.orthonormalized()
    var shoulders := (rig.get_bone_global_pose(right[0]).origin+rig.get_bone_global_pose(left[0]).origin)*0.5
    var shaft: Vector3
    var crossbar: Vector3
    var offset := 0.0
    if kind=="hammer":
        shaft = torso*Vector3(-0.84,0.53,0.10).normalized()
        var lower := shoulders+torso*Vector3(0.18,-0.33,0.39)
        solve(rig,left,lower,torso*Vector3(1,-1,-0.6))
        solve(rig,right,lower+shaft*SPACING,torso*Vector3(-1,-1,-0.6))
        crossbar = torso.z.slide(shaft).normalized()
        offset = SPACING
    else:
        var palm := shoulders+torso*Vector3(-0.41,-0.42,0.15)
        var forearm := solve(rig,right,palm,torso*Vector3(-0.65,-1,-1))
        shaft = forearm.cross(torso.x).normalized()
        crossbar = forearm
    var wrist := rig.get_bone_global_pose(right[2])
    var grip := Basis(crossbar,shaft,crossbar.cross(shaft))
    holder.transform = wrist.affine_inverse()*Transform3D(grip,wrist*(Vector3.UP*PALM)-shaft*offset)

# Aim each bone without stretching the rig. The last link includes the palm
# because the handle passes through the fist, beyond the wrist joint.
func solve(rig: Skeleton3D, chain: PackedInt32Array, target: Vector3, pole: Vector3) -> Vector3:
    var shoulder := rig.get_bone_global_pose(chain[0]).origin
    var upper := rig.get_bone_rest(chain[1]).origin.length()
    var lower := rig.get_bone_rest(chain[2]).origin.length()+PALM
    var axis := (target-shoulder).normalized()
    var distance := clampf(shoulder.distance_to(target),absf(upper-lower)+0.001,upper+lower-0.001)
    var along := (upper*upper-lower*lower+distance*distance)/(2.0*distance)
    var elbow := shoulder+axis*along+pole.slide(axis).normalized()*sqrt(maxf(0,upper*upper-along*along))
    var direction := (shoulder+axis*distance-elbow).normalized()
    aim(rig,chain[0],(elbow-shoulder).normalized())
    aim(rig,chain[1],direction)
    aim(rig,chain[2],direction)
    return direction

func aim(rig: Skeleton3D, bone: int, direction: Vector3) -> void:
    var pose := rig.get_bone_global_pose(bone)
    pose.basis = Basis(Quaternion(pose.basis.y.normalized(),direction))*pose.basis
    rig.set_bone_global_pose(bone,pose)
