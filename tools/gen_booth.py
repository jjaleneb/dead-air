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
    "concrete": tmat("m_concrete", (0.2, 0.2, 0.19), (0.31, 0.3, 0.28), noise_type=3, freq=0.012,
                     scale=(0.6, 0.6, 0.6), rough=0.95, bump=1.2, octaves=5),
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
    "asphalt": sub("StandardMaterial3D", "m_asphalt", albedo_texture=tex("asphalt_albedo.png"),
                   normal_enabled="true", normal_texture=tex("asphalt_normal.png"), normal_scale=0.8,
                   roughness=0.82, uv1_scale=v3(0.25, 0.25, 0.25), uv1_triplanar="true"),
    "road":    sub("StandardMaterial3D", "m_road", albedo_texture=tex("asphalt_albedo.png"),
                   albedo_color=col(0.72, 0.72, 0.74), normal_enabled="true", normal_texture=tex("asphalt_normal.png"),
                   roughness=0.78, uv1_scale=v3(0.2, 0.2, 0.2), uv1_triplanar="true"),
    "dirt":    sub("StandardMaterial3D", "m_dirt", albedo_texture=tex("dirt_albedo.png"),
                   normal_enabled="true", normal_texture=tex("dirt_normal.png"), roughness=1.0,
                   uv1_scale=v3(0.12, 0.12, 0.12), uv1_triplanar="true"),
    "sidewalk": sub("StandardMaterial3D", "m_sidewalk", albedo_texture=tex("sidewalk_albedo.png"), roughness=0.9,
                    uv1_scale=v3(0.67, 0.67, 0.67), uv1_triplanar="true"),
    "paint_y": mat("m_paint_y", col(0.62, 0.48, 0.12), rough=0.8),
    "paint_w": mat("m_paint_w", col(0.55, 0.54, 0.5), rough=0.8),
    "puddle":  mat("m_puddle", col(0.16, 0.17, 0.19), rough=0.03, metallic=0.3),
    "chainlink": sub("StandardMaterial3D", "m_chainlink", albedo_texture=tex("chainlink.png"),
                     transparency=2, alpha_scissor_threshold=0.5, cull_mode=2, metallic=0.6, roughness=0.5,
                     uv1_scale=v3(3, 3, 1)),
    "guy":     mat("m_guy", col(0.18, 0.18, 0.19), rough=0.4, metallic=0.8),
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
          ssr_enabled="true", ssr_max_steps=48, ssr_fade_in=0.15, ssr_fade_out=2.0,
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
     light_color=col(0.5, 0.58, 0.85), light_energy=0.42, shadow_enabled="true")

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

# ----- transmitter room dressing: equipment, signs, conduit and grime -----
TX_MODELS = {"m_tx_rack": "tx_rack", "m_tx_panel": "tx_panel", "m_tx_desk": "tx_desk", "m_tx_ext": "tx_ext",
             "m_tx_boxes": "tx_boxes", "m_tx_coil": "tx_coil", "m_tx_tray": "tx_tray"}
DECAL_WALL_W = "0, 0, 1, 1, 0, 0, 0, 1, 0"      # projects into the far (x = -5.45) wall
DECAL_WALL_BACK = "1, 0, 0, 0, 0, 1, 0, -1, 0"  # projects into the back (z = -1.05) wall
DECAL_WALL_FRONT = "1, 0, 0, 0, 0, -1, 0, 1, 0" # projects into the front (z = 1.75) wall
DECAL_CEIL = "1, 0, 0, 0, -1, 0, 0, 0, -1"      # projects up into the ceiling
node("Dressing", "Node3D", "Back")
for nm, mid, pos, basis in (
        ("Rack", "m_tx_rack", (-5.12, 0, 1.3), rot_y(90)),
        ("Panel", "m_tx_panel", (-3.55, 1.0, 1.655), rot_y(180)),
        ("WorkDesk", "m_tx_desk", (-4.75, 0, -0.74), I),
        ("Extinguisher", "m_tx_ext", (-2.545, 0.9, 0.2), rot_y(-90)),
        ("Boxes", "m_tx_boxes", (-2.7, 0, -0.55), rot_y(-90)),
        ("Coil", "m_tx_coil", (-4.05, 0, 1.0), rot_y(30)),
        ("Tray", "m_tx_tray", (-3.95, 2.25, 1.0), I)):
    node(nm, f"instance:{mid}", "Back/Dressing", transform=xf(*pos, basis))
# conduit: from the panel up into the ceiling, and along the top of the front wall
for i, x in enumerate((-3.23, -3.38, -3.53, -3.83)):
    node(f"Conduit{i}", "MeshInstance3D", "Back/Dressing", transform=xf(x, 2.31, 1.655),
         mesh=sub("CylinderMesh", f"cond_v{i}", top_radius=0.022, bottom_radius=0.022, height=0.58,
                  radial_segments=12, material=M["metal"]))
node("ConduitRun", "MeshInstance3D", "Back/Dressing", transform=xf(-3.1, 2.48, 1.69, "0, -1, 0, 1, 0, 0, 0, 0, 1"),
     mesh=sub("CylinderMesh", "cond_h", top_radius=0.02, bottom_radius=0.02, height=1.3,
              radial_segments=12, material=M["metal"]))
for k, x in enumerate((-3.6, -3.0, -2.6)):
    node(f"Strap{k}", "MeshInstance3D", "Back/Dressing", transform=xf(x, 2.48, 1.72),
         mesh=box_mesh((0.03, 0.06, 0.02), "metal"))
# signs and paperwork on the walls
def tx_sign(name, image, pos, basis, w, h, frame=None):
    node(name, "Node3D", "Back/Dressing", transform=xf(*pos, basis))
    node("Back", "MeshInstance3D", f"Back/Dressing/{name}", mesh=box_mesh((w + 0.02, h + 0.02, 0.012), frame or "metal"))
    node("Face", "MeshInstance3D", f"Back/Dressing/{name}", transform=xf(0, 0, 0.0075),
         mesh=sub("QuadMesh", f"q_{name}", size=f"Vector2({w}, {h})", material=poster_mat(f"pm_{name}", image)))
tx_sign("HighVoltage", "sign_hv.png", (-5.44, 1.55, -0.62), rot_y(90), 0.42, 0.29)
tx_sign("License", "sign_fcc.png", (-4.62, 1.55, -1.04), I, 0.3, 0.39, frame="frame")
tx_sign("Calendar1971", "cal_1971.png", (-5.12, 1.45, -1.045), rot_y(3), 0.22, 0.31, frame="frame")
tx_sign("Notice", "sign_auth.png", (-4.45, 1.7, 1.74), rot_y(180), 0.5, 0.2)
tx_sign("HVDoor", "sign_hv.png", (-2.46, 1.75, 0.15), rot_y(-90), 0.3, 0.21)
# grime: a leak in the ceiling, oil under the transmitter, rust running down the walls
for nm, pos, basis, size, img in (
        ("Leak", (-4.4, 2.6, 0.1), DECAL_CEIL, (1.0, 0.3, 1.0), "decal_water.png"),
        ("LeakWall", (-3.2, 1.7, -1.05), DECAL_WALL_BACK, (0.9, 0.3, 1.3), "decal_water.png"),
        ("Oil", (-4.55, 0.0, 0.35), I, (0.9, 0.3, 0.8), "decal_oil.png"),
        ("Oil2", (-3.4, 0.0, 0.9), I, (0.5, 0.3, 0.45), "decal_oil.png"),
        ("RustPanel", (-3.3, 1.2, 1.75), DECAL_WALL_FRONT, (0.22, 0.3, 0.8), "decal_rust.png"),
        ("RustWall", (-5.45, 1.9, 1.0), DECAL_WALL_W, (0.25, 0.3, 1.0), "decal_rust.png"),
        ("RustBack", (-4.0, 2.0, -1.05), DECAL_WALL_BACK, (0.2, 0.3, 0.9), "decal_rust.png")):
    node(nm, "Decal", "Back/Dressing", transform=xf(*pos, basis), size=v3(*size),
         texture_albedo=tex(img), upper_fade=0.2, lower_fade=0.2)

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
node("Lot", "MeshInstance3D", "Outside", transform=xf(0, -0.03, -60),
     mesh=sub("PlaneMesh", "lot", size="Vector2(220, 130)", material=M["dirt"]))


def plane(name, centre, size, material, parent="Outside", y=0.0, basis=I):
    node(name, "MeshInstance3D", parent, transform=xf(centre[0], y, centre[1], basis),
         mesh=sub("PlaneMesh", f"pl_{name}", size=f"Vector2({size[0]}, {size[1]})", material=M[material]))


def line(name, a, b, r, material, parent="Outside", sides=6):
    """A thin cylinder from point a to point b (wires, cables, rails)."""
    import math
    d = [b[i] - a[i] for i in range(3)]; L = math.sqrt(sum(x * x for x in d))
    yv = [x / L for x in d]
    ref = [0, 0, 1] if abs(yv[2]) < 0.9 else [1, 0, 0]
    xv = [yv[1] * ref[2] - yv[2] * ref[1], yv[2] * ref[0] - yv[0] * ref[2], yv[0] * ref[1] - yv[1] * ref[0]]
    n = math.sqrt(sum(x * x for x in xv)); xv = [x / n for x in xv]
    zv = [xv[1] * yv[2] - xv[2] * yv[1], xv[2] * yv[0] - xv[0] * yv[2], xv[0] * yv[1] - xv[1] * yv[0]]
    basis = ", ".join(f"{v:.5f}" for v in xv + yv + zv)
    mid = [(a[i] + b[i]) / 2 for i in range(3)]
    node(name, "MeshInstance3D", parent, transform=xf(*mid, basis),
         mesh=sub("CylinderMesh", f"ln_{name}", top_radius=r, bottom_radius=r, height=round(L, 4),
                  radial_segments=sides, rings=1, material=M[material]))


# The station lot: old asphalt, faded stripes, wheel stops; then the sidewalk and Mill Road.
node("Ground", "Node3D", "Outside")
plane("LotAsphalt", (0.5, -8.4), (15, 12.0), "asphalt", parent="Outside/Ground", y=-0.008)
plane("SidewalkN", (0, -15.1), (220, 1.6), "sidewalk", parent="Outside/Ground", y=0.04)
plane("Road", (0, -19.6), (220, 7.4), "road", parent="Outside/Ground", y=-0.01)
plane("SidewalkS", (0, -24.1), (220, 1.6), "sidewalk", parent="Outside/Ground", y=0.04)
for k, z in enumerate((-14.3, -24.9)):
    node(f"Curb{k}", "MeshInstance3D", "Outside/Ground", transform=xf(0, 0.02, z),
         mesh=sub("BoxMesh", f"curb{k}", size=v3(220, 0.12, 0.18), material=M["sidewalk"]))
for side, z in (("A", -19.48), ("B", -19.72)):          # double yellow centre line
    plane(f"Centre{side}", (0, z), (220, 0.1), "paint_y", parent="Outside/Ground", y=-0.004)
for side, z in (("N", -16.2), ("S", -23.0)):            # white edge lines
    plane(f"Edge{side}", (0, z), (220, 0.12), "paint_w", parent="Outside/Ground", y=-0.004)
for i, x in enumerate((-5.4, -2.9, -0.4, 2.1, 4.6, 7.1)):   # faded parking stripes, nose-in to the station
    plane(f"Stripe{i}", (x, -6.2), (0.1, 4.6), "paint_w", parent="Outside/Ground", y=-0.005)
for i, x in enumerate((-4.15, -1.65, 0.85, 3.35, 5.85)):
    node(f"WheelStop{i}", "instance:m_lot_curbstop", "Outside/Ground", transform=xf(x, -0.008, -4.4, rot_y((i * 37) % 7 - 3)))
for i, (x, z, w, d) in enumerate(((-2.2, -9.6, 1.6, 0.9), (3.9, -7.8, 1.1, 0.7), (1.2, -12.6, 2.2, 1.0), (-5.5, -11.4, 0.9, 0.6),
                                  (11.0, -21.8, 2.4, 0.9), (-18.0, -17.6, 1.8, 0.8))):
    node(f"Puddle{i}", "MeshInstance3D", "Outside/Ground", transform=xf(x, -0.003, z, f"1, 0, 0, 0, 1, 0, 0, 0, {d / w:.3f}"),
         mesh=sub("CylinderMesh", f"puddle{i}", top_radius=w / 2, bottom_radius=w / 2, height=0.002,
                  radial_segments=20, material=M["puddle"]))
# Weeds in the cracks, along the walls and the fence line.
WEEDS = [(-2.2, -2.7), (-1.1, -2.6), (1.9, -2.65), (2.6, -3.4), (2.65, -0.8), (2.6, 1.4), (-6.8, -3.5), (-6.9, -6.0),
         (-6.7, -8.8), (-6.85, -12.0), (7.6, -3.0), (7.8, -9.0), (5.0, -13.9), (-3.0, -13.8), (0.6, -14.0), (9.5, -14.1),
         (12.0, 3.0), (14.5, -6.0), (3.5, 5.2), (10.2, 5.0), (-0.4, -7.1), (4.1, -10.9), (6.4, -1.0), (-4.6, -14.0)]
for i, (x, z) in enumerate(WEEDS):
    sc = 0.8 + (i * 0.37) % 0.7
    node(f"Weeds{i}", "instance:m_lot_weeds", "Outside/Ground", transform=xf(x, 0, z, f"{sc:.2f}, 0, 0, 0, {sc:.2f}, 0, 0, 0, {sc:.2f}"))
# Chain-link along the lot's west edge, posts every 2.5 m.
node("Fence", "Node3D", "Outside")
for i in range(5):
    z0 = -3.0 - i * 2.5
    node(f"FencePanel{i}", "MeshInstance3D", "Outside/Fence", transform=xf(-7.2, 0.9, z0 - 1.25, rot_y(90)),
         mesh=sub("QuadMesh", f"fence{i}", size="Vector2(2.5, 1.8)", material=M["chainlink"]))
for i in range(6):
    z0 = -3.0 - i * 2.5
    line(f"FencePost{i}", (-7.2, 0, z0), (-7.2, 1.9, z0), 0.03, "guy", parent="Outside/Fence", sides=8)
line("FenceRail", (-7.2, 1.82, -3.0), (-7.2, 1.82, -15.5), 0.02, "guy", parent="Outside/Fence", sides=8)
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

# Coldwater itself: houses across Mill Road, Main Street a block back, the church and the
# water tower, power poles along the road and pines up the hills. Lit windows use the
# DA_town_window material, so booth.gd can put the town's lights out on the later nights.
node("Town", "Node3D", "Outside")
TOWN = [("House2A", "m_town_house2", (14.0, -31.0), 0), ("House2B", "m_town_house2", (-33.0, -31.5), 4),
        ("BungalowA", "m_town_bungalow", (-17.5, -30.0), -3), ("BungalowB", "m_town_bungalow", (31.0, -30.5), 180 + 2),
        ("BungalowC", "m_town_bungalow", (-44.0, -50.0), 8), ("BungalowD", "m_town_bungalow", (44.0, -49.0), -10),
        ("House2C", "m_town_house2", (36.0, -64.0), 6), ("House2D", "m_town_house2", (-46.0, -66.0), -5),
        ("Shops", "m_town_shops", (-6.0, -50.0), 0), ("Church", "m_town_church", (24.0, -56.0), -4),
        ("WaterTower", "m_town_watertower", (-27.0, -60.0), 0)]
for nm, mid, (x, z), deg in TOWN:
    node(nm, f"instance:{mid}", "Outside/Town", transform=xf(x, 0, z, rot_y(deg)))
node("PowerLine", "instance:m_town_powerline", "Outside/Town", transform=xf(0, 0, -25.4))
plane("MainStreet", (0, -42.5), (220, 8.0), "road", parent="Outside/Town", y=-0.012)
plane("MainSidewalk", (0, -46.8), (220, 1.6), "sidewalk", parent="Outside/Town", y=0.03)
BARE = [(-9.5, -27.5), (7.5, -28.5), (21.0, -33.0), (-26.0, -29.5), (-8.2, -11.5), (40.0, -36.0), (-38.0, -40.0), (12.0, -45.5)]
for i, (x, z) in enumerate(BARE):
    sc = 0.85 + (i * 0.29) % 0.5
    node(f"Bare{i}", "instance:m_tree_bare", "Outside/Town",
         transform=xf(x, 0, z, f"{sc:.2f}, 0, 0, 0, {sc:.2f}, 0, 0, 0, {sc:.2f}"))
import random as _r
_r.seed(12)
for i in range(46):
    x = _r.uniform(-95, 95); z = _r.uniform(-84, -79)
    if -30 < x < -5 and z > -83:
        continue
    sc = _r.uniform(0.8, 1.5)
    node(f"Pine{i}", "instance:m_tree_pine", "Outside/Town",
         transform=xf(x, -1.0 + (abs(z) - 79) * 1.2, z, f"{sc:.2f}, 0, 0, 0, {sc:.2f}, 0, 0, 0, {sc:.2f}"))

# The cemetery on the east hillside, where the Off the Air ending comes to rest.
CEM = (58.0, -66.0)
node("Cemetery", "Node3D", ".", transform=xf(CEM[0], 0, CEM[1]))
node("Memorial", "instance:m_grave_memorial", "Cemetery", transform=xf(0, 0, 0, rot_y(90)))
node("Names", "Node3D", "Cemetery", transform=xf(0.2, 0, 0, rot_y(90)))
_r.seed(31)
for i in range(16):
    gx = -6.5 + (i % 4) * 3.4 + _r.uniform(-0.4, 0.4); gz = -6.0 + (i // 4) * 3.8 + _r.uniform(-0.3, 0.3)
    if abs(gz) < 4.6 and gx > -3.2:
        continue   # keep the walk up to the memorial clear
    kind = "m_grave_cross" if i % 5 == 2 else "m_grave_stones"
    node(f"Grave{i}", f"instance:{kind}", "Cemetery", transform=xf(gx, 0, gz, rot_y(90 + _r.uniform(-9, 9))))
for i in range(6):
    node(f"FenceN{i}", "instance:m_grave_fence", "Cemetery", transform=xf(-8.5 + i * 3.0 + 1.5, 0, -8.5))
    node(f"FenceS{i}", "instance:m_grave_fence", "Cemetery", transform=xf(-8.5 + i * 3.0 + 1.5, 0, 8.5))
for i in range(6):
    if i in (2, 3):
        continue   # the gate gap on the town side
    node(f"FenceW{i}", "instance:m_grave_fence", "Cemetery", transform=xf(-8.5, 0, -8.5 + i * 3.0 + 1.5, rot_y(90)))
    node(f"FenceE{i}", "instance:m_grave_fence", "Cemetery", transform=xf(9.5, 0, -8.5 + i * 3.0 + 1.5, rot_y(90)))
node("CemTree", "instance:m_tree_bare", "Cemetery", transform=xf(-4.0, 0, 5.5, "1.3, 0, 0, 0, 1.3, 0, 0, 0, 1.3"))
node("CemTree2", "instance:m_tree_bare", "Cemetery", transform=xf(5.0, 0, -6.5, rot_y(140)))
for i, (x, z) in enumerate(((1.2, -1.6), (1.4, 1.5), (-2.0, 3.0), (3.0, 4.2), (-5.0, -3.0), (2.5, -5.0))):
    node(f"CemWeeds{i}", "instance:m_lot_weeds", "Cemetery", transform=xf(x, 0, z))
node("CemMist", "FogVolume", "Cemetery", transform=xf(0, 0.8, 0), size=v3(26, 2.0, 26),
     material=sub("FogMaterial", "cemmist", density=0.06, albedo=col(0.95, 0.88, 0.86)))
node("Camera", "Camera3D", "Cemetery", transform=xf(9.0, 2.2, 0.0, rot_y(90)), fov=55.0, current="false")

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

# The station's outside: rooftop sign, floodlight over the lot, AC unit, meter, dumpster,
# a payphone at the lot's edge and a newspaper box by the road.
node("StationExt", "Node3D", "Outside")
node("RoofSign", "instance:m_lot_sign", "Outside/StationExt", transform=xf(0, 3.0, -1.7, rot_y(180)))
node("SignGlow", "OmniLight3D", "Outside/StationExt", transform=xf(-0.4, 3.9, -2.4),
     light_color=col(1, 0.3, 0.12), light_energy=1.4, omni_range=4.0, light_volumetric_fog_energy=1.0)
node("Flood", "instance:m_lot_flood", "Outside/StationExt", transform=xf(1.75, 2.72, -2.41, rot_y(180)))
node("FloodLight", "SpotLight3D", "Outside/StationExt", transform=xf(1.75, 2.62, -2.85, "1, 0, 0, 0, 0.5, -0.866, 0, 0.866, 0.5"),
     light_color=col(1, 0.85, 0.62), light_energy=16.0, spot_range=15.0, spot_angle=48.0,
     shadow_enabled="true", light_volumetric_fog_energy=0.8)
node("AC", "instance:m_lot_ac", "Outside/StationExt", transform=xf(2.41, 1.55, -1.3, rot_y(90)))
node("Meter", "instance:m_lot_meter", "Outside/StationExt", transform=xf(2.41, 0, -0.35, rot_y(90)))
node("Dumpster", "StaticBody3D", "Outside/StationExt", transform=xf(5.2, 0, -7.6, rot_y(-12)))
node("Model", "instance:m_lot_dumpster", "Outside/StationExt/Dumpster")
node("Shape", "CollisionShape3D", "Outside/StationExt/Dumpster", transform=xf(0, 0.6, 0), shape=box_shape((2.0, 1.2, 1.3)))
node("Payphone", "instance:m_lot_payphone", "Outside/StationExt", transform=xf(6.6, 0.04, -14.6, rot_y(200)))
node("PaperBox", "instance:m_lot_paperbox", "Outside/StationExt", transform=xf(-3.3, 0.04, -14.7, rot_y(175)))

# Transmitter tower with its red beacon.
node("Tower", "Node3D", "Outside", transform=xf(9, -0.2, -38))
model_at("Model", "m_tower", "Outside/Tower", (0, 0, 0))
node("TowerBeacon", "OmniLight3D", "Outside", transform=xf(9, 20.1, -38),
     light_color=col(1, 0.1, 0.1), light_energy=4.0, omni_range=8.0)
# Guy wires out to three anchors, and a fence and a hut at the base.
import math as _m
for i, ang in enumerate((30, 150, 270)):
    ax, az = 9 + 15 * _m.cos(_m.radians(ang)), -38 + 15 * _m.sin(_m.radians(ang))
    for j, h in enumerate((8.0, 14.0, 19.0)):
        line(f"Guy{i}{j}", (9, h, -38), (ax, 0.2, az), 0.012, "guy", parent="Outside/Tower" if False else "Outside", sides=4)
    node(f"Anchor{i}", "MeshInstance3D", "Outside", transform=xf(ax, 0.15, az),
         mesh=sub("BoxMesh", f"anchor{i}", size=v3(0.8, 0.3, 0.8), material=M["concrete"]))
for i, (a0, a1) in enumerate((((5.5, -34.5), (12.5, -34.5)), ((12.5, -34.5), (12.5, -41.5)),
                              ((12.5, -41.5), (5.5, -41.5)), ((5.5, -41.5), (5.5, -34.5)))):
    cx, cz = (a0[0] + a1[0]) / 2, (a0[1] + a1[1]) / 2
    rot = I if a0[1] == a1[1] else rot_y(90)
    node(f"TowerFence{i}", "MeshInstance3D", "Outside", transform=xf(cx, 1.0, cz, rot),
         mesh=sub("QuadMesh", f"tfence{i}", size="Vector2(7, 2)", material=M["chainlink"]))
    line(f"TowerFencePost{i}", (a0[0], 0, a0[1]), (a0[0], 2.1, a0[1]), 0.04, "guy", sides=8)
node("TxHut", "MeshInstance3D", "Outside", transform=xf(7.2, 1.2, -36.4),
     mesh=sub("BoxMesh", "txhut", size=v3(2.4, 2.4, 2.0), material=M["brick"]))
node("TxHutRoof", "MeshInstance3D", "Outside", transform=xf(7.2, 2.45, -36.4),
     mesh=sub("BoxMesh", "txhutroof", size=v3(2.6, 0.12, 2.2), material=M["concrete"]))

# ---------- player ----------
node("Player", "Node3D", ".", transform=xf(0, 1.2, 0.35))
node("Camera", "Camera3D", "Player", transform=xf(0, 0, 0, ROT_X_DOWN12), current="true",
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
[ext_resource type="PackedScene" path="res://art/models/town_house2.glb" id="m_town_house2"]
[ext_resource type="PackedScene" path="res://art/models/town_bungalow.glb" id="m_town_bungalow"]
[ext_resource type="PackedScene" path="res://art/models/town_shops.glb" id="m_town_shops"]
[ext_resource type="PackedScene" path="res://art/models/town_church.glb" id="m_town_church"]
[ext_resource type="PackedScene" path="res://art/models/town_watertower.glb" id="m_town_watertower"]
[ext_resource type="PackedScene" path="res://art/models/town_powerline.glb" id="m_town_powerline"]
[ext_resource type="PackedScene" path="res://art/models/tree_pine.glb" id="m_tree_pine"]
[ext_resource type="PackedScene" path="res://art/models/tree_bare.glb" id="m_tree_bare"]
[ext_resource type="PackedScene" path="res://art/models/grave_memorial.glb" id="m_grave_memorial"]
[ext_resource type="PackedScene" path="res://art/models/grave_stones.glb" id="m_grave_stones"]
[ext_resource type="PackedScene" path="res://art/models/grave_cross.glb" id="m_grave_cross"]
[ext_resource type="PackedScene" path="res://art/models/grave_fence.glb" id="m_grave_fence"]
[ext_resource type="PackedScene" path="res://art/models/lot_dumpster.glb" id="m_lot_dumpster"]
[ext_resource type="PackedScene" path="res://art/models/lot_curbstop.glb" id="m_lot_curbstop"]
[ext_resource type="PackedScene" path="res://art/models/lot_weeds.glb" id="m_lot_weeds"]
[ext_resource type="PackedScene" path="res://art/models/lot_sign.glb" id="m_lot_sign"]
[ext_resource type="PackedScene" path="res://art/models/lot_ac.glb" id="m_lot_ac"]
[ext_resource type="PackedScene" path="res://art/models/lot_meter.glb" id="m_lot_meter"]
[ext_resource type="PackedScene" path="res://art/models/lot_flood.glb" id="m_lot_flood"]
[ext_resource type="PackedScene" path="res://art/models/lot_payphone.glb" id="m_lot_payphone"]
[ext_resource type="PackedScene" path="res://art/models/lot_paperbox.glb" id="m_lot_paperbox"]
[ext_resource type="PackedScene" path="res://art/models/tx_rack.glb" id="m_tx_rack"]
[ext_resource type="PackedScene" path="res://art/models/tx_panel.glb" id="m_tx_panel"]
[ext_resource type="PackedScene" path="res://art/models/tx_desk.glb" id="m_tx_desk"]
[ext_resource type="PackedScene" path="res://art/models/tx_ext.glb" id="m_tx_ext"]
[ext_resource type="PackedScene" path="res://art/models/tx_boxes.glb" id="m_tx_boxes"]
[ext_resource type="PackedScene" path="res://art/models/tx_coil.glb" id="m_tx_coil"]
[ext_resource type="PackedScene" path="res://art/models/tx_tray.glb" id="m_tx_tray"]
[ext_resource type="PackedScene" path="res://art/models/tube.glb" id="m_tube"]
"""

header += "".join(f'[ext_resource type="Texture2D" path="res://art/textures/{p}" id="{i}"]\n' for p, i in TEX.items())
out = header + "\n" + "\n\n".join(subs) + "\n\n" + "\n\n".join(nodes) + "\n"
open(OUT, "w").write(out)
print(len(subs), "subresources,", len(nodes), "nodes,", len(out), "bytes")
