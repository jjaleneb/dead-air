"""Generates scenes/booth.tscn for Dead Air.

Run from the project root:  python3 tools/gen_booth.py scenes/booth.tscn
The scene is written from code so the desk layout can be checked for overlaps
(check_layout) every time it is regenerated."""
import sys
import math
OUT = sys.argv[1] if len(sys.argv) > 1 else "booth.tscn"

I = "1, 0, 0, 0, 1, 0, 0, 0, 1"  # identity basis
ROT_X_DOWN12 = "1, 0, 0, 0, 0.978148, -0.207912, 0, 0.207912, 0.978148"
ROT_X_POS90 = "1, 0, 0, 0, 0, 1, 0, -1, 0"   # cylinder axis Y -> faces +Z
ROT_SUN = "1, 0, 0, 0, 0.642788, -0.766044, 0, 0.766044, 0.642788"

subs = []      # sub_resource text blocks
nodes = []     # node text blocks


def col(r, g, b, a=1.0):
    return f"Color({r}, {g}, {b}, {a})"


def v3(x, y, z):
    return f"Vector3({x}, {y}, {z})"


def rot_y(deg):
    """Basis (as columns) for a turn of deg degrees about the vertical axis."""
    c_, s_ = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return f"{c_}, 0, {-s_}, 0, 1, 0, {s_}, 0, {c_}"


def xf(x, y, z, basis=I):
    """basis is written as three COLUMNS (the node's local X, Y and Z axes), which
    is how rotations are usually reasoned about. A .tscn file stores the basis
    ROW by row, so transpose before writing. (Writing columns as-is silently
    applies the opposite rotation: lights point up, cameras tilt the wrong way.)"""
    v = [float(n) for n in basis.split(",")]
    cols = (v[0:3], v[3:6], v[6:9])
    rows = [cols[c][r] for r in range(3) for c in range(3)]
    fmt = ", ".join(f"{n:g}" for n in rows)
    return f"Transform3D({fmt}, {x}, {y}, {z})"


def sub(kind, sid, **props):
    lines = [f'[sub_resource type="{kind}" id="{sid}"]']
    for k, v in props.items():
        lines.append(f"{k} = {v}")
    subs.append("\n".join(lines))
    return f'SubResource("{sid}")'


def node(name, kind, parent=None, groups=None, node_paths=None, **props):
    if kind.startswith("instance:"):
        head = f'[node name="{name}"'
    else:
        head = f'[node name="{name}" type="{kind}"'
    if parent is not None:
        head += f' parent="{parent}"'
    if node_paths:
        head += " node_paths=PackedStringArray(" + ", ".join(f'"{n}"' for n in node_paths) + ")"
    if groups:
        head += " groups=[" + ", ".join(f'"{g}"' for g in groups) + "]"
    if kind.startswith("instance:"):
        head += f' instance=ExtResource("{kind[9:]}")'
    head += "]"
    lines = [head] + [f"{k} = {v}" for k, v in props.items()]
    nodes.append("\n".join(lines))


# ---------- materials ----------
def mat(sid, color, emission=None, energy=1.0, rough=0.9, **extra):
    props = dict(albedo_color=color, roughness=rough)
    if emission:
        props.update(emission_enabled="true", emission=emission,
                     emission_energy_multiplier=energy)
    props.update(extra)
    return sub("StandardMaterial3D", sid, **props)


TEX = {}        # texture path -> ext_resource id (added to the scene header)


def tex(name):
    """ExtResource for res://art/textures/<name>."""
    if name not in TEX:
        TEX[name] = f"tx_{len(TEX)}"
    return f'ExtResource("{TEX[name]}")'


def imat(sid, albedo, normal=None, rough_tex=None, rough=0.8, scale=(1, 1, 1), normal_scale=1.0, **extra):
    """A material from the generated image textures (tools/gen_textures.py).
    Triplanar mapping with uv1_scale = repeats per metre, so CSG walls need no UVs."""
    props = dict(albedo_texture=tex(albedo), roughness=rough, uv1_triplanar="true",
                 uv1_scale=v3(*scale))
    if normal:
        props.update(normal_enabled="true", normal_texture=tex(normal), normal_scale=normal_scale)
    if rough_tex:
        props.update(roughness_texture=tex(rough_tex), roughness=1.0)
    props.update(extra)
    return sub("StandardMaterial3D", sid, **props)


def poster_mat(sid, image, glow=0.0):
    props = dict(albedo_texture=tex(image), roughness=0.85)
    if glow:
        props.update(emission_enabled="true", emission_texture=tex(image), emission_energy_multiplier=glow)
    return sub("StandardMaterial3D", sid, **props)


def rgba(c):
    return ", ".join(str(x) for x in (*c, 1.0))


def tmat(sid, dark, light, noise_type=3, freq=0.02, scale=(1, 1, 1), rough=0.85,
         octaves=4, bump=3.0, metallic=0.0):
    """A material textured with procedural noise (no image files needed).
    noise_type: 0 simplex, 2 cellular, 3 perlin, 5 value. Triplanar mapping
    projects the texture from the world axes, so CSG walls don't need UVs."""
    noise = sub("FastNoiseLite", f"n_{sid}", noise_type=noise_type, frequency=freq,
                fractal_octaves=octaves)
    ramp = sub("Gradient", f"g_{sid}", offsets="PackedFloat32Array(0, 1)",
               colors=f"PackedColorArray({rgba(dark)}, {rgba(light)})")
    albedo = sub("NoiseTexture2D", f"t_{sid}", width=512, height=512, seamless="true",
                 noise=noise, color_ramp=ramp)
    normal = sub("NoiseTexture2D", f"nt_{sid}", width=512, height=512, seamless="true",
                 as_normal_map="true", bump_strength=bump, noise=noise)
    return sub("StandardMaterial3D", sid, albedo_texture=albedo, roughness=rough,
               metallic=metallic, normal_enabled="true", normal_texture=normal,
               normal_scale=0.6, uv1_triplanar="true", uv1_scale=v3(*scale))


M = {
    "brick":   mat("m_brick", col(0.2, 0.075, 0.05), rough=0.95),
    "concrete": mat("m_concrete", col(0.28, 0.28, 0.27), rough=0.95),
    # Wood panelling: grain stretched vertically (small Y scale = long streaks).
    # Vertical tongue-and-groove walnut planks, 10 cm wide, one texture per metre.
    "wood":    imat("m_wood", "wall_planks_albedo.png", "wall_planks_normal.png", "wall_planks_rough.png"),
    # Desk top: grain runs along X.
    "desk":    imat("m_desk", "wall_planks_albedo.png", "wall_planks_normal.png", "wall_planks_rough.png", scale=(0.5, 0.5, 0.5)),
    "carpet":  imat("m_carpet", "carpet_albedo.png", "carpet_normal.png", rough=1.0, scale=(2, 2, 2)),
    "ceiling": imat("m_ceiling", "ceiling_albedo.png", "ceiling_normal.png", rough=1.0, scale=(1.667, 1.667, 1.667)),
    "door":    imat("m_door", "wall_planks_albedo.png", "wall_planks_normal.png", "wall_planks_rough.png", scale=(1.4, 1, 1.4)),
    "crate":   tmat("m_crate", (0.25, 0.17, 0.08), (0.5, 0.36, 0.2), freq=0.04, scale=(0.3, 2, 2)),
    "metal":   tmat("m_metal", (0.1, 0.1, 0.11), (0.24, 0.24, 0.26), freq=0.08, scale=(2, 2, 2), rough=0.45, bump=1.0, metallic=0.4),
    "gravel":  tmat("m_gravel", (0.14, 0.13, 0.12), (0.36, 0.34, 0.3), noise_type=2, freq=0.5, scale=(1.5, 1.5, 1.5), rough=1.0, bump=6.0),
    "house":   tmat("m_house", (0.22, 0.2, 0.17), (0.36, 0.33, 0.28), noise_type=5, freq=0.06, scale=(0.4, 3, 0.4), bump=2.0),
    "brick":   tmat("m_brick", (0.22, 0.09, 0.06), (0.42, 0.2, 0.13), noise_type=2, freq=0.3, scale=(1.5, 3, 1.5), bump=4.0),
    "hill":    tmat("m_hill", (0.015, 0.02, 0.02), (0.05, 0.06, 0.05), freq=0.02, scale=(0.05, 0.05, 0.05), rough=1.0),
    "leaves":  mat("m_leaves", col(0.15, 0.35, 0.12)),
    "lava":    mat("m_lava", col(0.9, 0.35, 0.1), col(1, 0.4, 0.1), 1.4, rough=0.2),
    "poster":  mat("m_poster", col(0.85, 0.7, 0.35)),
    "beige":   mat("m_beige", col(0.72, 0.66, 0.54), rough=0.6),
    "binder":  mat("m_binder", col(0.35, 0.08, 0.07), rough=0.7),
    "paper":   mat("m_paper", col(0.85, 0.8, 0.68)),
    "mug":     mat("m_mug", col(0.8, 0.78, 0.72), rough=0.35),
    "green":   mat("m_btn_green", col(0.1, 0.5, 0.15), col(0.2, 1, 0.3), 1.5),
    "red":     mat("m_btn_red", col(0.5, 0.05, 0.05), col(1, 0.1, 0.1), 2.0),
    "amber":   mat("m_amber", col(0.6, 0.4, 0.1), col(1, 0.65, 0.2), 2.2),
    "knob":    mat("m_knob", col(0.85, 0.83, 0.78), rough=0.4),
    "lampshade": mat("m_lampshade", col(0.18, 0.28, 0.16), rough=0.6),
    "roof":    mat("m_roof", col(0.07, 0.06, 0.06)),
    "truck":   mat("m_truck", col(0.35, 0.18, 0.08), rough=0.45, metallic=0.3),
    "glow":    mat("m_houseglow", col(0.9, 0.7, 0.4), col(1, 0.72, 0.4), 2.0),
    "townlight": mat("m_townlight", col(1, 0.8, 0.5), col(1, 0.75, 0.45), 6.0),
    "beacon":  mat("m_beacon", col(1, 0.1, 0.1), col(1, 0.1, 0.05), 8.0),
    "bulb":    mat("m_bulb", col(1, 0.6, 0.3), col(1, 0.55, 0.2), 10.0),
    "foam":    tmat("m_foam", (0.06, 0.06, 0.07), (0.14, 0.14, 0.16), noise_type=2, freq=0.6, scale=(4, 4, 4), rough=1.0, bump=8.0),
    "frame":   mat("m_frame", col(0.08, 0.05, 0.03), rough=0.6),
    # 80s almond mini-blinds, yellowed by years of cigarettes and sun; a little vinyl sheen.
    "blind":   mat("m_blind", col(0.74, 0.62, 0.38), rough=0.42, metallic=0.15),
    "blind_old": mat("m_blind_old", col(0.62, 0.48, 0.24), rough=0.5, metallic=0.1),
    "wand":    mat("m_wand", col(0.85, 0.8, 0.62, 0.45), rough=0.15, transparency=1),
    "cord":    mat("m_cord", col(0.58, 0.5, 0.34), rough=0.9),
    "photo":   mat("m_photo", col(0.42, 0.4, 0.36), rough=0.3),
    "banner":  mat("m_banner", col(0.35, 0.06, 0.05), rough=0.8),
    "mustard": mat("m_mustard", col(0.75, 0.55, 0.18)),
    "card":    mat("m_card", col(0.88, 0.84, 0.72)),
    "glass":   mat("m_glass", col(0.6, 0.7, 0.8, 0.08), rough=0.05, metallic=0.3,
                   transparency=1),
}

# ---------- environment ----------
sky_mat = sub("ProceduralSkyMaterial", "skymat",
              sky_top_color=col(0.008, 0.012, 0.03), sky_horizon_color=col(0.05, 0.06, 0.1),
              ground_bottom_color=col(0.005, 0.005, 0.01), ground_horizon_color=col(0.04, 0.045, 0.07),
              sun_angle_max=0.01)
sky = sub("Sky", "sky", sky_material=sky_mat)
env = sub("Environment", "env",
          background_mode=2, sky=sky,
          ambient_light_source=3, ambient_light_energy=0.35,
          reflected_light_source=2,
          tonemap_mode=4, tonemap_exposure=1.15,
          ssao_enabled="true", ssao_radius=0.8, ssao_intensity=2.5,
          ssil_enabled="true", ssil_intensity=0.7,
          glow_enabled="true", glow_intensity=0.9, glow_strength=1.1, glow_bloom=0.06,
          glow_hdr_threshold=0.85,
          volumetric_fog_enabled="true", volumetric_fog_density=0.012,
          volumetric_fog_albedo=col(0.85, 0.85, 0.9), volumetric_fog_length=48.0,
          volumetric_fog_ambient_inject=0.2,
          adjustment_enabled="true", adjustment_contrast=1.12, adjustment_saturation=0.92)

# ---------- root ----------
node("Booth", "Node3D", script='ExtResource("1_booth")')
node("WorldEnvironment", "WorldEnvironment", ".", environment=env)
node("Moonlight", "DirectionalLight3D", ".",
     transform=xf(0, 10, 0, ROT_SUN),
     light_color=col(0.55, 0.62, 0.85), light_energy=0.15)

# ---------- room (CSG) ----------
node("Room", "CSGCombiner3D", ".", use_collision="true")


def csg(name, size, pos, material, parent="Room", operation=None):
    props = dict(transform=xf(*pos), size=v3(*size), material=M[material])
    if operation is not None:
        props["operation"] = operation
    node(name, "CSGBox3D", parent, **props)


csg("Floor", (4.2, 0.1, 3.7), (0, -0.05, -0.25), "carpet")
csg("Ceiling", (4.2, 0.1, 3.7), (0, 2.65, -0.25), "ceiling")
csg("BackWall", (4.2, 2.7, 0.1), (0, 1.3, -2.05), "wood")
csg("WindowHole", (2.2, 1.2, 0.4), (0, 1.45, -2.05), "wood", operation=2)  # sill at 0.85 m
csg("LeftWall", (0.1, 2.7, 3.7), (-2.05, 1.3, -0.25), "wood")
csg("RightWall", (0.1, 2.7, 3.7), (2.05, 1.3, -0.25), "wood")
csg("FrontWall", (4.2, 2.7, 0.1), (0, 1.3, 1.55), "wood")
csg("DoorHole", (0.4, 2.05, 0.95), (2.05, 1.025, 0.6), "door", operation=2)
csg("DoorHoleL", (0.4, 2.05, 0.95), (-2.05, 1.025, 1.02), "door", operation=2)
# Brick shell around the booth, so it reads as a building from the lot outside.
node("Shell", "CSGCombiner3D", ".", use_collision="true")
csg("ShellRight", (0.3, 3.2, 4.6), (2.25, 1.6, -0.25), "brick", parent="Shell")
csg("ShellLeft", (0.3, 3.2, 4.6), (-2.25, 1.6, -0.25), "brick", parent="Shell")
csg("ShellFront", (4.8, 3.2, 0.3), (0, 1.6, 1.75), "brick", parent="Shell")
csg("ShellBack", (4.8, 3.2, 0.3), (0, 1.6, -2.25), "brick", parent="Shell")
csg("ShellRoof", (4.8, 0.3, 4.6), (0, 2.85, -0.25), "brick", parent="Shell")
csg("ShellDoor", (0.6, 2.05, 0.95), (2.25, 1.025, 0.6), "brick", parent="Shell", operation=2)
csg("ShellWindow", (2.2, 1.2, 0.6), (0, 1.45, -2.25), "brick", parent="Shell", operation=2)
csg("ShellDoorL", (0.6, 2.05, 0.95), (-2.25, 1.025, 1.02), "brick", parent="Shell", operation=2)
# Transmitter room behind the left door: brick outside, bare concrete inside.
node("BackRoom", "CSGCombiner3D", ".", use_collision="true")
csg("BROuter", (3.4, 2.9, 3.2), (-3.95, 1.35, 0.35), "brick", parent="BackRoom")
csg("BRInner", (3.0, 2.6, 2.8), (-3.95, 1.3, 0.35), "concrete", parent="BackRoom", operation=2)
csg("BRDoor", (0.6, 2.05, 0.95), (-2.35, 1.025, 1.02), "concrete", parent="BackRoom", operation=2)
csg("ShelfLeft", (0.6, 0.04, 0.45), (-1.6, 0.77, -1.3), "desk")
csg("ShelfRight", (0.6, 0.04, 0.45), (1.6, 0.77, -1.3), "desk")

# ---------- interactables ----------
box_count = [0]


def box_mesh(size, material):
    box_count[0] += 1
    return sub("BoxMesh", f"bm{box_count[0]}", size=v3(*size), material=M[material])


def box_shape(size):
    box_count[0] += 1
    return sub("BoxShape3D", f"bs{box_count[0]}", size=v3(*size))


def cyl_mesh(sid, radius, height, material):
    return sub("CylinderMesh", sid, top_radius=radius, bottom_radius=radius,
               height=height, material=M[material])


def interactable(name, iid, prompt, pos, size, material, parent="Desk", model=None, model_offset=0.0):
    """A clickable desk object. `model` is a .glb ext_resource id: if given, the
    Blender model is shown instead of a grey box. The collision box is always the
    same size either way, so clicks and the layout check behave identically."""
    node(name, "StaticBody3D", parent, groups=["interactable"],
         transform=xf(*pos), script='ExtResource("2_interactable")',
         id=f'&"{iid}"', prompt=f'"{prompt}"')
    path = f"{parent}/{name}" if parent != "." else name
    if model:
        node("Model", f"instance:{model}", path, transform=xf(0, model_offset, 0))
    elif material:
        node("Mesh", "MeshInstance3D", path, mesh=box_mesh(size, material))
    node("Shape", "CollisionShape3D", path, shape=box_shape(size))
    return path


node("Desk", "Node3D", ".")

# Booth door (right wall). The hinge is the node's origin; breaker_job.gd swings it.
node("BoothDoor", "Node3D", ".", transform=xf(2.05, 0, 0.125))
interactable("Panel", "booth_door", "The door", (0, 1.0, 0.475), (0.05, 2.0, 0.92), "door", parent="BoothDoor")
node("Knob", "MeshInstance3D", "BoothDoor/Panel", transform=xf(-0.04, 0, 0.36),
     mesh=box_mesh((0.04, 0.06, 0.06), "metal"))
# Door to the transmitter room (left wall), hinged at its booth-side front edge.
node("BackDoor", "Node3D", ".", transform=xf(-2.05, 0, 0.555))
interactable("Panel", "back_door", "Transmitter room", (0, 1.0, 0.465), (0.05, 2.0, 0.9), "door", parent="BackDoor")
node("Knob", "MeshInstance3D", "BackDoor/Panel", transform=xf(0.04, 0, 0.36),
     mesh=box_mesh((0.04, 0.06, 0.06), "metal"))

# ----- transmitter room -----
node("Back", "Node3D", ".")
TX = (-5.13, 0.96, 0.35)
interactable("Transmitter", "transmitter", "Transmitter", TX, (0.66, 1.92, 0.84), None, parent="Back")
node("Model", "instance:m_transmitter", "Back/Transmitter", transform=xf(0, -0.96, 0, rot_y(90)))
node("TubeGlow", "OmniLight3D", "Back", transform=xf(-4.75, 1.05, 0.35),
     light_color=col(1, 0.55, 0.2), light_energy=0.5, omni_range=1.6)
node("Shelf", "instance:m_steel_shelf", "Back", transform=xf(-3.6, 0, -0.85))
for i, (kind, label) in enumerate((("833A", "833A"), ("4-400A", "4-400A"), ("813", "813"), ("833A_bad", "833A\\nBAD - DO NOT USE"))):
    bx = -3.95 + i * 0.235
    path = interactable(f"Box{i + 1}", f"tube_box_{kind}", "Spare tube: " + label.split("\\n")[0],
                        (bx, 0.56 + 0.135, -0.85), (0.124, 0.27, 0.124), None, parent="Back")
    node("Model", "instance:m_tubebox", path, transform=xf(0, -0.135, 0))
    node("Label", "Label3D", path, transform=xf(0, 0.03, 0.064), text=f'"{label}"', font_size=40,
         pixel_size=0.0009, outline_size=0, modulate=col(0.08, 0.06, 0.05), horizontal_alignment=1)
node("BackBulb", "OmniLight3D", "Back", transform=xf(-3.9, 2.25, 0.3),
     light_color=col(1, 0.78, 0.5), light_energy=0.9, omni_range=4.5, shadow_enabled="true")
node("BulbMesh", "MeshInstance3D", "Back", transform=xf(-3.9, 2.32, 0.3),
     mesh=sub("SphereMesh", "bulbmesh", radius=0.035, height=0.07, material=M["bulb"]))
node("BulbCord", "MeshInstance3D", "Back", transform=xf(-3.9, 2.46, 0.3),
     mesh=box_mesh((0.008, 0.28, 0.008), "metal"))

# The chair: only clickable while you're up and walking around.
interactable("Chair", "chair", "Sit back down", (0, 0.5, 0.62), (0.5, 0.5, 0.4), None, parent=".")


# ----- layout registry: every desk object is recorded here and checked for overlaps -----
DESK_Y = 0.77            # top surface of DeskTop (0.74 centre + 0.03 half-thickness)
DESK_X = (-1.3, 1.3)     # desk spans x -1.3..1.3
DESK_Z = (-1.2, -0.3)    # and z -1.2 (back) .. -0.3 (front)
placed = []              # (name, centre, size, resting_on)


def on_desk(h):
    """Centre height for an object of height h resting on the desk."""
    return round(DESK_Y + h / 2, 4)


def place(name, centre, size, resting_on="desk"):
    placed.append((name, centre, size, resting_on))
    return centre


def check_layout():
    def aabb(c, s):
        return [(c[i] - s[i] / 2, c[i] + s[i] / 2) for i in range(3)]
    problems = []
    for i, (a, ca, sa, _) in enumerate(placed):
        for b, cb, sb, _ in placed[i + 1:]:
            A, B = aabb(ca, sa), aabb(cb, sb)
            if all(A[k][0] < B[k][1] - 1e-4 and B[k][0] < A[k][1] - 1e-4 for k in range(3)):
                problems.append(f"overlap: {a} <-> {b}")
    for name, c, s, rest in placed:
        lo = aabb(c, s)
        if rest == "floor" and abs(lo[1][0]) > 1e-3:
            problems.append(f"{name} is not standing on the floor (bottom y={lo[1][0]:.3f})")
        if rest == "desk":
            if abs(lo[1][0] - DESK_Y) > 1e-3:
                problems.append(f"{name} is not resting on the desk (bottom y={lo[1][0]:.3f})")
            if lo[0][0] < DESK_X[0] or lo[0][1] > DESK_X[1] or lo[2][0] < DESK_Z[0] or lo[2][1] > DESK_Z[1]:
                problems.append(f"{name} hangs off the desk edge")
    if problems:
        raise SystemExit("DESK LAYOUT PROBLEMS:\n  " + "\n  ".join(problems))
    print(f"desk layout OK: {len(placed)} objects, no overlaps")


# The furniture itself is registered too, so nothing can be pushed into the desk or shelves.
place("DeskTop", (0, 0.74, -0.75), (2.6, 0.06, 0.9), "fixed")
place("DeskFront", (0, 0.36, -0.32), (2.6, 0.7, 0.05), "fixed")
place("ShelfLeft", (-1.6, 0.77, -1.3), (0.6, 0.04, 0.45), "fixed")
place("ShelfRight", (1.6, 0.77, -1.3), (0.6, 0.04, 0.45), "fixed")

# ----- interactables on the desk -----
# Every model below was exported from art/source/desk_props.blend with its origin at
# the bottom centre of its bounding box, so a model sitting on something is placed at
# y = surface, and inside a clickable body (whose origin is the box centre) at -h/2.
def model_at(name, model, parent, pos, visible=None):
    props = dict(transform=xf(*pos))
    if visible is not None:
        props["visible"] = visible
    node(name, f"instance:{model}", parent, **props)


s = (0.9, 0.164, 0.368)
board = interactable("MixingBoard", "board", "Read a station ID",
                     place("MixingBoard", (0, on_desk(s[1]), -0.75), s), s, "metal", model="m_board",
                     model_offset=-s[1] / 2)

# The meter sits on a low sheet-metal riser at the back right of the desk, high enough
# to read over the phone from the chair, tipped back a little toward the operator.
RISE = 0.2                       # desk top to the underside of the meter
MX, MZ = 0.545, -1.05
riser = place("MeterRiser", (MX, on_desk(RISE), MZ), (0.53, RISE, 0.1))
node("MeterRiser", "Node3D", "Desk", transform=xf(*riser))
for nm, size, pos in [("Top", (0.53, 0.012, 0.1), (0, RISE / 2 - 0.006, 0)),
                      ("LegL", (0.012, RISE - 0.012, 0.1), (-0.259, -0.006, 0)),
                      ("LegR", (0.012, RISE - 0.012, 0.1), (0.259, -0.006, 0)),
                      ("Brace", (0.506, 0.05, 0.008), (0, -RISE / 2 + 0.04, -0.046)),
                      ("Lip", (0.506, 0.03, 0.008), (0, RISE / 2 - 0.02, 0.046))]:
    node(nm, "MeshInstance3D", "Desk/MeterRiser", transform=xf(*pos), mesh=box_mesh(size, "metal"))
s = (0.502, 0.203, 0.08)
meter = place("DeadAirMeter", (MX, DESK_Y + RISE + s[1] / 2, MZ), s, "riser")
_c, _s = 0.996, -0.087   # tipped back 5 degrees so the face looks up at the chair
node("DeadAirMeter", "Node3D", "Desk", transform=xf(*meter, basis=f"1,0,0, 0,{_c},{_s}, 0,{-_s},{_c}"))
model_at("Model", "m_meter", "Desk/DeadAirMeter", (0, -s[1] / 2, 0))
# The bar fills the model's recessed window; broadcast.gd scales it from the left edge.
node("Bar", "MeshInstance3D", "Desk/DeadAirMeter", transform=xf(-0.03, 0.0005, 0.0245),
     mesh=box_mesh((0.372, 0.034, 0.002), "green"))

# The call director: five line keys. phone_system.gd lights each key by swapping the
# material on the model's DA_line1..DA_line5 surfaces, so the light is the key itself.
s = (0.162, 0.244, 0.188)
phone = interactable("Phone", "phone", "Answer the phones",
                     place("Phone", (0.56, on_desk(s[1]), -0.72), s), s, "beige", model="m_lines",
                     model_offset=-s[1] / 2)
node("Ringer", "AudioStreamPlayer3D", phone, stream='ExtResource("7_ring")',
     bus='&"SFX"', unit_size=2.5, max_db=0.0)

s = (0.2, 0.3, 0.272)
carts = interactable("CartMachine", "carts", "Play an ad",
                     place("CartMachine", (-0.72, on_desk(s[1]), -1.03), s), s, "metal", model="m_carts",
                     model_offset=-s[1] / 2)

# The reel-to-reel now sits on the desk, back right, like the moodboard.
s = (0.45, 0.406, 0.327)
deck = interactable("TapeDeck", "tape_deck", "Use the tape deck",
                    place("TapeDeck", (1.04, on_desk(s[1]), -1.02), s), s, "metal", model="m_deck",
                    model_offset=-s[1] / 2)
node("Rewind", "AudioStreamPlayer3D", deck, stream='ExtResource("20_rewind")', bus='&"SFX"', unit_size=2.0)

# Binder: closed on nights 1-4, lying open on night 5. The clickable box covers the
# open binder's footprint, so both versions sit inside one registered area.
s = (0.604, 0.04, 0.38)
binder = interactable("Binder", "binder", "Read the station rules",
                      place("Binder", (-0.84, on_desk(s[1]), -0.5), s), s, None)
model_at("Closed", "m_binder", binder, (0.15, -s[1] / 2, 0))
model_at("Open", "m_binder_open", binder, (0, -s[1] / 2, 0), visible="false")

s = (0.23, 0.022, 0.31)
logbook = interactable("Logbook", "logbook", "Open the call log",
                       place("Logbook", (0.59, on_desk(s[1]), -0.455), s), s, None)
model_at("Notepad", "m_notepad", logbook, (0, -s[1] / 2, 0))
model_at("Log", "m_log", logbook, (0, -s[1] / 2, 0), visible="false")

# ----- shelves (the shelf tops are at y 0.79) -----
s = (0.36, 0.347, 0.36)
interactable("Records", "records", "Pick a record",
             place("Records", (1.6, 0.79 + s[1] / 2, -1.3), s, "shelf"), s, "crate", model="m_crate",
             model_offset=-s[1] / 2)

s = (0.5, 0.226, 0.321)
dial = interactable("Tuner", "dial", "Tune the dial",
                    place("Tuner", (-1.6, 0.79 + s[1] / 2, -1.3), s, "shelf"), s, "metal", model="m_tuner",
                    model_offset=-s[1] / 2)

# ----- props (not interactive) -----
node("Props", "Node3D", ".")
DESK = 0.77
node("DeskModel", "instance:m_desk", "Props", transform=xf(0, 0, -0.75))
c = place("Mug", (0.82, on_desk(0.1), -0.45), (0.125, 0.1, 0.084))
model_at("Mug", "m_mug", "Props", (c[0], DESK, c[2]))
model_at("MugDead", "m_mug_dead", "Props", (c[0], DESK, c[2]), visible="false")
c = place("DonutBox", (1.08, on_desk(0.222), -0.61), (0.25, 0.222, 0.209))
model_at("DonutBox", "m_donut", "Props", (c[0], DESK, c[2]))
c = place("CoffeeJar", (-0.86, on_desk(0.144), -0.84), (0.096, 0.144, 0.098))
model_at("CoffeeJar", "m_jar", "Props", (c[0], DESK, c[2]))
c = place("Ashtray", (1.0, on_desk(0.034), -0.42), (0.136, 0.034, 0.136))
model_at("Ashtray", "m_ashtray", "Props", (c[0], DESK, c[2]), visible="false")

# Everyday clutter: carts waiting to go back in the rack, the night's program log
# with a pencil, and the message pad and sticky notes.
c = place("CartStack", (-0.5, on_desk(0.09), -1.02), (0.118, 0.09, 0.146))
model_at("CartStack", "m_cartstack", "Props", (c[0], DESK, c[2]))
c = place("Papers", (-0.25, on_desk(0.011), -0.425), (0.305, 0.011, 0.24))
node("Papers", "instance:m_papers", "Props", transform=xf(c[0], DESK, c[2], rot_y(90)))
c = place("Notes", (0.3, on_desk(0.013), -0.43), (0.199, 0.013, 0.189))
model_at("Notes", "m_notes", "Props", (c[0], DESK, c[2]))

# Mic on a broadcast boom clamped behind the board: the clamp sits at (-0.55, -1.13)
# and the ball mic hangs over the board at about (0.16, 1.07, -0.6).
place("MicClamp", (-0.55, on_desk(0.03), -1.13), (0.07, 0.03, 0.07))
place("MicPole", (-0.55, 0.9, -1.13), (0.03, 0.18, 0.03), "mounted")        # 0.81 .. 0.99
place("MicArm", (-0.18, 1.135, -0.85), (0.78, 0.27, 0.6), "mounted")       # arm, drop rod and mic
model_at("MicBoom", "m_micboom", "Props", (-0.55 + 0.3675, DESK + 0.015, -1.13 + 0.268))

# Desk lamp in the back-left corner; its shade surface (DA_lampshade) takes the shop colours.
c = place("Lamp", (-1.1, on_desk(0.464), -0.98), (0.189, 0.464, 0.359))
model_at("Lamp", "m_lamp", "Props", (c[0], DESK, c[2]))


# ----- weather wire: a floor-standing teleprinter cabinet left of the desk -----
s = (0.5, 0.933, 0.432)
wire = interactable("WireMachine", "wire", "Check the weather wire",
                    place("WireMachine", (-1.6, s[1] / 2, -0.6), s, "floor"), s, "metal", model="m_wire",
                    model_offset=-s[1] / 2)
# Sits just in front of the model's amber lens; weather_wire.gd lights it.
node("Lamp", "MeshInstance3D", wire, transform=xf(0.19, 0.3435, 0.152, ROT_X_POS90),
     mesh=cyl_mesh("wirelamp", 0.0135, 0.004, "beige"))
node("Teletype", "AudioStreamPlayer3D", wire, stream='ExtResource("21_teletype")',
     bus='&"SFX"', unit_size=2.5)

# ----- decor bought from the supply catalog (hidden until owned) -----
node("Decor", "Node3D", "Desk")
c = place("Plant", (1.2, on_desk(0.186), -0.4), (0.196, 0.186, 0.2))
node("Plant", "Node3D", "Desk/Decor", visible="false")
model_at("Model", "m_plant", "Desk/Decor/Plant", (c[0], DESK, c[2]))
c = place("LavaLamp", (-0.94, on_desk(0.3), -1.05), (0.1, 0.3, 0.1))
node("LavaLamp", "Node3D", "Desk/Decor", visible="false")
# booth.gd makes the glass see-through and the wax (DA_lava_wax) glow.
model_at("Model", "m_lava", "Desk/Decor/LavaLamp", (c[0], DESK, c[2]))
node("Glow", "OmniLight3D", "Desk/Decor/LavaLamp", transform=xf(c[0], c[1] + 0.05, c[2]),
     light_color=col(1, 0.45, 0.1), light_energy=0.6, omni_range=1.0)
c = place("Poster", (1.99, 1.6, -0.4), (0.01, 0.6, 0.45), "wall")
node("Poster", "Node3D", "Desk/Decor", visible="false")
node("Sheet", "MeshInstance3D", "Desk/Decor/Poster", transform=xf(*c),
     mesh=box_mesh((0.01, 0.6, 0.45), "poster"))
node("Text", "Label3D", "Desk/Decor/Poster",
     transform=xf(1.98, 1.62, -0.4, "0, 0, 1, 0, 1, 0, -1, 0, 0"),
     pixel_size=0.0018, text='"THE COLDWATER\nRAMBLERS\n\nLive at the\nCounty Fair"',
     font_size=48, outline_size=0, modulate=col(0.15, 0.08, 0.05))

# ----- window frame and glass -----
node("Window", "Node3D", ".")
for name, pos, size in (("FrameTop", (0, 2.08, -2.03), (2.32, 0.06, 0.16)),
                        ("Sill", (0, 0.825, -1.98), (2.4, 0.05, 0.26)),
                        ("FrameL", (-1.13, 1.45, -2.03), (0.06, 1.26, 0.16)),
                        ("FrameR", (1.13, 1.45, -2.03), (0.06, 1.26, 0.16)),
                        ("Mullion", (0, 1.45, -2.05), (0.04, 1.2, 0.04))):
    node(name, "MeshInstance3D", "Window", transform=xf(*pos), mesh=box_mesh(size, "frame"))
node("Glass", "MeshInstance3D", "Window", transform=xf(0, 1.45, -2.06),
     mesh=box_mesh((2.2, 1.2, 0.01), "glass"))

# ----- venetian blinds (night 4: "hang up and close the blinds") -----
# Each slat hangs from its own pivot; blinds.gd tilts them shut or open. A couple of
# slats are bent out of line, like someone has peeked through them for years.
BLZ = -1.91
node("Blinds", "Node3D", ".", script='ExtResource("13_blinds")')
node("HeadRail", "MeshInstance3D", "Blinds", transform=xf(0, 2.035, BLZ), mesh=box_mesh((2.24, 0.045, 0.055), "blind"))
node("HeadRailLip", "MeshInstance3D", "Blinds", transform=xf(0, 2.02, BLZ + 0.029), mesh=box_mesh((2.24, 0.022, 0.004), "frame"))
node("BottomRail", "MeshInstance3D", "Blinds", transform=xf(0, 0.885, BLZ), mesh=box_mesh((2.2, 0.018, 0.05), "blind"))
node("Slats", "Node3D", "Blinds")
SLAT_TOP, SLAT_GAP, SLATS = 1.985, 0.042, 26
for i in range(SLATS):
    y = round(SLAT_TOP - i * SLAT_GAP, 4)
    node(f"S{i:02d}", "Node3D", "Blinds/Slats", transform=xf(0, y, BLZ))
    # Every few slats is a shade more stained, the way real ones age unevenly.
    stain = "blind_old" if i in (3, 4, 11, 17, 18, 23) else "blind"
    node("Mesh", "MeshInstance3D", f"Blinds/Slats/S{i:02d}", mesh=box_mesh((2.18, 0.0025, 0.048), stain))
for x in (-0.75, 0.75):          # ladder cords, front and back of the slats
    for dz in (-0.026, 0.026):
        node(f"Ladder{'L' if x < 0 else 'R'}{'B' if dz < 0 else 'F'}", "MeshInstance3D", "Blinds",
             transform=xf(x, 1.46, BLZ + dz), mesh=box_mesh((0.003, 1.15, 0.003), "cord"))
node("Wand", "MeshInstance3D", "Blinds", transform=xf(1.02, 1.71, BLZ + 0.035),
     mesh=box_mesh((0.009, 0.62, 0.009), "wand"))
node("LiftCord", "MeshInstance3D", "Blinds", transform=xf(0.94, 1.5, BLZ + 0.03),
     mesh=box_mesh((0.003, 1.05, 0.003), "cord"))
node("Tassel", "MeshInstance3D", "Blinds", transform=xf(0.94, 0.965, BLZ + 0.03),
     mesh=box_mesh((0.012, 0.04, 0.012), "frame"))
interactable("Pull", "blinds", "The blinds", (0, 1.44, BLZ), (2.2, 1.16, 0.06), None, parent="Blinds")


# ----- wall dressing (the "alive" moodboard: posters, banner, photo, cards, foam) -----
node("Walls", "Node3D", ".")
WALL_BASIS = {"back": I, "left": "0, 0, -1, 0, 1, 0, 1, 0, 0", "right": "0, 0, 1, 0, 1, 0, -1, 0, 0"}


def wall_item(name, wall, u, y, w, h, material, text=None, ink=(0.15, 0.1, 0.06),
              font=40, px=0.0016, depth=0.01, inner=None, image=None, glow=0.0,
              group="Walls", register=True, tilt=0.0):
    """A flat thing hung on a wall. u = position along the wall (x for the back
    wall, z for the side walls). Faces into the room. `image` puts a generated
    poster texture on a quad over the front face. Items that swap in on other
    nights share a spot with their day version, so only one of them registers."""
    off = 2.0 - depth / 2
    pos = {"back": (u, y, -off), "left": (-off, y, u), "right": (off, y, u)}[wall]
    world = (w, h, depth) if wall == "back" else (depth, h, w)
    if register:
        place(name, pos, world, "wall")
    basis = WALL_BASIS[wall]
    node(name, "Node3D", group, transform=xf(*pos, basis))
    path = f"{group}/{name}"
    node("Mesh", "MeshInstance3D", path, mesh=box_mesh((w, h, depth), material))
    z = depth / 2 + 0.002
    if image:
        key = image.replace(".png", "")
        node("Face", "MeshInstance3D", path, transform=xf(0, 0, z, rot_z(tilt)),
             mesh=sub("QuadMesh", f"q_{key}_{name}", size=f"Vector2({w}, {h})",
                      material=poster_mat(f"pm_{key}_{name}", image, glow)))
        z += 0.002
    if inner:
        node("Inner", "MeshInstance3D", path, transform=xf(0, 0.02, z),
             mesh=box_mesh((w - 0.07, h - 0.1, 0.002), inner))
        z += 0.003
    if text:
        ty = -h / 2 + 0.04 if inner else 0
        node("Text", "Label3D", path, transform=xf(0, ty, z), text=f'"{text}"',
             font_size=font, pixel_size=px, outline_size=0, modulate=col(*ink),
             horizontal_alignment=1)


def rot_z(deg):
    c, s_ = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return f"{c}, {s_}, 0, {-s_}, {c}, 0, 0, 0, 1"


node("Alive", "Node3D", "Walls")     # nights 1-4 (alive / slipping moodboards)
node("Dead", "Node3D", "Walls", visible="false")   # night 5

# Above the window: the lit ON AIR box.
wall_item("OnAirSign", "back", 0, 2.32, 0.6, 0.2, "frame", depth=0.08, image="sign_on_air.png", glow=2.2)
# Left wall: station banner, team photo and listener notes pinned up.
wall_item("Banner", "left", -1.0, 2.12, 1.3, 0.3, "banner", image="poster_banner.png")
wall_item("TeamPhoto", "left", -0.25, 1.62, 0.52, 0.4, "frame", depth=0.02, image="poster_team_photo.png")
for i, (u, y, img, t) in enumerate(((0.15, 1.3, "poster_note_marge.png", -3), (0.27, 1.55, "poster_note_thanks.png", 4),
                                     (0.38, 1.36, "poster_note_best.png", -2))):
    wall_item(f"Card{i + 1}", "left", u, y, 0.2, 0.15, "card", depth=0.004, image=img, tilt=t)
# Back wall, left of the window: a print and a note while the town is alive...
wall_item("PrintLeft", "back", -1.55, 1.78, 0.3, 0.36, "frame", depth=0.02, image="poster_landscape_1.png", group="Walls/Alive")
wall_item("NoteBack", "back", -1.55, 1.32, 0.22, 0.17, "card", depth=0.004, image="poster_note_best.png", group="Walls/Alive", tilt=3)
# ...and the fair poster and the mine's tin sign on night 5 (same spot, not registered twice).
wall_item("FairPoster", "back", -1.55, 1.72, 0.42, 0.58, "mustard", image="poster_county_fair.png", group="Walls/Dead", register=False)
wall_item("MiningSign", "back", -1.55, 1.25, 0.44, 0.2, "frame", image="poster_mining_sign.png", group="Walls/Dead", register=False)
# Back wall, right of the window: a small print and the October calendar.
wall_item("PrintRight", "back", 1.33, 1.82, 0.25, 0.3, "frame", depth=0.02, image="poster_landscape_2.png")
wall_item("Calendar", "back", 1.72, 1.7, 0.34, 0.44, "card", depth=0.004, image="poster_calendar.png")
for row, y in enumerate((1.55, 1.86)):
    for c, u in enumerate((-1.68, -1.37, -1.06)):
        wall_item(f"Foam{row}{c}", "right", u, y, 0.28, 0.28, "foam", depth=0.05)

node("CeilingFixture", "MeshInstance3D", ".", transform=xf(0, 2.57, -0.6),
     mesh=box_mesh((1.2, 0.06, 0.3), "metal"))

check_layout()

# ---------- lights inside ----------
ROT_DOWN = "1, 0, 0, 0, 0, -1, 0, 1, 0"   # -90 deg about X: a spotlight's -Z now points down
# The desk lamp throws a warm pool onto the left of the desk (the moodboard's key light).
node("DeskLamp", "SpotLight3D", ".", transform=xf(-1.1, 1.12, -0.93, ROT_DOWN),
     light_color=col(1, 0.68, 0.36), light_energy=9.0, spot_range=2.6, spot_angle=62.0,
     spot_attenuation=0.8, shadow_enabled="true", light_volumetric_fog_energy=0.6)
node("LampBulbGlow", "OmniLight3D", ".", transform=xf(-1.1, 1.16, -0.93),
     light_color=col(1, 0.7, 0.4), light_energy=0.5, omni_range=1.2)
# Soft warm fill so the room is never pitch black (the light bouncing around a small booth).
node("RoomFill", "OmniLight3D", ".", transform=xf(0.5, 1.25, -0.15),
     light_color=col(1, 0.76, 0.5), light_energy=0.55, omni_range=3.6)
# A dim warm glow on the right shelf so that side of the room isn't a black hole.
node("ShelfGlow", "OmniLight3D", ".", transform=xf(1.5, 1.35, -1.1),
     light_color=col(1, 0.6, 0.3), light_energy=0.5, omni_range=1.8)
node("OnAirGlow", "OmniLight3D", ".", transform=xf(0, 2.25, -1.8),
     light_color=col(1, 0.15, 0.1), light_energy=0.8, omni_range=1.8)
# The mixing board's VU meters cast a faint amber glow up at the player.
node("BoardGlow", "OmniLight3D", ".", transform=xf(0, 0.95, -0.7),
     light_color=col(1, 0.65, 0.25), light_energy=0.4, omni_range=1.0)

# ---------- outside ----------
node("Outside", "Node3D", ".")
node("Lot", "MeshInstance3D", "Outside", transform=xf(0, -0.02, -60),
     mesh=sub("PlaneMesh", "lot", size="Vector2(200, 120)", material=M["gravel"]))
# Mist hangs over the lot: a fog volume much denser than the haze inside.
node("LotMist", "FogVolume", "Outside", transform=xf(0, 1.5, -30),
     size=v3(70, 4, 56), material=sub("FogMaterial", "mist", density=0.025,
                                      albedo=col(0.75, 0.77, 0.85)))

# Sodium streetlight: a downward cone that shows up in the mist.
node("Streetlight", "Node3D", "Outside")
# model origin is its bounding-box centre: the pole stands 0.34 m right of it
model_at("Model", "m_streetlight", "Outside/Streetlight", (3 - 0.34, 0, -8))
# Someone in the lot: only there while a caller is describing the booth (booth.gd).
node("Figure", "Sprite3D", "Outside", transform=xf(2.2, 0.93, -7.4), visible="false",
     texture='ExtResource("14_figure")', pixel_size=0.0024, billboard=2, shaded="false",
     modulate=col(0.03, 0.025, 0.025), alpha_cut=0)
node("StreetLamp", "SpotLight3D", "Outside", transform=xf(2.5, 4.35, -8, ROT_DOWN),
     light_color=col(1, 0.55, 0.2), light_energy=45.0, spot_range=12.0, spot_angle=55.0,
     shadow_enabled="true", light_volumetric_fog_energy=2.5)

# Pickup parked under the light: cab, bed and wheels.
node("Pickup", "Node3D", "Outside", transform=xf(-1.6, 0, -9.0))
model_at("Alive", "m_pickup", "Outside/Pickup", (0, 0, 0))
model_at("Dead", "m_pickup_dead", "Outside/Pickup", (0, 0, 0), visible="false")

# The house across the lot, porch light on, TV flickering behind the curtains.
node("House", "Node3D", "Outside", transform=xf(-4, 0, -26))
model_at("Alive", "m_house", "Outside/House", (0, 0, 0.744))
model_at("Dead", "m_house_dead", "Outside/House", (0, -0.131, 0.744), visible="false")
node("PorchLight", "OmniLight3D", "Outside/House", transform=xf(1.2, 2.3, 3.2),
     light_color=col(1, 0.72, 0.4), light_energy=6.0, omni_range=6.0, light_volumetric_fog_energy=1.5)
node("TVGlow", "OmniLight3D", "Outside/House", transform=xf(-1.6, 1.4, 2.0),
     light_color=col(0.5, 0.65, 1.0), light_energy=1.2, omni_range=3.0)

# Utility pole with the station's main breaker, a short walk from the booth door.
POLE = (6.2, 0, -1.4)
node("BreakerPost", "Node3D", "Outside", transform=xf(*POLE, rot_y(-90)))
model_at("Model", "m_breaker_post", "Outside/BreakerPost", (0, 0, -0.04))
interactable("Breaker", "breaker", "Main breaker", (POLE[0] - 0.12, 1.23, POLE[2] + 0.03), (0.2, 0.56, 0.42), None, parent="Outside")
node("LeverPivot", "Node3D", "Outside", transform=xf(POLE[0] - 0.115, 1.24, POLE[2] + 0.18, rot_y(-90)))
model_at("Lever", "m_breaker_lever", "Outside/LeverPivot", (0, 0, 0))
node("SideLot", "MeshInstance3D", "Outside", transform=xf(8, -0.02, 2),
     mesh=sub("PlaneMesh", "sidelot", size="Vector2(16, 12)", material=M["gravel"]))
node("SideMist", "FogVolume", "Outside", transform=xf(8, 1.5, -1),
     size=v3(14, 4, 12), material=sub("FogMaterial", "sidemist", density=0.03, albedo=col(0.75, 0.77, 0.85)))
# Ground you can walk on, and invisible walls that keep you near the station.
node("WalkArea", "StaticBody3D", "Outside")
for i, (pos, size) in enumerate((((8, -0.15, -2), (16, 0.3, 16)), ((15.5, 1.5, -2), (0.4, 3, 16)),
                                 ((8, 1.5, 6.0), (16, 3, 0.4)), ((8, 1.5, -10.0), (16, 3, 0.4)),
                                 ((0.2, 1.5, 3.95), (0.4, 3, 4.1)), ((0.2, 1.5, -6.2), (0.4, 3, 7.6)))):
    node(f"Bound{i}", "CollisionShape3D", "Outside/WalkArea", transform=xf(*pos), shape=box_shape(size))

# Hills on the horizon, with the town's lights at their feet and the mine headframe on top.
node("Hills", "Node3D", "Outside")
for i, (x, z, w, h) in enumerate(((-40, -95, 70, 22), (10, -110, 90, 30), (55, -95, 60, 18))):
    node(f"Hill{i + 1}", "MeshInstance3D", "Outside/Hills", transform=xf(x, h / 2 - 1, z),
         mesh=sub("PrismMesh", f"hill{i}", size=v3(w, h, 30), material=M["hill"]))
townlight = box_mesh((0.5, 0.35, 0.1), "townlight")
for i, x in enumerate((-30, -26, -24.5, -19, -15, -12.5, -6, -3, 4, 9, 13.5, 18, 26, 31)):
    y = 0.8 + (i % 3) * 0.9
    node(f"TownLight{i + 1}", "MeshInstance3D", "Outside/Hills", transform=xf(x, y, -78 - (i % 4) * 2), mesh=townlight)
node("Headframe", "Node3D", "Outside/Hills", transform=xf(-18, 10, -92))
model_at("Model", "m_headframe", "Outside/Hills/Headframe", (2.404, -0.065, 0))

# Transmitter tower with its red beacon.
node("Tower", "Node3D", "Outside", transform=xf(9, -0.2, -38))
model_at("Model", "m_tower", "Outside/Tower", (0, 0, 0))
node("TowerBeacon", "OmniLight3D", "Outside", transform=xf(9, 20.1, -38),
     light_color=col(1, 0.1, 0.1), light_energy=4.0, omni_range=8.0)

# ---------- player ----------
node("Player", "Node3D", ".", transform=xf(0, 1.2, 0.35))
node("Camera", "Camera3D", "Player", transform=xf(0, 0, 0, ROT_X_DOWN12),
     script='ExtResource("3_camera")', fov=70.0)

# ---------- HUD ----------
node("HUD", "CanvasLayer", ".")
node("Prompt", "Label", "HUD",
     anchors_preset=7, anchor_left=0.5, anchor_top=1.0, anchor_right=0.5,
     anchor_bottom=1.0, offset_left=-300.0, offset_top=-80.0,
     offset_right=300.0, offset_bottom=-40.0, grow_horizontal=2,
     grow_vertical=0, horizontal_alignment=1,
     **{"theme_override_font_sizes/font_size": 22,
        "theme_override_colors/font_color": col(1, 0.9, 0.7)})
node("Log", "Label", "HUD", offset_left=16.0, offset_top=12.0,
     offset_right=500.0, offset_bottom=40.0,
     **{"theme_override_colors/font_color": col(0.8, 0.8, 0.8, 0.8)})


# ---------- phone system ----------
node("PhoneSystem", "Node", ".",
     node_paths=["dialogue", "ringer", "handset", "panel_model"],
     script='ExtResource("5_phone")',
     dialogue='NodePath("../HUD/DialogueBox")',
     ringer='NodePath("../Desk/Phone/Ringer")',
     handset='NodePath("Handset")',
     panel_model='NodePath("../Desk/Phone/Model")')
node("Handset", "AudioStreamPlayer", "PhoneSystem", stream='ExtResource("9_handset")', bus='&"SFX"')

box_style = sub("StyleBoxFlat", "box_style", bg_color=col(0.02, 0.02, 0.03, 0.9),
                border_width_left=2, border_width_top=2, border_width_right=2,
                border_width_bottom=2, border_color=col(0.9, 0.88, 0.82, 1))

# Dialogue box (bottom-wide)
node("DialogueBox", "PanelContainer", "HUD", script='ExtResource("4_dialogue")',
     anchors_preset=12, anchor_top=1.0, anchor_right=1.0, anchor_bottom=1.0,
     offset_left=160.0, offset_top=-210.0, offset_right=-160.0, offset_bottom=-90.0,
     grow_horizontal=2, grow_vertical=0,
     **{"theme_override_styles/panel": box_style})
node("Margin", "MarginContainer", "HUD/DialogueBox",
     **{"theme_override_constants/margin_left": 20, "theme_override_constants/margin_top": 14,
        "theme_override_constants/margin_right": 20, "theme_override_constants/margin_bottom": 10})
node("VBox", "VBoxContainer", "HUD/DialogueBox/Margin")
node("Name", "Label", "HUD/DialogueBox/Margin/VBox",
     **{"theme_override_font_sizes/font_size": 18})
node("Text", "Label", "HUD/DialogueBox/Margin/VBox", size_flags_vertical=3,
     autowrap_mode=3, **{"theme_override_font_sizes/font_size": 24})
node("Hint", "Label", "HUD/DialogueBox/Margin/VBox", text='"v"', horizontal_alignment=2,
     modulate=col(1, 1, 1, 0.5), **{"theme_override_font_sizes/font_size": 14})
node("BlipPhone", "AudioStreamPlayer", "HUD/DialogueBox", stream='ExtResource("8_blip")',
     bus='&"Phone"', volume_db=-6.0)
node("BlipRoom", "AudioStreamPlayer", "HUD/DialogueBox", stream='ExtResource("8_blip")',
     bus='&"SFX"', volume_db=-10.0)

# Phone panel (centered)
node("PhonePanel", "PanelContainer", "HUD", node_paths=["phone"],
     script='ExtResource("6_panel")', phone='NodePath("../../PhoneSystem")',
     anchors_preset=8, anchor_left=0.5, anchor_top=0.5, anchor_right=0.5, anchor_bottom=0.5,
     offset_left=-340.0, offset_top=-175.0, offset_right=340.0, offset_bottom=175.0,
     grow_horizontal=2, grow_vertical=2,
     **{"theme_override_styles/panel": box_style})
node("Margin", "MarginContainer", "HUD/PhonePanel",
     **{"theme_override_constants/margin_left": 20, "theme_override_constants/margin_top": 16,
        "theme_override_constants/margin_right": 20, "theme_override_constants/margin_bottom": 16})
node("VBox", "VBoxContainer", "HUD/PhonePanel/Margin",
     **{"theme_override_constants/separation": 12})
node("Title", "Label", "HUD/PhonePanel/Margin/VBox", text='"KVLT 1340  -  PHONE LINES"',
     **{"theme_override_font_sizes/font_size": 20})
node("Lines", "VBoxContainer", "HUD/PhonePanel/Margin/VBox",
     **{"theme_override_constants/separation": 8})
node("Close", "Button", "HUD/PhonePanel/Margin/VBox", text='"Close (Esc)"', size_flags_horizontal=8)


# ---------- milestone 4: broadcast + panels ----------
node("Broadcast", "Node", ".", node_paths=["phone", "dialogue", "music", "meter_bar"],
     script='ExtResource("11_broadcast")',
     phone='NodePath("../PhoneSystem")', dialogue='NodePath("../HUD/DialogueBox")',
     music='NodePath("Music")', meter_bar='NodePath("../Desk/DeadAirMeter/Bar")')
node("Music", "AudioStreamPlayer", "Broadcast", stream='ExtResource("15_music")', bus='&"Music"')

node("Money", "Label", "HUD",
     anchors_preset=1, anchor_left=1.0, anchor_right=1.0,
     offset_left=-220.0, offset_top=74.0, offset_right=-16.0, offset_bottom=100.0,
     grow_horizontal=0, horizontal_alignment=2,
     **{"theme_override_font_sizes/font_size": 18,
        "theme_override_colors/font_color": col(0.55, 0.85, 0.45)})
node("NowPlaying", "Label", "HUD",
     anchors_preset=1, anchor_left=1.0, anchor_right=1.0,
     offset_left=-520.0, offset_top=48.0, offset_right=-16.0, offset_bottom=74.0,
     grow_horizontal=0, horizontal_alignment=2,
     **{"theme_override_font_sizes/font_size": 16})


def centered_panel(name, script, w=340, h=210, style=True, **extra_props):
    props = dict(script=f'ExtResource("{script}")',
                 anchors_preset=8, anchor_left=0.5, anchor_top=0.5, anchor_right=0.5,
                 anchor_bottom=0.5, offset_left=float(-w), offset_top=float(-h),
                 offset_right=float(w), offset_bottom=float(h),
                 grow_horizontal=2, grow_vertical=2)
    if style:
        props["theme_override_styles/panel"] = box_style
    extra_props.pop("node_paths", None)
    paths = [k for k, v in extra_props.items() if str(v).startswith("NodePath(")]
    props.update(extra_props)
    node(name, "PanelContainer", "HUD", node_paths=paths or None, **props)


centered_panel("RecordPanel", "12_picker", title='"RECORD CRATE"')
centered_panel("CartPanel", "12_picker", h=150, title='"AD CARTRIDGES"')
centered_panel("BinderPanel", "13_binder", w=300, h=230, style=False)
centered_panel("LogbookPanel", "14_logbook", w=360, h=260, style=False)


# ---------- milestone 5: dial, tapes, wire ----------
node("Tapes", "Node", ".", node_paths=["phone", "dialogue", "director", "rewind_sound"],
     script='ExtResource("17_tapes")', phone='NodePath("../PhoneSystem")',
     dialogue='NodePath("../HUD/DialogueBox")', director='NodePath("../NightDirector")',
     rewind_sound='NodePath("../Desk/TapeDeck/Rewind")')
node("Wire", "Node", ".", node_paths=["director", "broadcast", "teletype", "lamp"],
     script='ExtResource("18_wire")', director='NodePath("../NightDirector")',
     broadcast='NodePath("../Broadcast")', teletype='NodePath("../Desk/WireMachine/Teletype")',
     lamp='NodePath("../Desk/WireMachine/Lamp")')
centered_panel("DialPanel", "16_dial", w=360, h=170, node_paths=None,
               director='NodePath("../../NightDirector")')
centered_panel("TapePanel", "12_picker", h=180, title='"TAPE DECK  -  TONIGHT\'S CALLS"')
centered_panel("WirePanel", "19_wirepanel", w=330, h=250, style=False,
               wire='NodePath("../../Wire")')

# ---------- night director + HUD additions ----------
node("NightDirector", "Node", ".", node_paths=["phone"],
     script='ExtResource("10_director")', phone='NodePath("../PhoneSystem")')
node("Clock", "Label", "HUD",
     anchors_preset=1, anchor_left=1.0, anchor_right=1.0,
     offset_left=-220.0, offset_top=12.0, offset_right=-16.0, offset_bottom=48.0,
     grow_horizontal=0, horizontal_alignment=2, text='"12:00 AM"',
     **{"theme_override_font_sizes/font_size": 26,
        "theme_override_colors/font_color": col(1, 0.25, 0.2)})
node("Thought", "Label", "HUD",
     anchors_preset=5, anchor_left=0.5, anchor_right=0.5,
     offset_left=-400.0, offset_top=70.0, offset_right=400.0, offset_bottom=110.0,
     grow_horizontal=2, horizontal_alignment=1, autowrap_mode=3,
     **{"theme_override_font_sizes/font_size": 20,
        "theme_override_colors/font_color": col(0.85, 0.82, 0.75)})
node("ShiftOverlay", "ColorRect", "HUD", anchors_preset=15, anchor_right=1.0,
     anchor_bottom=1.0, grow_horizontal=2, grow_vertical=2, mouse_filter=2,
     color=col(0, 0, 0, 1))
node("Text", "Label", "HUD/ShiftOverlay", anchors_preset=15, anchor_right=1.0,
     anchor_bottom=1.0, grow_horizontal=2, grow_vertical=2, mouse_filter=2,
     horizontal_alignment=1, vertical_alignment=1,
     **{"theme_override_font_sizes/font_size": 30,
        "theme_override_colors/font_color": col(0.9, 0.88, 0.82)})

centered_panel("ShopPanel", "22_shop", w=380, h=300, style=False)

# ---------- film post-process (drawn over the 3D, under the HUD) ----------
node("Post", "CanvasLayer", ".", layer=0)
node("Film", "ColorRect", "Post", anchors_preset=15, anchor_right=1.0, anchor_bottom=1.0,
     grow_horizontal=2, grow_vertical=2, mouse_filter=2,
     material=sub("ShaderMaterial", "film", shader='ExtResource("23_film")'))

header = """[gd_scene format=3]

[ext_resource type="Script" path="res://scripts/booth.gd" id="1_booth"]
[ext_resource type="Script" path="res://scripts/interactable.gd" id="2_interactable"]
[ext_resource type="Script" path="res://scripts/seated_camera.gd" id="3_camera"]
[ext_resource type="Script" path="res://scripts/dialogue_box.gd" id="4_dialogue"]
[ext_resource type="Script" path="res://scripts/phone_system.gd" id="5_phone"]
[ext_resource type="Script" path="res://scripts/phone_panel.gd" id="6_panel"]
[ext_resource type="AudioStream" path="res://audio/sfx/phone_ring.wav" id="7_ring"]
[ext_resource type="AudioStream" path="res://audio/sfx/blip.wav" id="8_blip"]
[ext_resource type="AudioStream" path="res://audio/sfx/handset.wav" id="9_handset"]
[ext_resource type="Script" path="res://scripts/night_director.gd" id="10_director"]
[ext_resource type="Script" path="res://scripts/broadcast.gd" id="11_broadcast"]
[ext_resource type="Script" path="res://scripts/picker_panel.gd" id="12_picker"]
[ext_resource type="Script" path="res://scripts/binder_panel.gd" id="13_binder"]
[ext_resource type="Script" path="res://scripts/logbook_panel.gd" id="14_logbook"]
[ext_resource type="AudioStream" path="res://audio/songs/placeholder_loop.wav" id="15_music"]
[ext_resource type="Script" path="res://scripts/dial_panel.gd" id="16_dial"]
[ext_resource type="Script" path="res://scripts/tape_deck.gd" id="17_tapes"]
[ext_resource type="Script" path="res://scripts/weather_wire.gd" id="18_wire"]
[ext_resource type="Script" path="res://scripts/wire_panel.gd" id="19_wirepanel"]
[ext_resource type="AudioStream" path="res://audio/sfx/tape_rewind.wav" id="20_rewind"]
[ext_resource type="AudioStream" path="res://audio/sfx/teletype.wav" id="21_teletype"]
[ext_resource type="Script" path="res://scripts/shop_panel.gd" id="22_shop"]
[ext_resource type="Shader" path="res://shaders/film_post.gdshader" id="23_film"]
[ext_resource type="PackedScene" path="res://art/models/mixing_board.glb" id="m_board"]
[ext_resource type="PackedScene" path="res://art/models/tape_deck.glb" id="m_deck"]
[ext_resource type="PackedScene" path="res://art/models/tuner.glb" id="m_tuner"]
[ext_resource type="PackedScene" path="res://art/models/line_panel.glb" id="m_lines"]
[ext_resource type="PackedScene" path="res://art/models/cart_rack.glb" id="m_carts"]
[ext_resource type="PackedScene" path="res://art/models/mic_boom.glb" id="m_micboom"]
[ext_resource type="PackedScene" path="res://art/models/desk_lamp.glb" id="m_lamp"]
[ext_resource type="PackedScene" path="res://art/models/desk.glb" id="m_desk"]
[ext_resource type="PackedScene" path="res://art/models/dead_air_meter.glb" id="m_meter"]
[ext_resource type="Script" path="res://scripts/blinds.gd" id="13_blinds"]
[ext_resource type="Texture2D" path="res://art/textures/figure.png" id="14_figure"]
[ext_resource type="PackedScene" path="res://art/models/mug.glb" id="m_mug"]
[ext_resource type="PackedScene" path="res://art/models/mug_dead.glb" id="m_mug_dead"]
[ext_resource type="PackedScene" path="res://art/models/coffee_jar.glb" id="m_jar"]
[ext_resource type="PackedScene" path="res://art/models/ashtray.glb" id="m_ashtray"]
[ext_resource type="PackedScene" path="res://art/models/binder.glb" id="m_binder"]
[ext_resource type="PackedScene" path="res://art/models/binder_open.glb" id="m_binder_open"]
[ext_resource type="PackedScene" path="res://art/models/notepad.glb" id="m_notepad"]
[ext_resource type="PackedScene" path="res://art/models/broadcast_log.glb" id="m_log"]
[ext_resource type="PackedScene" path="res://art/models/donut_box.glb" id="m_donut"]
[ext_resource type="PackedScene" path="res://art/models/record_crate.glb" id="m_crate"]
[ext_resource type="PackedScene" path="res://art/models/wire_machine.glb" id="m_wire"]
[ext_resource type="PackedScene" path="res://art/models/plant.glb" id="m_plant"]
[ext_resource type="PackedScene" path="res://art/models/lava_lamp.glb" id="m_lava"]
[ext_resource type="PackedScene" path="res://art/models/clutter_carts.glb" id="m_cartstack"]
[ext_resource type="PackedScene" path="res://art/models/clutter_papers.glb" id="m_papers"]
[ext_resource type="PackedScene" path="res://art/models/clutter_notes.glb" id="m_notes"]
[ext_resource type="PackedScene" path="res://art/models/streetlight.glb" id="m_streetlight"]
[ext_resource type="PackedScene" path="res://art/models/pickup.glb" id="m_pickup"]
[ext_resource type="PackedScene" path="res://art/models/pickup_dead.glb" id="m_pickup_dead"]
[ext_resource type="PackedScene" path="res://art/models/house.glb" id="m_house"]
[ext_resource type="PackedScene" path="res://art/models/house_dead.glb" id="m_house_dead"]
[ext_resource type="PackedScene" path="res://art/models/headframe.glb" id="m_headframe"]
[ext_resource type="PackedScene" path="res://art/models/tower.glb" id="m_tower"]
[ext_resource type="PackedScene" path="res://art/models/breaker_post.glb" id="m_breaker_post"]
[ext_resource type="PackedScene" path="res://art/models/breaker_lever.glb" id="m_breaker_lever"]
[ext_resource type="PackedScene" path="res://art/models/transmitter.glb" id="m_transmitter"]
[ext_resource type="PackedScene" path="res://art/models/steel_shelf.glb" id="m_steel_shelf"]
[ext_resource type="PackedScene" path="res://art/models/tube_box.glb" id="m_tubebox"]
[ext_resource type="PackedScene" path="res://art/models/tube.glb" id="m_tube"]
"""

header += "".join(f'[ext_resource type="Texture2D" path="res://art/textures/{p}" id="{i}"]\n' for p, i in TEX.items())
out = header + "\n" + "\n\n".join(subs) + "\n\n" + "\n\n".join(nodes) + "\n"
open(OUT, "w").write(out)
print(len(subs), "subresources,", len(nodes), "nodes,", len(out), "bytes")
