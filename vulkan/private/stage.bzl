"""Conversion of shader stages to the short GLSL names used in `ShaderInfo.stage`."""

# Long stage names accepted by glslc and Slang.
_STAGES = {
    "vertex": "vert",
    "tesscontrol": "tesc",
    "hull": "tesc",
    "tesseval": "tese",
    "domain": "tese",
    "geometry": "geom",
    "fragment": "frag",
    "pixel": "frag",
    "compute": "comp",
    "amplification": "task",
    "raygen": "rgen",
    "raygeneration": "rgen",
    "intersect": "rint",
    "intersection": "rint",
    "anyhit": "rahit",
    "closest": "rchit",
    "closesthit": "rchit",
    "miss": "rmiss",
    "callable": "rcall",
}

# HLSL target profiles.
# See https://github.com/KhronosGroup/SPIRV-Cross/blob/d8e3e2b141b8c8a167b2e3984736a6baacff316c/main.cpp#L1151
_HLSL_PROFILES = {
    "vs": "vert",
    "ps": "frag",
    "cs": "comp",
    "gs": "geom",
    "hs": "tesc",
    "ds": "tese",
    "ms": "mesh",
    "as": "task",
}

def normalize_stage(stage):
    """Converts a compiler's stage name to the short GLSL name used in `ShaderInfo.stage`.

    Args:
        stage: Stage name, or None or an empty string if the stage is not known.

    Returns:
        The short GLSL name, the original name if it is not recognized, or None if the stage is not known.
    """
    return _STAGES.get(stage, stage) or None

def hlsl_stage(target):
    """Returns the short GLSL stage name for an HLSL target profile.

    Args:
        target: Target profile, such as `ps_6_0`.

    Returns:
        The stage name, or None for other profiles, such as libraries, which can contain several stages.
    """
    return _HLSL_PROFILES.get(target[:2])
