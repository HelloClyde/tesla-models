extends SceneTree

# A self-contained regression test. The reference box is synthetic, with no
# factory resources. It has the proportions of the two supported body meshes.
var failed=false
var shots=0

func _init():
    call_deferred("run")

func check(ok,label):
    if not ok:
        print("FAIL ",label)
        failed=true

func render(name):
    var jet=name=="Vesper"
    var pack=load("res://Ego/ClydeY/"+name+".scn")
    var scene=pack.instance()
    var host=Spatial.new()
    var body=MeshInstance.new()
    var floor_node=MeshInstance.new()
    var adapter=load("res://Ego/ClydeY/Rig.gd").new()
    var origin=Spatial.new()
    host.add_child(origin)
    origin.add_child(body)
    host.add_child(floor_node)
    floor_node.name="Floor"
    floor_node.mesh=PlaneMesh.new()
    floor_node.translation=Vector3(0,-0.00766,0)
    body.mesh=CubeMesh.new()
    body.mesh.size=Vector3(4.75,1.44,1.92)
    origin.translation=Vector3(.011,.857,0)
    adapter.rig=scene
    adapter.body=body
    check(adapter._fit_to_car(host),name+" placement")
    var bounds=scene.transform.xform(scene.get_meta("park_bounds"))
    check(abs(bounds.position.x+2.364)<.001 and abs(bounds.end.x-2.386)<.001,name+" length")
    check(abs(bounds.position.y+0.00666)<.001,name+" contact")
    check(abs(bounds.position.z+bounds.end.z)<.001,name+" centerline")
    check(abs(scene.scale.x-scene.scale.z)+abs(scene.scale.x-scene.scale.y)<.0001,name+" uniform")
    var prev=scene.transform
    body.mesh.size.x=1.0
    check(not adapter._fit_to_car(host) and scene.transform==prev,name+" reject unsuitable base")
    adapter.free()
    host.free()
    get_root().add_child(scene)
    var cam=Camera.new()
    var env=Environment.new()
    env.background_mode=Environment.BG_COLOR
    env.background_color=Color(0,0,0)
    env.ambient_light_color=Color(1,1,1)
    cam.environment=env
    cam.fov=31.0
    get_root().add_child(cam)
    cam.look_at_from_position(Vector3(1.1,1.58,-6.28),Vector3(0,.79,0),Vector3.UP)
    cam.current=true
    var sun=DirectionalLight.new()
    get_root().add_child(sun)
    sun.rotation_degrees=Vector3(-52,39,0)
    var peaks=[]
    for energy in [0.0,16.0]:
        env.ambient_light_energy=energy
        sun.light_energy=energy*2.0
        yield(self,"idle_frame")
        yield(self,"idle_frame")
        yield(self,"idle_frame")
        var frame=get_root().get_texture().get_data()
        var pixels=0
        var white=0
        var blue=0
        var red=0
        var peak=0.0
        var left=frame.get_width()
        var right=0
        frame.lock()
        for y in range(0,frame.get_height(),2):
            for x in range(0,frame.get_width(),2):
                var c=frame.get_pixel(x,y)
                var high=max(c.r,max(c.g,c.b))
                if high<.02:
                    continue
                peak=max(peak,high)
                left=min(left,x)
                right=max(right,x)
                pixels+=1
                if min(c.r,min(c.g,c.b))>.96:
                    white+=1
                if c.b>c.r+.09:
                    blue+=1
                if c.r>c.g+.18 and c.r>c.b+.18:
                    red+=1
        frame.unlock()
        var span=float(right-left)/frame.get_width()
        print("FRAME ",name," energy=",energy," width=",span," samples=",pixels," peak=",peak," white=",white," blue=",blue," red=",red)
        check(pixels>3000 and span>.76 and span<.93,name+" framing")
        check(white*100<pixels and peak>.5 and peak<.96,name+" highlights")
        if jet:
            check(blue>pixels/3 and red>100,name+" camouflage and insignia")
        peaks.append(peak)
        shots+=1
    check(abs(peaks[0]-peaks[1])<.02,name+" stable finish")
    scene.free()
    cam.free()
    sun.free()
    yield(self,"idle_frame")

func run():
    for id in ["su27","bastion"]:
        check(ProjectSettings.load_resource_pack("res://"+id+".zip"),id+" bundle")
        yield(render("Vesper" if id=="su27" else "Bastion"),"completed")
    for i in [1,2,3]:
        check(ProjectSettings.load_resource_pack("res://"+["gt","touring","trail"][i-1]+".zip"),"kit")
        var validator=load("res://Ego/ClydeY/Kit.gd").new()
        check(validator._finished(load("res://Ego/ClydeY/Kit"+str(i)+"Body.mesh")),"accessory")
        if i==1:
            check(validator._finished(load("res://Ego/ClydeY/Kit1Wing.mesh")),"wing")
        validator.free()
    if shots==4 and not failed:
        print("PASS livery and fit")
        quit()
    else:
        quit(1)
