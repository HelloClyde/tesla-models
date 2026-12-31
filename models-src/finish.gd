extends SceneTree

# Offline step for the compact .scn and .mesh assets, never run in the vehicle.
# Keep all shader instances and their textures embedded in each output resource.
# Host viewports can use a very bright panorama with GLES2. Shade from the
# model's own normals in camera space and bound highlights before compositing.
const SURFACE = """
shader_type spatial;
render_mode unshaded, @CULL@;
uniform vec3 pigment;
uniform float metal;
uniform float polish;
@MAP@
void fragment() {
    vec3 n = normalize(NORMAL);
    vec3 v = normalize(VIEW);
    vec3 up_axis = normalize((INV_CAMERA_MATRIX * vec4(0.0,1.0,0.0,0.0)).xyz);
    float up = clamp(dot(n,up_axis)*0.5+0.5,0.0,1.0);
    float edge = pow(1.0-clamp(dot(n,v),0.0,1.0),3.0);
    vec3 key_dir = normalize(vec3(-0.52,0.76,0.47));
    vec3 fill_dir = normalize(vec3(0.82,0.42,-0.32));
    float key = max(dot(n,key_dir),0.0);
    float fill = max(dot(n,fill_dir),0.0);
    vec3 base = pigment;
    @SAMPLE@
    @COLOR@
    vec3 skylight = mix(vec3(0.19,0.21,0.25),vec3(0.53,0.59,0.69),up);
    vec3 light_rgb = skylight + vec3(0.69,0.65,0.57)*key + vec3(0.26,0.32,0.44)*fill;
    float reflection = pow(max(dot(normalize(key_dir+v),n),0.0),mix(9.0,78.0,polish));
    float strip = pow(max(dot(normalize(fill_dir+v),n),0.0),mix(7.0,55.0,polish));
    vec3 fresnel = mix(vec3(0.045),base,metal);
    vec3 coat = base * light_rgb * (1.0-0.29*metal);
    coat += fresnel*(0.21+1.26*polish)*(reflection+0.66*strip);
    coat += vec3(0.29,0.41,0.57)*edge*(0.04+0.23*polish)*(0.25+up);
    @GLASS@
    float peak = max(coat.r,max(coat.g,coat.b));
    float excess = max(peak-0.53,0.0);
    coat *= (min(peak,0.53)+excess/(1.0+3.3*excess))/max(peak,0.00001);
    ALBEDO = OUTPUT_IS_SRGB ? pow(max(coat,vec3(0.0)),vec3(0.454545)) : coat;
}
"""
const SAMPLE = """
    vec4 texel = texture(livery,UV);
    @CUTOUT@
    vec3 swatch = texel.rgb;
    base *= OUTPUT_IS_SRGB ? pow(max(swatch,vec3(0.0)),vec3(2.2)) : swatch;
"""
const GLASS = """
    coat = mix(coat*vec3(0.39,0.61,0.77),vec3(0.48,0.67,0.77),0.48*edge);
    ALPHA = 0.46 + edge*0.46;
"""
var shaders={}
var coatings={}
var meshes={}
var failed=false
var bounds

func coat(mat,has_colors):
    if not mat is SpatialMaterial or mat.flags_unshaded:
        return mat
    var use_colors=has_colors and mat.vertex_color_use_as_albedo
    var variant=str(mat.get_instance_id())+("_color" if use_colors else "")
    if coatings.has(variant):
        return coatings[variant]
    var tex=mat.albedo_texture
    var glass=mat.resource_name=="Canopy_Glass"
    var cull="cull_disabled" if mat.params_cull_mode==SpatialMaterial.CULL_DISABLED else "cull_back"
    assert(glass==mat.flags_transparent)
    var cutout=tex and mat.params_use_alpha_scissor
    var key=cull+("_map" if tex else "_solid")+("_glass" if glass else "")+("_mask" if cutout else "")+("_color" if use_colors else "")
    if not shaders.has(key):
        var code=SURFACE.replace("@CULL@",cull)
        code=code.replace("@MAP@",("uniform sampler2D livery : hint_albedo;" if tex else "")+("uniform float cutoff;" if cutout else ""))
        code=code.replace("@SAMPLE@",SAMPLE if tex else "")
        code=code.replace("@CUTOUT@","if (texel.a < cutoff) { discard; }" if cutout else "")
        code=code.replace("@COLOR@","base *= COLOR.rgb;" if use_colors else "")
        code=code.replace("@GLASS@",GLASS if glass else "")
        var shader=Shader.new()
        shader.code=code
        shaders[key]=shader
    var result=ShaderMaterial.new()
    result.shader=shaders[key]
    result.resource_name="Finish_"+mat.resource_name
    result.render_priority=mat.render_priority
    var c=mat.albedo_color
    result.set_shader_param("pigment",Vector3(pow(c.r,2.2),pow(c.g,2.2),pow(c.b,2.2)))
    result.set_shader_param("polish",clamp(1.0-mat.roughness,0.0,1.0))
    result.set_shader_param("metal",mat.metallic)
    if tex:
        result.set_shader_param("livery",tex)
    if cutout:
        result.set_shader_param("cutoff",mat.params_alpha_scissor_threshold)
    coatings[variant]=result
    return result

func finish_mesh(mesh):
    if meshes.has(mesh):
        return
    for i in range(mesh.get_surface_count()):
        var old=mesh.surface_get_material(i)
        if old:
            mesh.surface_set_material(i,coat(old,mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR))
    meshes[mesh]=true

func visit(node,parent,shown):
    var pose=parent
    if node is Spatial:
        pose=parent*node.transform
        shown=shown and node.visible and not node.name.begins_with("Exhaust")
    if node is MeshInstance and node.mesh:
        finish_mesh(node.mesh)
        for i in range(node.mesh.get_surface_count()):
            # The GLES2 target cannot read back vertex arrays. Measure the closed
            # pose once during export, without afterburner or hidden objects.
            if shown:
                var data=node.mesh.surface_get_arrays(i)
                for point in data[Mesh.ARRAY_VERTEX]:
                    var x=pose.xform(point)
                    bounds=AABB(x,Vector3.ZERO) if bounds==null else bounds.expand(x)
            var specific=node.get_surface_material(i)
            if specific:
                node.set_surface_material(i,coat(specific,node.mesh.surface_get_format(i) & Mesh.ARRAY_FORMAT_COLOR))
    for child in node.get_children():
        visit(child,pose,shown)

func _init():
    call_deferred("start")

func start():
    var dir=Directory.new()
    if not dir.dir_exists("res://finish"):
        dir.make_dir("res://finish")
    for file in ["app-Vesper.scn","app-Bastion.scn","Kit1Body.mesh","Kit1Wing.mesh","Kit2Body.mesh","Kit3Body.mesh"]:
        shaders.clear()
        coatings.clear()
        meshes.clear()
        var resource=load("res://"+file)
        if resource is PackedScene:
            var root=resource.instance()
            bounds=null
            visit(root,Transform.IDENTITY,true)
            root.set_meta("finish","bounded-v1")
            root.set_meta("park_bounds",bounds)
            print("PARK ",file," ",bounds)
            resource=PackedScene.new()
            if resource.pack(root)!=OK:
                failed=true
            root.free()
        else:
            finish_mesh(resource)
        var dst="res://finish/"+file
        if not coatings.size() or ResourceSaver.save(dst,resource,ResourceSaver.FLAG_BUNDLE_RESOURCES)!=OK or not ResourceLoader.get_dependencies(dst).empty():
            print("FAILED ",file)
            failed=true
        print("BAKED ",file," ",meshes.size()," meshes, ",coatings.size()," finishes, ",shaders.size()," shaders")
    quit(1 if failed else 0)
