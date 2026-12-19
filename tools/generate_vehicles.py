import bpy
import math
import os
from mathutils import Vector

# RALLY DUEL low-poly rally vehicle generator.
# Blender runs headlessly in GitHub Actions and exports Godot-ready GLB files.

def mat(name, color, metallic=0.0, roughness=0.45):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1.0)
    m.use_nodes = True
    bs = m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value = (*color, 1.0)
    bs.inputs["Metallic"].default_value = metallic
    bs.inputs["Roughness"].default_value = roughness
    return m

PAINT_BLUE = mat("Rally Blue", (0.018, 0.075, 0.48), 0.42, 0.28)
PAINT_RED = mat("Marlboro Red", (0.78, 0.018, 0.025), 0.28, 0.3)
WHITE = mat("Warm Rally White", (0.92, 0.92, 0.86), 0.18, 0.32)
GLASS = mat("Dark Tinted Glass", (0.025, 0.075, 0.095), 0.25, 0.18)
RUBBER = mat("Tyre Rubber", (0.012, 0.014, 0.018), 0.0, 0.86)
TREAD = mat("Tread Sidewall", (0.035, 0.04, 0.045), 0.0, 0.8)
METAL = mat("Wheel Gunmetal", (0.22, 0.25, 0.28), 0.78, 0.28)
DARK = mat("Grille and Trim", (0.018, 0.022, 0.026), 0.1, 0.6)
LAMP = mat("Headlamp", (0.78, 0.88, 0.95), 0.18, 0.2)
GOLD = mat("Rally Gold", (0.82, 0.55, 0.12), 0.7, 0.3)

def cube(name, loc, scale, material, bevel=0.06):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.dimensions = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if material: o.data.materials.append(material)
    if bevel:
        mod = o.modifiers.new("Crisp low-poly edges", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        o.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
    return o

def uv_sphere(name, loc, scale, material):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(material)
    return o

def cylinder(name, loc, radius, depth, material, rotation=(0,math.pi/2,0), vertices=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc, rotation=rotation)
    o=bpy.context.object; o.name=name; o.data.materials.append(material)
    bevel=o.modifiers.new("Rim edge", "BEVEL"); bevel.width=0.018; bevel.segments=1
    o.modifiers.new("Normals", "WEIGHTED_NORMAL")
    return o

def text_obj(body, name, loc, size, material, rotation=(math.pi/2,0,0), extrude=0.001):
    bpy.ops.object.text_add(location=loc, rotation=rotation)
    o=bpy.context.object; o.name=name; o.data.body=body
    o.data.size=size; o.data.extrude=extrude; o.data.align_x="CENTER"
    o.data.materials.append(material)
    return o

def build_car(kind, origin):
    is_evo = kind == "evo6_marlboro"
    root = bpy.data.objects.new("RALLY_DUEL_" + kind, None)
    bpy.context.collection.objects.link(root)
    created=[]
    def track(o):
        created.append(o); return o
    def box(n,l,s,m,b=0.04): return track(cube(n,(origin[0]+l[0],origin[1]+l[1],origin[2]+l[2]),s,m,b))
    # Chassis and distinctive compact sedan silhouette. Front points toward -Y.
    paint = PAINT_RED if is_evo else PAINT_BLUE
    box("Underbody",(0,0,0.66),(1.72,4.35,0.34),DARK,0.08)
    box("Main sculpted body",(0,0,0.91),(1.88,4.28,0.63),paint,0.17)
    box("Front bumper",(0,-2.13,0.72),(1.94,0.34,0.38),paint,0.09)
    box("Rear bumper",(0,2.13,0.74),(1.94,0.34,0.38),paint,0.09)
    # Hood, trunk and raised rally cabin.
    box("Bonnet",(0,-1.35,1.255),(1.67,1.22,0.13),paint,0.07)
    box("Boot lid",(0,1.57,1.24),(1.68,0.82,0.13),paint,0.06)
    box("Cabin roof",(0,0.03,1.91),(1.48,1.62,0.16),paint,0.09)
    # Dark windshield and side/rear glass panels.
    box("Front windshield",(0,-0.83,1.62),(1.48,0.075,0.68),GLASS,0.035)
    box("Rear windshield",(0,0.91,1.62),(1.46,0.075,0.62),GLASS,0.035)
    for side in (-1,1):
        x=side*0.765
        box("Front side window",(x,-0.43,1.66),(0.055,0.78,0.52),GLASS,0.025)
        box("Rear side window",(x,0.43,1.66),(0.055,0.69,0.5),GLASS,0.025)
        box("Window pillar",(x,0.0,1.66),(0.075,0.10,0.62),paint,0.018)
        # Wide rally arches and mudflaps.
        for y in (-1.38,1.35):
            uv=track(uv_sphere("Wide fender flare",(origin[0]+side*0.91,origin[1]+y,origin[2]+0.83),(0.17,0.62,0.51),DARK))
        box("Rally mudflap",(side*0.88,2.00,0.40),(0.10,0.22,0.48),DARK,0.02)
    # Each wheel is a real assembly so tyre, rim, hub and spokes rotate together.
    for side in (-1,1):
        for y in (-1.38,1.35):
            x=origin[0]+side*0.96; yy=origin[1]+y; z=origin[2]+0.62
            axle_name = "Front" if y < 0 else "Rear"
            side_name = "Left" if side < 0 else "Right"
            wheel_root=bpy.data.objects.new("Wheel_"+axle_name+"_"+side_name, None)
            bpy.context.collection.objects.link(wheel_root)
            wheel_root.location=(x,yy,z)
            bpy.context.view_layer.update()
            created.append(wheel_root)

            tyre=cylinder("Independent rally tyre",(x,yy,z),0.43,0.27,RUBBER,vertices=20)
            rim=cylinder("Alloy rim",(x+side*0.145,yy,z),0.285,0.035,GOLD if is_evo else METAL,vertices=16)
            hub=cylinder("Wheel hub",(x+side*0.17,yy,z),0.095,0.045,DARK,vertices=12)
            for part in (tyre,rim,hub):
                part.parent=wheel_root
                part.matrix_parent_inverse=wheel_root.matrix_world.inverted()
            for a in range(8):
                ang=a*math.tau/8
                spoke=cube("Wheel spoke",(origin[0]+side*1.145,origin[1]+y+math.sin(ang)*0.18,origin[2]+0.62+math.cos(ang)*0.18),(0.035,0.22,0.045),METAL,0.008)
                spoke.rotation_euler[0]=ang
                spoke.parent=wheel_root
                spoke.matrix_parent_inverse=wheel_root.matrix_world.inverted()
    # Front lighting and grille.
    for side in (-1,1):
        box("Headlight",(side*0.63,-2.315,0.99),(0.48,0.045,0.22),LAMP,0.035)
        box("Fog lamp",(side*0.68,-2.33,0.68),(0.19,0.045,0.12),LAMP,0.02)
        box("Tail light",(side*0.68,2.315,0.98),(0.40,0.04,0.20),PAINT_RED if is_evo else mat("Subaru tail lamp", (0.55,0.025,0.018)),0.02)
    box("Front grille",(0,-2.335,0.80),(0.65,0.04,0.18),DARK,0.025)
    # Functional-looking hood vents / scoop.
    if is_evo:
        box("Evo bonnet power bulge",(0,-1.30,1.34),(0.70,0.50,0.12),PAINT_RED,0.07)
        box("Evo bonnet vent",(0,-1.27,1.414),(0.38,0.20,0.035),DARK,0.018)
        box("Evo VI front splitter",(0,-2.29,0.53),(1.90,0.22,0.10),DARK,0.025)
        # Marlboro white/red rally livery panels.
        box("White Marlboro bonnet field",(0,-1.36,1.333),(1.52,1.05,0.035),WHITE,0.018)
        box("Red Marlboro bonnet stripe left",(-0.49,-1.37,1.357),(0.18,1.02,0.018),PAINT_RED,0.006)
        box("Red Marlboro bonnet stripe right",(0.49,-1.37,1.357),(0.18,1.02,0.018),PAINT_RED,0.006)
        text_obj("Marlboro","Marlboro bonnet wordmark",(origin[0],origin[1]-1.40,origin[2]+1.37),0.23,PAINT_RED)
        # Large two-plane rally wing.
        box("Evo rear wing blade",(0,1.91,1.82),(1.92,0.30,0.12),DARK,0.035)
        for side in (-1,1):
            box("Evo wing support",(side*0.57,1.83,1.58),(0.09,0.16,0.46),DARK,0.02)
        # White side panels with red rally graphics and sponsor-style blocks.
        for side in (-1,1):
            box("White side livery panel",(side*0.951,0.05,1.02),(0.025,1.50,0.36),WHITE,0.01)
            box("Red side livery slash",(side*0.971,-0.10,1.04),(0.025,0.20,0.40),PAINT_RED,0.008)
            text_obj("Marlboro","Side Marlboro wordmark",(origin[0]+side*0.98,origin[1]+0.18,origin[2]+1.12),0.17,PAINT_RED,rotation=(math.pi/2,0,math.pi/2))
        box("Roof rally panel",(0,0.02,2.01),(0.70,0.95,0.035),WHITE,0.015)
        text_obj("6","Roof number",(origin[0],origin[1]+0.02,origin[2]+2.035),0.52,PAINT_RED,rotation=(0,0,0))
        box("Rear rally diffuser",(0,2.30,0.51),(1.65,0.25,0.16),DARK,0.025)
    else:
        # GC8 identity: compact bonnet scoop, rounder nose and tall rear wing.
        box("GC8 bonnet scoop",(0,-1.20,1.39),(0.62,0.46,0.20),PAINT_BLUE,0.08)
        box("GC8 scoop opening",(0,-1.205,1.50),(0.38,0.06,0.035),DARK,0.012)
        box("GC8 rear wing",(0,1.91,1.78),(1.78,0.27,0.30),PAINT_BLUE,0.06)
        for side in (-1,1):
            box("GC8 wing support",(side*0.55,1.82,1.53),(0.09,0.13,0.43),DARK,0.02)
            box("GC8 lower side skirt",(side*0.88,0.15,0.51),(0.14,2.55,0.16),DARK,0.025)
        box("GC8 front splitter",(0,-2.27,0.52),(1.86,0.20,0.09),DARK,0.02)
        # Small rally sponsor blocks, no trademarked tobacco graphics on Subaru.
        box("GC8 white door number panel",(0.955,0.18,1.04),(0.025,0.72,0.36),WHITE,0.01)
        text_obj("555","GC8 door number",(origin[0]+0.98,origin[1]+0.18,origin[2]+1.11),0.19,PAINT_BLUE,rotation=(math.pi/2,0,math.pi/2))
    # Mirrors, exhaust, tow hooks, and interior hint.
    for side in (-1,1):
        box("Side mirror",(side*0.91,-0.70,1.48),(0.22,0.24,0.15),DARK,0.04)
        box("Door handle",(side*0.956,0.35,1.02),(0.035,0.18,0.045),METAL,0.01)
    cylinder("Exhaust tip",(origin[0]+0.52,origin[1]+2.34,origin[2]+0.52),0.09,0.22,METAL,rotation=(math.pi/2,0,0),vertices=12)
    box("Dashboard",(0,-0.10,1.46),(1.20,0.18,0.16),DARK,0.025)
    # Parent all created parts under one named vehicle root.
    for o in created:
        o.parent=root
        o.matrix_parent_inverse=root.matrix_world.inverted()
    root.location=origin
    return root

def export_vehicle(root, filepath):
    filepath = os.path.abspath(filepath)
    os.makedirs(os.path.dirname(filepath), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    for child in root.children_recursive:
        child.select_set(True)
    bpy.context.view_layer.objects.active = root
    bpy.ops.export_scene.gltf(filepath=filepath, export_format="GLB", use_selection=True, export_apply=True)
    if not os.path.isfile(filepath) or os.path.getsize(filepath) < 1024:
        raise RuntimeError("GLB export missing or unexpectedly small: " + filepath)
    print("Exported", filepath, os.path.getsize(filepath), "bytes")

# Export each car separately at the origin so Godot can instance them independently.
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
evo = build_car("evo6_marlboro",(0,0,0))
export_vehicle(evo, "art/vehicles/evo_vi_marlboro.glb")
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
subaru = build_car("subaru_gc8",(0,0,0))
export_vehicle(subaru, "art/vehicles/subaru_gc8.glb")
print("RALLY DUEL vehicle GLBs exported")
