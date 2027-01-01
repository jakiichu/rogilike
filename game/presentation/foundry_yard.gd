extends StaticBody3D

# The scrap yard is a continuous surface. Physics, markers and bots use the same slopes.
const RISE := 6.0
var lanes := Vector2.ZERO
var rail := 1.0
var apron := 1.0
var roof_boost := Vector2(-20,3.5)
var boost := Vector2(-21,-4)
var destination := Vector3(0,RISE,-52)
var warning: MeshInstance3D
var limit: float
var pads: PackedVector2Array
var crusher: MeshInstance3D
var alert: MeshInstance3D
var period: int
var stacks := PackedFloat32Array()
var decks_data := PackedFloat32Array()

func elevation(z: float,x := 0.0) -> float:
    return clampf((absf(z)-16)/16,0,1)*RISE+clampf((absf(x)-28)/16,0,1)*(7 if x<0 else -6)

func flight_height(point: Vector3) -> float:
    return elevation(point.z,point.x)+3.1

func tilt(point: Vector3) -> Vector3:
    var dx := elevation(point.z,point.x+0.5)-elevation(point.z,point.x-0.5)
    var dz := elevation(point.z+0.5,point.x)-elevation(point.z-0.5,point.x)
    return Quaternion(Vector3.UP,Vector3(-dx,1,-dz).normalized()).get_euler()

func draw_map(radar: Control,factor: float) -> void:
    radar.draw_rect(Rect2(-86,-86,39,172),Color("ffb55344"))
    radar.draw_rect(Rect2(47,-86,39,172),Color("30dfdc44"))
    for i in range(0,stacks.size(),4):
        var size := Vector2(stacks[i+2],stacks[i+3])
        radar.draw_rect(Rect2((Vector2(stacks[i],stacks[i+1])-size/2)*factor,size*factor),Color("82929d"))
    radar.draw_line(Vector2(-52,-44*rail)*factor,Vector2(-52,12*rail)*factor,Color("ffbc50"),2)
    radar.draw_line(Vector2(-57,-28*rail)*factor,Vector2(-57,0)*factor,Color("65eaff"),3)
    radar.draw_circle(roof_boost*factor,3,Color("65eaff"))
    radar.draw_circle(boost*factor,3,Color("63ffbd"))

func deck_at(point: Vector3) -> int:
    for i in range(0,decks_data.size(),5):
        if point.y < decks_data[i+1]-0.08: continue
        if absf(point.x-decks_data[i])<=decks_data[i+3]/2 and absf(point.z-decks_data[i+2])<=decks_data[i+4]/2:
            return i
    return -1

func player_sector(point: Vector3) -> String:
    var i := deck_at(point)
    if i>=0: return "ТРУБЫ" if i==decks_data.size()-5 else "КРЫША"
    return sector(point.z,point.x)

func sector(z: float,x := 0.0) -> String:
    if x < -42: return "КРАН" if z*rail < -30 else ("Ж/Д МОСТ" if z*rail < -14 else "АНГАР")
    if x > 44: return "ТОННЕЛЬ" if absf(z)<16 else "НИЖНИЙ ДВОР"
    if z*apron < -32: return "ГЕНЕРАТОР"
    return "СВАЛКА" if z*apron<16 else "ПОГРУЗКА"

func terrain(arena) -> void:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var xs := [-64,-44,-28,28,44,64]
    var zs := [-64,-32,-16,16,32,64]
    for i in 5:
        for j in 5:
            var tint: String = ["605146","554b47","434857","394556","253846"][i]
            if j in [1,3]: tint = "424654"
            if i==2 and j==(0 if apron>0 else 4): tint = "513e3b"
            surface.set_color(Color(tint))
            for uv in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.ONE,Vector2i.ZERO,Vector2i.ONE,Vector2i.DOWN]:
                var x: float = xs[i+uv.x]
                var z: float = zs[j+uv.y]
                surface.add_vertex(Vector3(x,elevation(z,x),z))
    surface.generate_normals()
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.vertex_color_is_srgb = true
    surface.set_material(material)
    var mesh := surface.commit()
    arena.place(self,mesh)
    var collider := CollisionShape3D.new()
    collider.shape = mesh.create_trimesh_shape()
    add_child(collider)

func build(arena,sim: GarageSim) -> void:
    limit = sim.yard_limit()
    var plan := sim.scrapyard_plan()
    destination = plan.exit
    apron = -signf(destination.z)
    lanes = plan.lanes
    rail = plan.rail
    roof_boost.y *= rail
    boost.y *= rail
    pads = plan.pads
    stacks = plan.stacks
    terrain(arena)
    var parts := []
    for i in range(0,stacks.size(),4):
        var x := stacks[i]
        var z := stacks[i+1]
        if i>=48:
            # Gate foundations reach through the slope. The gap stays 10 m wide.
            var foot := Vector3(x,elevation(z,x)-0.6,z)
            var slab := Vector3(stacks[i+2],4.6,stacks[i+3])
            var center_gate := foot+Vector3.UP*2.3
            arena.block(self,center_gate,slab)
            parts.append([center_gate,slab,"343943"])
            var edge := x-signf(x)*(slab.x/2-0.35)
            var light := "72ecff" if z*apron<0 else "ffb94b"
            parts.append([Vector3(edge,center_gate.y,z),Vector3(0.7,4.7,3.2),light])
            parts.append([center_gate+Vector3.UP*1.95,Vector3(slab.x,0.42,3.1),"efa633"])
            for n in range(1,int(slab.x),2):
                parts.append([center_gate+Vector3(n-slab.x/2,0,0),Vector3(0.4,4.55,3.12),"596371"])
            continue
        var h := 24.0 if i>=40 else (4.0 if i<32 else 7.0)
        var center := Vector3(x,elevation(z,x)+h/2,z)
        var size := Vector3(stacks[i+2],h,stacks[i+3])
        arena.block(self,center,size)
        if i>=40: continue
        var tint: String = ["a84528","296174","b87526","754436"][int(i/4)%4]
        parts.append([center,size,tint])
        for sign_y in [-1,1]:
            parts.append([center+Vector3.UP*sign_y*(h/2-0.17),Vector3(size.x+0.12,0.31,size.z+0.12),"202a34"])
        for n in range(1,int(size.x)):
            parts.append([center+Vector3(n-size.x/2,0,0),Vector3(0.13,h-0.6,size.z+0.1),"303340"])
        for n in range(1,int(size.z)):
            parts.append([center+Vector3(0,0,n-size.z/2),Vector3(size.x+0.1,h-0.6,0.13),"303340"])
    var props = preload("res://presentation/scrap_props.gd")
    props.build(self,arena,parts,plan.press.z)
    decks_data = plan.decks
    props.roof_route(self,arena,parts,decks_data)
    var launcher := Vector3(roof_boost.x,0.06,roof_boost.y)
    parts.append([launcher,Vector3(4,0.08,4),"122635"])
    for n in range(-3,4):
        for j in 2:
            parts.append([launcher+Vector3(abs(n)*0.4-1.6+j*1.6,0.07,n*0.47),Vector3(0.52,0.08,0.51),"65eaff"])
    props.signboard(self,launcher+Vector3.UP*2.2,"НА КРЫШУ","65eaff")
    var press: Vector3 = plan.press
    period = int(press.y)
    crusher = arena.fight.mesh_node(arena.model([
        [Vector3(0,0.65,0),Vector3(10,1.3,5),"ef7023"],
        [Vector3(0,0.2,0),Vector3(10.2,0.3,5.2),"232b36"],
        [Vector3(0,1.75,0),Vector3(5,1,3),"424856"]]),self)
    crusher.position = Vector3(press.x,-1,press.z)
    alert = arena.fight.mesh_node(arena.model([[Vector3.ZERO,Vector3(10,0.08,5),"ff3022"]]),self)
    alert.position = Vector3(press.x,-5.93,press.z)
    for i in range(-5,5):
        for side in [-1,1]:
            parts.append([alert.position+Vector3(i+0.5,0,side*2.7),Vector3(0.95,0.06,0.35),"ffd458" if i%2 else "191e25"])
    for z in range(-16,17,4):
        parts.append([Vector3(0,0.012,z),Vector3(56,0.02,0.05),"333b48"])
    for x in range(-28,29,4):
        parts.append([Vector3(x,0.012,0),Vector3(0.05,0.02,32),"333b48"])
    for z in range(-58,61,2):
        var lane := lanes.x if z<0 else lanes.y
        var shift := lane*clampf((8-absf(absf(z)-24))/6,0,1)
        for x in [shift-3.5,shift+3.5]:
            parts.append([Vector3(x,elevation(z,x)+0.04,z),Vector3(0.16,0.07,0.5),"ffbd50"])
    for z in [-6,-14,-24,-34,-40]:
        var center_x := (lanes.x if apron>0 else lanes.y) if z==-24 else 0.0
        for i in range(-3,4):
            parts.append([Vector3(center_x+i*0.42,elevation(z+abs(i)*0.32)+0.04,(z+abs(i)*0.32)*apron),Vector3(0.48,0.06,0.43),"72ecff"])
    parts.append([Vector3(boost.x,0.04,boost.y),Vector3(4,0.06,4),"122635"])
    for i in 3:
        var p := Vector3(boost.x+i-1.6,0.09,boost.y+(i-1.6)*rail)
        parts.append([p+Vector3.RIGHT*0.7,Vector3(1.6,0.05,0.21),"63ffbd"])
        parts.append([p+Vector3.BACK*0.7*rail,Vector3(0.21,0.05,1.6),"63ffbd"])
    for x in [-26,26]:
        for z in [-10,10]:
            parts.append([Vector3(x,0.035,z),Vector3(5,0.05,4),"122635"])
            for dx in [-2,2]:
                parts.append([Vector3(x+dx,0.08,z),Vector3(0.18,0.05,4),"55ffd7"])
            for step in range(-3,4):
                parts.append([Vector3(x+step*0.45,0.08,z+signi(z)*(0.8-abs(step)*0.45)),Vector3(0.48,0.06,0.5),"63ffbd"])
    for pad in pads:
        var origin := Vector3(pad.x,elevation(pad.y,pad.x)+0.04,pad.y)
        parts.append([origin,Vector3(4,0.04,2.6),"1b2832"])
        for side in [-1,1]:
            parts.append([origin+Vector3(0,0.03,side*1.1),Vector3(3.7,0.02,0.14),"ff6251"])
        for i in range(-4,5):
            parts.append([origin+Vector3(i*0.42,0.03,0),Vector3(0.18,0.02,1.6),"526575"])
    arena.place(self,arena.model(parts))
    warning = arena.fight.ring(Color("ffce40"),self)
    warning.hide()
    activate(false)

func update_press(ticks: int,stopped: bool) -> void:
    var phase := ticks%period
    alert.visible = not stopped and phase>=period-54
    var lift := 1.0 if stopped else minf(clampf((phase-7)/40.0,0,1),(period-phase)/10.0)
    crusher.position.y = -6+lift*5

func signal_hatch(pad: Vector2, ticks: int) -> void:
    warning.visible = pad!=Vector2.ZERO
    if not warning.visible: return
    var at := Vector3(pad.x,elevation(pad.y,pad.x)+0.16,pad.y)
    if warning.position!=at:
        warning.position = at
        warning.reset_physics_interpolation()
    warning.scale = Vector3.ONE*(2.5+0.35*sin(ticks*0.35))

func activate(enabled: bool) -> void:
    visible = enabled
    collision_layer = 1 if enabled else 0

func launch(hero) -> void:
    if not hero.is_on_floor() or hero.velocity.y>0: return
    var p: Vector3 = hero.position
    if Vector2(p.x,p.z).distance_to(roof_boost)<2:
        hero.velocity = Vector3(-19,34,-4*rail)
        hero.dash_left = 0
        return
    if Vector2(p.x,p.z).distance_to(boost)<2:
        hero.velocity = Vector3(-16,33,-17*rail)
        hero.dash_left = 0
        return
    if absf(absf(p.x)-26)<2.5 and absf(absf(p.z)-10)<2:
        hero.velocity.y = 24
        hero.velocity.z = signf(p.z)*20
        hero.dash_left = 0
