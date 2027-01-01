extends RefCounted

const STEEL := "25313e"
const GOLD := "ffa62e"
const RUST := "ad472b"
const ICE := "77eeff"

static func signboard(yard,point: Vector3,title: String,tint: String) -> void:
    var sign := Label3D.new()
    sign.text = title
    sign.position = point
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sign.modulate = Color(tint)
    sign.outline_size = 12
    sign.pixel_size = 0.023
    sign.font_size = 68
    yard.add_child(sign)

static func build(yard,arena,p: Array,press_z: float) -> void:
    var rail: float = yard.rail
    var apron: float = yard.apron
    # Broken hangar on the west ridge and a covered service trench in the east.
    for side in [-1,1]:
        var x: float = side*54.0
        var y := 7.0 if side<0 else -6.0
        var color := GOLD if side<0 else ICE
        for z in range(-14,15,7):
            if side<0 and z==7*rail: continue
            var roof := Vector3(x,y+8,z)
            var slab := Vector3(20,0.65,7.0)
            p.append([roof,slab,"303c49"])
            p.append([roof+Vector3(0,-0.6,0),Vector3(20,0.62,0.7),color])
            p.append([roof+Vector3(0,-1,0),Vector3(6,0.15,0.35),"fff4b1"])
            p.append([Vector3(side*62,y+4,z),Vector3(2,8,2),STEEL])
        p.append([Vector3(side*63,y+3,0),Vector3(2,12,34),STEEL])
        for z in range(-14,16,3):
            p.append([Vector3(x,y+0.03,z),Vector3(0.35,0.04,1.8),color])
    signboard(yard,Vector3(-43.8,13.4,-12*rail),"АНГАР  07",GOLD)
    signboard(yard,Vector3(51,4,signf(press_z)*14),"ПРЕСС  02",ICE)

    # Rails on the incline lead to the gantry's loading platform.
    var track := []
    for side in [-1,1]:
        track.append([Vector3(side*1.65,0.09,0),Vector3(0.19,0.14,17),"cad0c8"])
        track.append([Vector3(side*5,0.08,0),Vector3(0.7,0.15,17),GOLD])
    for n in range(-8,9,2):
        track.append([Vector3(0,0.04,n),Vector3(4.5,0.08,0.42),STEEL])
    arena.place(yard,arena.model(track))
    yard.get_child(-1).transform = Transform3D(Basis(Vector3.RIGHT,atan2(6,16)*rail),Vector3(-52,10,-24*rail))
    var crane_start := p.size()
    for x in [-62,-45]:
        for z in [-56,-35]:
            p.append([Vector3(x,25,z),Vector3(1.6,25,1.6),GOLD])
            for h in range(14,36,5):
                p.append([Vector3(x,h,z),Vector3(2,0.6,2),STEEL])
        p.append([Vector3(x,37,-45),Vector3(2.5,2,26),GOLD])
    for h in [35,39]:
        p.append([Vector3(-42,h,-45),Vector3(58,1.3,3),GOLD])
    for x in range(-70,-12,4):
        p.append([Vector3(x,37,-45),Vector3(0.55,4,2.4),RUST])
    p.append([Vector3(-29,33,-45),Vector3(6,4,5),STEEL])
    p.append([Vector3(-29,33,-42.4),Vector3(5,2,0.2),ICE])
    for x in [-31,-27]:
        p.append([Vector3(x,26,-45),Vector3(0.17,12,0.17),STEEL])
    p.append([Vector3(-29,20,-45),Vector3(6,1.4,4),GOLD])
    for i in range(crane_start,p.size()): p[i][0].z *= rail
    signboard(yard,Vector3(-51,19,-44*rail),"КРАН  01",GOLD)

    var arena_start := p.size()
    for x in [-10,10]:
        for z in range(-58,-34,3):
            p.append([Vector3(x,6.04,z),Vector3(0.38,0.05,1.9),ICE])
    for n in range(-9,10,2):
        p.append([Vector3(n,6.04,-36),Vector3(1.3,0.07,0.4),ICE])
    # Salvaged robot head and detached hands overlook the arena.
    var head := Vector3(32,14,-65)
    p.append([head,Vector3(18,15,13),RUST])
    p.append([head+Vector3.UP*7,Vector3(20,3,14),STEEL])
    p.append([head+Vector3(0,1,7),Vector3(15,5,2),"131c29"])
    for side in [-1,1]:
        p.append([head+Vector3(side*4,1,8.1),Vector3(4,1.6,0.3),"ff5c28"])
        p.append([head+Vector3(side*10,0,0),Vector3(3,10,9),"677788"])
        for n in 4:
            p.append([head+Vector3(side*(15+n*2.7),-5,0),Vector3(2.4,9-n,10),RUST])
    for n in range(-3,4):
        p.append([head+Vector3(n*1.4,-4,6.6),Vector3(0.75,3,1),STEEL])
    for x in [-12,12]:
        p.append([Vector3(x,15,-63),Vector3(4,20,4),STEEL])
        for h in [9,20,24]:
            p.append([Vector3(x,h,-63),Vector3(4.4,0.8,4.4),ICE])
    p.append([Vector3(0,22,-63),Vector3(24,5,2),STEEL])
    for i in range(arena_start,p.size()): p[i][0].z *= apron
    signboard(yard,Vector3(0,22,-61*apron),"ГЕНЕРАТОР",ICE)
    # Seeded silhouettes outside the playable boundary.
    var rng := RandomNumberGenerator.new()
    rng.seed = 73
    for side in [-1,1]:
        for axis in [Vector3.RIGHT,Vector3.BACK]:
            for n in range(-72,73,4):
                var point: Vector3 = axis*side*70+Vector3(axis.z,0,axis.x)*n
                var h := rng.randf_range(12,30)
                p.append([point+Vector3.UP*(h/2-9),Vector3(7,h,7),STEEL])
                for i in 4:
                    var offset := Vector3(rng.randf_range(-3,3),h-9+i*0.9,rng.randf_range(-3,3))
                    p.append([point+offset,Vector3(5,1.7,4),[RUST,"485968","634031","283745"][rng.randi_range(0,3)]])

# Rust supplies the same deck bounds used for shot occlusion.
static func roof_route(yard,arena,p: Array,decks: PackedFloat32Array) -> void:
    for i in range(0,decks.size(),5):
        var top := Vector3(decks[i],decks[i+1],decks[i+2])
        var width := decks[i+3]
        var depth := decks[i+4]
        arena.block(yard,top-Vector3.UP*0.325,Vector3(width,0.65,depth))
        if i==0:
            for x in [-59,-55]:
                p.append([Vector3(x,top.y+0.03,top.z),Vector3(0.16,0.05,depth),ICE])
            for z in range(-15,1,4):
                for n in range(-2,3):
                    p.append([Vector3(-57+n*0.43,top.y+0.04,(z+abs(n)*0.32)*yard.rail),Vector3(0.48,0.06,0.48),ICE])
        if i!=decks.size()-5: continue
        var pipe := CylinderMesh.new()
        pipe.height = depth
        pipe.top_radius = 0.65
        pipe.bottom_radius = 0.65
        pipe.radial_segments = 12
        var metal := StandardMaterial3D.new()
        metal.albedo_color = Color("ae4921")
        pipe.material = metal
        for n in [-1,0,1]:
            var tube := MeshInstance3D.new()
            tube.mesh = pipe
            tube.rotation.x = PI/2
            tube.position = top+Vector3(n*1.34,-0.65,0)
            yard.add_child(tube)
        for z in range(-4,5,4):
            p.append([top+Vector3(0,-0.68,z),Vector3(4.3,1.42,0.38),STEEL])
            p.append([top+Vector3(0,0.05,z),Vector3(4.3,0.05,0.14),ICE])
        p.append([top+Vector3(0,-0.04,0),Vector3(1.7,0.1,depth),"405563"])
        for x in [-0.8,0.8]:
            p.append([top+Vector3(x,0.03,0),Vector3(0.09,0.04,depth),ICE])
