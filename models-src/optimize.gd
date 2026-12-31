extends SceneTree
# Convert the large desktop scenes into compact, script-free local Godot resources.
var textures={}
var total=0
var output=0
var new_meshes={}
func shrink(node):
    if node is MeshInstance and node.mesh:
        var mesh = node.mesh
        for i in range(mesh.get_surface_count()):
            var mat=node.get_active_material(i)
            if not mat is SpatialMaterial:
                continue
            for t in range(SpatialMaterial.TEXTURE_MAX):
                var tex=mat.get_texture(t)
                if not tex or textures.has(tex):
                    continue
                var w=tex.get_width()
                var h=tex.get_height()
                total+=w*h
                if max(w,h)>1024:
                    var image=tex.get_data()
                    if image.is_compressed():
                        image.decompress()
                    var scale=1024.0/float(max(w,h))
                    image.resize(int(round(w*scale)),int(round(h*scale)),Image.INTERPOLATE_LANCZOS)
                    # Store only level 0. Godot 3.2 expects its exact byte count.
                    # The texture flag still requests filtering at upload time.
                    image.clear_mipmaps()
                    tex.create_from_image(image,tex.flags)
                output+=tex.get_width()*tex.get_height()
                textures[tex]=1
        # The importer may duplicate identical links and wheels. Share complete array meshes.
        if mesh is ArrayMesh and mesh.get_surface_count()==1:
            var arrays=mesh.surface_get_arrays(0)
            var key=var2bytes(arrays).hex_encode().md5_text()+str(mesh.surface_get_material(0))
            if key in new_meshes:
                node.mesh=new_meshes[key]
            else:
                new_meshes[key]=mesh
    for child in node.get_children():
        shrink(child)

func _init():
    call_deferred("start")
func start():
    for id in ["Vesper","Bastion"]:
        new_meshes.clear()
        textures.clear()
        output=0
        total=0
        var src=load("res://"+id+".scn")
        var root=src.instance()
        shrink(root)
        var target=PackedScene.new()
        if target.pack(root)!=OK or ResourceSaver.save("res://app-"+id+".scn",target,ResourceSaver.FLAG_BUNDLE_RESOURCES)!=OK:
            print("FAILED ",id)
            quit(1)
            return
        print(id," ",total," texels -> ",output," ",new_meshes.size()," distinct meshes")
        root.free()
    quit()
