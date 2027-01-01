"""Render layered character sprites from the Crawler Blender scene.

Run inside Blender 5.x (tested with 5.1):

    Scripting workspace
      1. Open the character .blend file.
      2. Set the character's pose as you want it rendered.
      3. Open this file as a Text datablock and press Run Script.
      4. On the first run, set SETUP_CAMERA = True below to create the
         dedicated render camera once. Save the .blend afterwards, then set
         SETUP_CAMERA = False again. Normal runs never move the camera.

    Command line example
      blender --background path/to/player_man.blend \
          --python-exit-code 1 \
          --python tools/blender/render_character_sprites.py

Rendering uses the current armature pose exactly as it is in the scene. It
does not assign actions, change frames, edit materials, or save the .blend.

Equipment occlusion is done with depth passes: the player is rendered alone
to a temporary depth map, then each equipment collection is rendered alone
with its own depth pass. Equipment pixels are kept only where they are nearer
to the camera than the player. The player is never in the equipment color
render, so it cannot leak into the final PNGs.

Output (with the defaults):

    renders/sassy/sassy_base.png
    renders/sassy/sassy_plate_helmet.png
    renders/sassy/sassy_plate_chest.png
    renders/sassy/sassy_plate_gauntlets.png
    renders/sassy/sassy_plate_grieves.png
    renders/sassy/sassy_plate_boots.png
"""

from __future__ import annotations

import math
import os
import re
import tempfile
import time
from dataclasses import dataclass
from pathlib import Path

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector

# ============================================================================
# Configuration — edit this section
# ============================================================================

# Label used for the output folder and filenames. The pose itself is whatever
# is currently set on the armature; this is only a label, not an action name.
POSE_NAME = "sassy"

# Empty string = <repo>/renders when this file lives in tools/blender/.
# Accepts an absolute path, a path starting with // (relative to the .blend),
# or a relative path (also resolved from the .blend's folder).
OUTPUT_ROOT = ""

# Scene structure discovered from the scene collection downward.
BASE_COLLECTION_PATH = ("rig", "base_mesh")
BASE_MESH_NAME = "body-mesh"
EQUIPMENT_ROOT_PATH = ("rig", "equipment")

# Optional equipment collection filters. Empty include list = render all.
# Names are the actual collection names, e.g. "plate_chest".
EQUIPMENT_INCLUDE = []
EQUIPMENT_EXCLUDE = []

# Portrait sprite size, applied identically to every pass.
RESOLUTION_X = 128
RESOLUTION_Y = 256

# Engine and Cycles quality. These are applied temporarily and restored.
RENDER_ENGINE = "CYCLES"
CYCLES_SAMPLES = 64
CYCLES_ADAPTIVE_SAMPLING = True
CYCLES_ADAPTIVE_THRESHOLD = 0.02
CYCLES_USE_DENOISING = True
CYCLES_DENOISER = "OPENIMAGEDENOISE"
CYCLES_DEVICE = "CPU"

# Camera. Normal runs use the active scene camera and never modify it.
# Set SETUP_CAMERA = True once to create the dedicated camera below.
SETUP_CAMERA = False
CAMERA_NAME = "CrawlerRenderCamera"
CAMERA_TARGET = (0.2171, 0.0443, 2.0202)
CAMERA_AZIMUTH_DEG = 35.0
CAMERA_ELEVATION_DEG = 12.0
CAMERA_DISTANCE = 25.0
CAMERA_ORTHO_SCALE = 5.6
CAMERA_CLIP_START = 0.1
CAMERA_CLIP_END = 100.0

# ============================================================================
# Implementation
# ============================================================================

LOG_PREFIX = "[crawler-render]"

# Object types that can contribute pixels to a render.
RENDERABLE_OBJECT_TYPES = frozenset(
    {
        "MESH",
        "CURVE",
        "SURFACE",
        "FONT",
        "META",
        "VOLUME",
        "POINTCLOUD",
        "CURVES",
        "GREASEPENCIL",
    }
)

_INVALID_FILENAME_CHARS = re.compile(r'[<>:"/\\|?*\x00-\x1f]')
_FRAMING_EPSILON = 1e-4


class RenderError(RuntimeError):
    """An expected, user-facing pipeline error."""


@dataclass
class EquipmentUnit:
    collection_name: str
    objects: tuple


@dataclass
class ScenePlan:
    base_mesh: object
    base_collections: tuple
    units: tuple
    all_equipment_objects: tuple
    equipment_collections: tuple


def log_info(message: str) -> None:
    print(f"{LOG_PREFIX} {message}")


def log_warning(message: str) -> None:
    print(f"{LOG_PREFIX} WARNING: {message}")


def log_error(message: str) -> None:
    print(f"{LOG_PREFIX} ERROR: {message}")


# --- Configuration and naming helpers ---


def validate_config() -> None:
    if not str(POSE_NAME).strip():
        raise RenderError("POSE_NAME must not be empty.")

    if not isinstance(RESOLUTION_X, int) or not isinstance(RESOLUTION_Y, int):
        raise RenderError("RESOLUTION_X and RESOLUTION_Y must be integers.")
    if RESOLUTION_X <= 0 or RESOLUTION_Y <= 0:
        raise RenderError("RESOLUTION_X and RESOLUTION_Y must be positive.")
    if RESOLUTION_X % 2 or RESOLUTION_Y % 2:
        raise RenderError("RESOLUTION_X and RESOLUTION_Y should be even numbers.")

    if RENDER_ENGINE != "CYCLES":
        raise RenderError(
            "This rendering pipeline supports RENDER_ENGINE = 'CYCLES' only."
        )
    if CYCLES_SAMPLES < 1:
        raise RenderError("CYCLES_SAMPLES must be at least 1.")
    if CYCLES_ADAPTIVE_THRESHOLD <= 0:
        raise RenderError("CYCLES_ADAPTIVE_THRESHOLD must be greater than 0.")
    if CYCLES_DEVICE not in {"CPU", "GPU"}:
        raise RenderError("CYCLES_DEVICE must be 'CPU' or 'GPU'.")

    if len(CAMERA_TARGET) != 3:
        raise RenderError("CAMERA_TARGET must be three numbers (x, y, z).")
    if CAMERA_ORTHO_SCALE <= 0:
        raise RenderError("CAMERA_ORTHO_SCALE must be greater than 0.")
    if CAMERA_DISTANCE <= 0:
        raise RenderError("CAMERA_DISTANCE must be greater than 0.")
    if CAMERA_CLIP_START <= 0 or CAMERA_CLIP_END <= CAMERA_CLIP_START:
        raise RenderError("CAMERA_CLIP_END must be greater than CAMERA_CLIP_START > 0.")

    if not EQUIPMENT_ROOT_PATH:
        raise RenderError("EQUIPMENT_ROOT_PATH must not be empty.")
    if not BASE_COLLECTION_PATH:
        raise RenderError("BASE_COLLECTION_PATH must not be empty.")


def safe_filename_part(name: str) -> str:
    cleaned = _INVALID_FILENAME_CHARS.sub("_", str(name)).rstrip(" .")
    return cleaned or "unnamed"


def resolve_output_root() -> Path:
    raw = str(OUTPUT_ROOT).strip()
    if raw:
        if raw.startswith("//"):
            if not bpy.data.filepath:
                raise RenderError(
                    "OUTPUT_ROOT starts with '//', so the .blend must be saved first."
                )
            return Path(bpy.path.abspath(raw)).resolve()

        path = Path(raw).expanduser()
        if not path.is_absolute():
            if not bpy.data.filepath:
                raise RenderError(
                    "Relative OUTPUT_ROOT requires the .blend to be saved first."
                )
            path = Path(bpy.data.filepath).resolve().parent / path
        return path.resolve()

    try:
        return Path(__file__).resolve().parents[2] / "renders"
    except (NameError, IndexError):
        if bpy.data.filepath:
            return Path(bpy.data.filepath).resolve().parent / "renders"
        return Path.cwd() / "renders"


def build_output_names(pose_slug: str, units: tuple) -> dict:
    names = {"__base__": f"{pose_slug}_base.png"}
    seen = {names["__base__"].casefold(): "base player"}

    for unit in units:
        unit_slug = safe_filename_part(unit.collection_name)
        filename = f"{pose_slug}_{unit_slug}.png"
        key = filename.casefold()
        if key in seen:
            raise RenderError(
                f"Output filename collision: '{unit.collection_name}' and "
                f"'{seen[key]}' both map to '{filename}'."
            )
        seen[key] = unit.collection_name
        names[unit.collection_name] = filename

    return names


# --- Discovery ---


def resolve_collection_path(scene, path: tuple, label: str):
    current = scene.collection
    chain = []

    for part in path:
        next_collection = next(
            (child for child in current.children if child.name == part), None
        )
        if next_collection is None:
            full_path = " > ".join(path)
            raise RenderError(
                f"{label} collection not found: {full_path!r} "
                f"(missing '{part}' below '{current.name}')."
            )
        current = next_collection
        chain.append(current)

    return current, chain


def direct_renderables(collection) -> tuple:
    return tuple(
        obj for obj in collection.objects if obj.type in RENDERABLE_OBJECT_TYPES
    )


def append_unique(target: list, seen: set, items) -> None:
    for item in items:
        key = item.as_pointer()
        if key in seen:
            continue
        seen.add(key)
        target.append(item)


def collect_equipment_tree(root, root_is_category: bool = True):
    units = []
    all_objects = []
    all_collections = []
    empty_leaves = []
    seen_objects = set()
    seen_collections = set()

    def visit(collection, is_root: bool) -> None:
        if collection.as_pointer() not in seen_collections:
            seen_collections.add(collection.as_pointer())
            all_collections.append(collection)

        renderables = direct_renderables(collection)
        append_unique(all_objects, seen_objects, renderables)

        if renderables:
            units.append(
                EquipmentUnit(
                    collection_name=collection.name,
                    objects=renderables,
                )
            )
        elif not collection.children and not (is_root and root_is_category):
            empty_leaves.append(collection.name)

        for child in collection.children:
            visit(child, False)

    visit(root, True)
    return units, all_objects, all_collections, empty_leaves


def apply_equipment_filters(units: tuple, empty_leaves: list) -> tuple:
    known = {unit.collection_name for unit in units}

    for name in empty_leaves:
        log_warning(
            f"Skipping empty equipment collection '{name}' (no renderable objects)."
        )

    include = list(EQUIPMENT_INCLUDE)
    exclude = set(EQUIPMENT_EXCLUDE)

    for name in include:
        if name not in known:
            log_warning(f"EQUIPMENT_INCLUDE names unknown collection '{name}'.")
    for name in EQUIPMENT_EXCLUDE:
        if name not in known:
            log_warning(f"EQUIPMENT_EXCLUDE names unknown collection '{name}'.")

    selected = tuple(
        unit
        for unit in units
        if (not include or unit.collection_name in include)
        and unit.collection_name not in exclude
    )

    for unit in units:
        if unit not in selected:
            log_info(f"Filtered out equipment collection '{unit.collection_name}'.")

    return selected


def discover_scene(scene) -> ScenePlan:
    base_collection, base_chain = resolve_collection_path(
        scene, BASE_COLLECTION_PATH, "Base mesh"
    )
    base_mesh = base_collection.objects.get(BASE_MESH_NAME)
    if base_mesh is None:
        raise RenderError(
            f"Base mesh object '{BASE_MESH_NAME}' not found in collection "
            f"'{' > '.join(BASE_COLLECTION_PATH)}'."
        )
    if base_mesh.type != "MESH":
        raise RenderError(
            f"Base mesh object '{BASE_MESH_NAME}' is {base_mesh.type}, expected MESH."
        )

    equipment_root, equipment_chain = resolve_collection_path(
        scene, EQUIPMENT_ROOT_PATH, "Equipment root"
    )
    units, all_objects, subtree_collections, empty_leaves = collect_equipment_tree(
        equipment_root
    )
    units = apply_equipment_filters(units, empty_leaves)

    equipment_collections = []
    seen_collections = set()
    append_unique(equipment_collections, seen_collections, equipment_chain)
    append_unique(equipment_collections, seen_collections, subtree_collections)

    if not units:
        log_warning(
            "No renderable equipment collections found under "
            f"'{' > '.join(EQUIPMENT_ROOT_PATH)}'. Rendering the base player only."
        )

    return ScenePlan(
        base_mesh=base_mesh,
        base_collections=tuple(base_chain),
        units=units,
        all_equipment_objects=tuple(all_objects),
        equipment_collections=tuple(equipment_collections),
    )


# --- Camera ---


def setup_camera(scene):
    """Create the dedicated camera once. Never move an existing one."""
    existing = bpy.data.objects.get(CAMERA_NAME)
    if existing is not None:
        if existing.type != "CAMERA":
            raise RenderError(
                f"Object '{CAMERA_NAME}' exists but is {existing.type}, not a camera."
            )
        log_info(
            f"Camera '{CAMERA_NAME}' already exists; leaving its setup unchanged."
        )
        scene.camera = existing
        return existing

    target = Vector(CAMERA_TARGET)
    azimuth = math.radians(CAMERA_AZIMUTH_DEG)
    elevation = math.radians(CAMERA_ELEVATION_DEG)

    # Azimuth 0 looks from -Y toward +Y; positive azimuth moves toward +X.
    direction = Vector(
        (
            math.sin(azimuth) * math.cos(elevation),
            -math.cos(azimuth) * math.cos(elevation),
            math.sin(elevation),
        )
    )

    previous_camera = scene.camera
    link_collection = scene.collection
    if (
        previous_camera is not None
        and previous_camera.users_collection
        and previous_camera.users_collection[0] != scene.collection
    ):
        link_collection = previous_camera.users_collection[0]

    camera_data = bpy.data.cameras.new(CAMERA_NAME)
    camera_data.type = "ORTHO"
    camera_data.ortho_scale = float(CAMERA_ORTHO_SCALE)
    camera_data.clip_start = float(CAMERA_CLIP_START)
    camera_data.clip_end = float(CAMERA_CLIP_END)

    camera = bpy.data.objects.new(CAMERA_NAME, camera_data)
    camera.rotation_mode = "XYZ"
    camera.location = target + direction * CAMERA_DISTANCE
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    link_collection.objects.link(camera)

    scene.camera = camera
    bpy.context.view_layer.update()

    log_info(
        f"Created camera '{CAMERA_NAME}': ORTHO, scale={CAMERA_ORTHO_SCALE:g}, "
        f"target={tuple(round(v, 4) for v in target)}, "
        f"azimuth={CAMERA_AZIMUTH_DEG:g} deg, elevation={CAMERA_ELEVATION_DEG:g} deg, "
        f"distance={CAMERA_DISTANCE:g}."
    )
    log_info(
        "Save the .blend file to keep this camera, then set SETUP_CAMERA = False. "
        "The camera will not be modified again."
    )
    return camera


def get_render_camera(scene):
    if scene.camera is None:
        raise RenderError(
            "No active scene camera. Set SETUP_CAMERA = True once to create "
            f"'{CAMERA_NAME}', save the .blend, then set SETUP_CAMERA = False."
        )
    if scene.camera.type != "CAMERA":
        raise RenderError(
            f"Active camera object '{scene.camera.name}' is {scene.camera.type}, not CAMERA."
        )
    return scene.camera


def project_objects_bounds(scene, camera, objects: tuple):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    min_x = min_y = float("inf")
    max_x = max_y = float("-inf")

    def include_point(world_point) -> None:
        nonlocal min_x, max_x, min_y, max_y
        projected = world_to_camera_view(scene, camera, world_point)
        min_x = min(min_x, projected.x)
        max_x = max(max_x, projected.x)
        min_y = min(min_y, projected.y)
        max_y = max(max_y, projected.y)

    for obj in objects:
        evaluated = obj.evaluated_get(depsgraph)

        if obj.type == "MESH":
            # Evaluated vertices include modifier and armature deformation.
            # Using bound-box corners here is looser and can falsely report
            # a rotated/posed character as being outside the frame.
            mesh = evaluated.to_mesh()
            try:
                matrix = evaluated.matrix_world
                for vertex in mesh.vertices:
                    include_point(matrix @ vertex.co)
            finally:
                evaluated.to_mesh_clear()
            continue

        for corner in evaluated.bound_box:
            include_point(evaluated.matrix_world @ Vector(corner))

    return min_x, max_x, min_y, max_y


def validate_camera(scene, camera, plan: ScenePlan) -> None:
    if camera.data.type != "ORTHO":
        log_warning(
            f"Active camera '{camera.name}' is {camera.data.type}, not ORTHO. "
            "Paper-doll sprites are expected to use an orthographic camera."
        )

    objects = [plan.base_mesh]
    for unit in plan.units:
        for obj in unit.objects:
            if obj not in objects:
                objects.append(obj)
    if not objects:
        return

    bpy.context.view_layer.update()
    min_x, max_x, min_y, max_y = project_objects_bounds(scene, camera, objects)

    outside = (
        min_x < -_FRAMING_EPSILON
        or max_x > 1.0 + _FRAMING_EPSILON
        or min_y < -_FRAMING_EPSILON
        or max_y > 1.0 + _FRAMING_EPSILON
    )

    bounds_text = (
        f"x {min_x:.3f}..{max_x:.3f}, y {min_y:.3f}..{max_y:.3f} "
        f"(inside 0..1)"
    )
    if outside:
        log_warning(
            "Framing check: character geometry extends outside the "
            f"{RESOLUTION_X}x{RESOLUTION_Y} frame — {bounds_text}. "
            "Renders may be clipped. Position the camera manually, or, if you "
            "intend to establish the dedicated camera from config, set "
            "SETUP_CAMERA = True once."
        )
    else:
        log_info(f"Framing check: {bounds_text}.")


# --- State preservation ---


def append_unique_by(items: list, seen: set, values) -> None:
    for value in values:
        key = value.as_pointer()
        if key in seen:
            continue
        seen.add(key)
        items.append(value)


class SceneStateGuard:
    """Snapshot everything the pipeline touches and restore it on exit."""

    def __init__(self, scene, view_layer, plan: ScenePlan):
        self.scene = scene
        self.view_layer = view_layer
        self.base_mesh = plan.base_mesh

        objects = []
        seen_objects = set()
        append_unique_by(objects, seen_objects, (plan.base_mesh,))
        append_unique_by(objects, seen_objects, plan.all_equipment_objects)
        self.objects = objects

        collections = []
        seen_collections = set()
        append_unique_by(collections, seen_collections, plan.base_collections)
        append_unique_by(collections, seen_collections, plan.equipment_collections)
        for collection in plan.base_mesh.users_collection:
            append_unique_by(collections, seen_collections, (collection,))
        self.collections = collections

        self.created_node_groups = []
        self.created_images = []

    def __enter__(self):
        scene = self.scene
        render = scene.render
        image = render.image_settings
        cycles = scene.cycles

        self.engine = render.engine
        self.resolution_x = render.resolution_x
        self.resolution_y = render.resolution_y
        self.resolution_percentage = render.resolution_percentage
        self.pixel_aspect_x = render.pixel_aspect_x
        self.pixel_aspect_y = render.pixel_aspect_y
        self.use_border = render.use_border
        self.use_crop_to_border = getattr(render, "use_crop_to_border", None)
        self.film_transparent = render.film_transparent
        self.use_compositing = render.use_compositing
        self.use_sequencer = render.use_sequencer
        self.filepath = render.filepath

        self.image_file_format = image.file_format
        self.image_color_mode = image.color_mode
        self.image_color_depth = image.color_depth

        self.cycles_device = cycles.device
        self.cycles_samples = cycles.samples
        self.cycles_use_adaptive_sampling = cycles.use_adaptive_sampling
        self.cycles_adaptive_threshold = cycles.adaptive_threshold
        self.cycles_use_denoising = cycles.use_denoising
        self.cycles_denoiser = cycles.denoiser

        self.compositing_node_group = scene.compositing_node_group
        self.view_layer_use_pass_z = self.view_layer.use_pass_z
        self.frame_current = scene.frame_current

        self.object_hide_render = {obj.name: (obj, obj.hide_render) for obj in self.objects}
        self.collection_hide_render = {
            collection.name: (collection, collection.hide_render)
            for collection in self.collections
        }
        return self

    def __exit__(self, exc_type, exc, tb):
        scene = self.scene
        render = scene.render
        image = render.image_settings
        cycles = scene.cycles

        # Detach temporary compositor groups before restoring the original one.
        try:
            scene.compositing_node_group = None
        except Exception:
            pass

        render.engine = self.engine
        render.resolution_x = self.resolution_x
        render.resolution_y = self.resolution_y
        render.resolution_percentage = self.resolution_percentage
        render.pixel_aspect_x = self.pixel_aspect_x
        render.pixel_aspect_y = self.pixel_aspect_y
        render.use_border = self.use_border
        if self.use_crop_to_border is not None:
            render.use_crop_to_border = self.use_crop_to_border
        render.film_transparent = self.film_transparent
        render.use_compositing = self.use_compositing
        render.use_sequencer = self.use_sequencer
        render.filepath = self.filepath

        image.file_format = self.image_file_format
        image.color_mode = self.image_color_mode
        image.color_depth = self.image_color_depth

        cycles.device = self.cycles_device
        cycles.samples = self.cycles_samples
        cycles.use_adaptive_sampling = self.cycles_use_adaptive_sampling
        cycles.adaptive_threshold = self.cycles_adaptive_threshold
        cycles.use_denoising = self.cycles_use_denoising
        cycles.denoiser = self.cycles_denoiser

        scene.compositing_node_group = self.compositing_node_group
        self.view_layer.use_pass_z = self.view_layer_use_pass_z
        if scene.frame_current != self.frame_current:
            scene.frame_current = self.frame_current

        for obj, hidden in self.object_hide_render.values():
            obj.hide_render = hidden
        for collection, hidden in self.collection_hide_render.values():
            collection.hide_render = hidden

        for group in reversed(self.created_node_groups):
            try:
                bpy.data.node_groups.remove(group)
            except (ReferenceError, RuntimeError):
                pass
        for loaded_image in reversed(self.created_images):
            try:
                bpy.data.images.remove(loaded_image)
            except (ReferenceError, RuntimeError):
                pass

        return False


# --- Rendering ---


def apply_render_settings(scene, view_layer, guard: SceneStateGuard) -> None:
    render = scene.render
    image = render.image_settings
    cycles = scene.cycles

    render.engine = "CYCLES"
    render.resolution_x = RESOLUTION_X
    render.resolution_y = RESOLUTION_Y
    render.resolution_percentage = 100
    render.pixel_aspect_x = 1.0
    render.pixel_aspect_y = 1.0
    render.use_border = False
    if hasattr(render, "use_crop_to_border"):
        render.use_crop_to_border = False
    render.film_transparent = True
    render.use_sequencer = False
    render.use_compositing = False

    image.file_format = "PNG"
    image.color_mode = "RGBA"
    image.color_depth = "8"

    cycles.device = CYCLES_DEVICE
    cycles.samples = int(CYCLES_SAMPLES)
    cycles.use_adaptive_sampling = bool(CYCLES_ADAPTIVE_SAMPLING)
    cycles.adaptive_threshold = float(CYCLES_ADAPTIVE_THRESHOLD)
    cycles.use_denoising = bool(CYCLES_USE_DENOISING)
    if CYCLES_USE_DENOISING:
        cycles.denoiser = CYCLES_DENOISER

    view_layer.use_pass_z = True

    for collection, _hidden in guard.collection_hide_render.values():
        collection.hide_render = False


def set_png_format(scene) -> None:
    image = scene.render.image_settings
    image.file_format = "PNG"
    image.color_mode = "RGBA"
    image.color_depth = "8"


def set_exr_format(scene) -> None:
    image = scene.render.image_settings
    image.file_format = "OPEN_EXR"
    image.color_mode = "RGBA"
    image.color_depth = "32"


def set_visibility(guard: SceneStateGuard, base_visible: bool, unit=None) -> None:
    for obj, _hidden in guard.object_hide_render.values():
        obj.hide_render = True

    guard.base_mesh.hide_render = not base_visible

    if unit is not None:
        for obj in unit.objects:
            obj.hide_render = False


def new_compositor_group(scene, view_layer, guard: SceneStateGuard, label: str):
    group = bpy.data.node_groups.new(label, "CompositorNodeTree")
    guard.created_node_groups.append(group)
    group.interface.new_socket(
        name="Image", in_out="OUTPUT", socket_type="NodeSocketColor"
    )

    render_layers = group.nodes.new("CompositorNodeRLayers")
    render_layers.scene = scene
    render_layers.layer = view_layer.name

    output = group.nodes.new("NodeGroupOutput")
    return group, render_layers, output


def use_compositor_group(scene, group, enabled: bool) -> None:
    scene.compositing_node_group = group if enabled else None
    scene.render.use_compositing = enabled


def render_player_depth(scene, view_layer, guard: SceneStateGuard, depth_path: Path) -> None:
    group, render_layers, output = new_compositor_group(
        scene, view_layer, guard, "_CrawlerPlayerDepth"
    )
    group.links.new(render_layers.outputs["Depth"], output.inputs["Image"])

    set_exr_format(scene)
    use_compositor_group(scene, group, True)
    scene.render.filepath = str(depth_path)
    bpy.ops.render.render(write_still=True)
    use_compositor_group(scene, None, False)


def load_player_depth(guard: SceneStateGuard, depth_path: Path):
    if not depth_path.is_file():
        raise RenderError(f"Player depth pass was not written: {depth_path}")
    depth_image = bpy.data.images.load(str(depth_path), check_existing=False)
    guard.created_images.append(depth_image)
    depth_image.colorspace_settings.name = "Non-Color"
    return depth_image


def render_masked_equipment(
    scene,
    view_layer,
    guard: SceneStateGuard,
    depth_image,
    output_path: Path,
) -> None:
    group, render_layers, output = new_compositor_group(
        scene, view_layer, guard, "_CrawlerEquipmentMask"
    )

    player_depth = group.nodes.new("CompositorNodeImage")
    player_depth.image = depth_image

    separate = group.nodes.new("CompositorNodeSeparateColor")
    group.links.new(player_depth.outputs["Image"], separate.inputs["Image"])

    # Keep equipment only when it is strictly nearer than the player.
    nearer = group.nodes.new("ShaderNodeMath")
    nearer.operation = "LESS_THAN"
    group.links.new(render_layers.outputs["Depth"], nearer.inputs[0])
    group.links.new(separate.outputs["Red"], nearer.inputs[1])

    set_alpha = group.nodes.new("CompositorNodeSetAlpha")
    group.links.new(render_layers.outputs["Image"], set_alpha.inputs["Image"])
    group.links.new(nearer.outputs[0], set_alpha.inputs["Alpha"])
    group.links.new(set_alpha.outputs["Image"], output.inputs["Image"])

    set_png_format(scene)
    use_compositor_group(scene, group, True)
    scene.render.filepath = str(output_path)
    bpy.ops.render.render(write_still=True)
    use_compositor_group(scene, None, False)


def render_still(scene, filepath: Path) -> None:
    scene.render.filepath = str(filepath)
    bpy.ops.render.render(write_still=True)


# --- Main pipeline ---


def render_sprites(scene=None) -> list:
    validate_config()

    if scene is None:
        scene = bpy.context.scene
    view_layer = bpy.context.view_layer

    plan = discover_scene(scene)

    if SETUP_CAMERA:
        camera = setup_camera(scene)
    else:
        camera = get_render_camera(scene)

    pose_slug = safe_filename_part(POSE_NAME)
    output_root = resolve_output_root()
    pose_dir = output_root / pose_slug
    if pose_dir.exists() and not pose_dir.is_dir():
        raise RenderError(f"Output path exists but is not a directory: {pose_dir}")

    output_names = build_output_names(pose_slug, plan.units)
    log_info(
        f"Pose label: '{POSE_NAME}' — rendering the current armature pose; "
        "no action is applied and no frame is changed."
    )
    log_info(
        f"Found base mesh '{plan.base_mesh.name}' and {len(plan.units)} "
        "equipment collection(s)."
    )

    pose_dir.mkdir(parents=True, exist_ok=True)
    staging_dir = Path(
        tempfile.mkdtemp(prefix=".crawler_render_", dir=str(pose_dir))
    )
    written = []
    start_time = time.perf_counter()

    try:
        with SceneStateGuard(scene, view_layer, plan) as guard:
            apply_render_settings(scene, view_layer, guard)

            log_info(
                f"Engine: Cycles, {RESOLUTION_X}x{RESOLUTION_Y}, "
                f"{CYCLES_SAMPLES} samples, adaptive={CYCLES_ADAPTIVE_SAMPLING}, "
                f"denoise={CYCLES_USE_DENOISING}, device={CYCLES_DEVICE}."
            )
            log_info(
                f"Camera: '{camera.name}' ({camera.data.type}), "
                f"ortho_scale={camera.data.ortho_scale:.4g}."
            )
            validate_camera(scene, camera, plan)

            depth_path = staging_dir / "_player_depth.exr"

            # 1. Player-only depth pass.
            set_visibility(guard, base_visible=True, unit=None)
            log_info("Rendering player depth pass...")
            render_player_depth(scene, view_layer, guard, depth_path)
            depth_image = load_player_depth(guard, depth_path)

            # 2. Base player PNG.
            log_info(f"Rendering base player -> {output_names['__base__']}")
            set_png_format(scene)
            use_compositor_group(scene, None, False)
            set_visibility(guard, base_visible=True, unit=None)
            staged_base = staging_dir / "base.png"
            render_still(scene, staged_base)
            final_base = pose_dir / output_names["__base__"]
            if not staged_base.is_file():
                raise RenderError("Base player render did not produce a file.")
            os.replace(staged_base, final_base)
            written.append(final_base)

            # 3. One PNG per equipment collection.
            for unit in plan.units:
                filename = output_names[unit.collection_name]
                object_count = len(unit.objects)
                plural = "" if object_count == 1 else "s"
                log_info(
                    f"Rendering equipment collection '{unit.collection_name}' "
                    f"({object_count} object{plural}) -> {filename}"
                )

                set_visibility(guard, base_visible=False, unit=unit)
                staged_unit = staging_dir / (
                    f"unit_{safe_filename_part(unit.collection_name)}.png"
                )
                render_masked_equipment(
                    scene, view_layer, guard, depth_image, staged_unit
                )

                if not staged_unit.is_file():
                    raise RenderError(
                        f"Render for collection '{unit.collection_name}' "
                        "did not produce a file."
                    )
                final_unit = pose_dir / filename
                os.replace(staged_unit, final_unit)
                written.append(final_unit)

            elapsed = time.perf_counter() - start_time
            log_info(
                f"Done: {len(written)} file(s) written to '{pose_dir}' "
                f"in {elapsed:.2f}s."
            )
            return written
    finally:
        # Staging lives inside pose_dir so os.replace is atomic on one volume.
        try:
            for leftover in staging_dir.iterdir():
                if leftover.is_file():
                    leftover.unlink()
            staging_dir.rmdir()
        except OSError:
            pass


def main() -> None:
    try:
        render_sprites()
    except RenderError as exc:
        log_error(str(exc))
        raise
    except Exception:
        log_error("Unexpected failure; see traceback below.")
        raise


if __name__ == "__main__":
    main()
