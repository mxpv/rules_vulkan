"""
spirv-cross wrapper
"""

load("//vulkan:providers.bzl", "ShaderInfo")

# Compiler stage names accepted by Slang and glslc.
_STAGES = {
    "vertex": "vert",
    "fragment": "frag",
    "pixel": "frag",
    "compute": "comp",
    "geometry": "geom",
    "hull": "tesc",
    "domain": "tese",
    "amplification": "task",
    "unknown": None,
}

def _spirv_cross_impl(ctx):
    sdk = ctx.toolchains["//vulkan:toolchain_type"].info

    input_file = ctx.file.src

    output_name = ctx.attr.out if ctx.attr.out else ctx.label.name + ".out"
    output_file = ctx.actions.declare_file(output_name)

    args = ctx.actions.args()

    # --reflect can consume a following positional argument as its format.
    args.add_all([input_file, "--output", output_file])

    if ctx.attr.backend:
        args.add(ctx.attr.backend, format = "--%s")

    shader_info = ctx.attr.src[ShaderInfo] if ShaderInfo in ctx.attr.src else None
    stage = ctx.attr.stage or (shader_info.stage if shader_info else None)
    stage = _STAGES.get(stage, stage)

    if stage:
        args.add("--stage", stage)

    entry = ctx.attr.entry or (shader_info.entry if shader_info else None)

    if entry:
        args.add("--entry", entry)

    args.add_all(ctx.attr.opts)

    ctx.actions.run(
        inputs = [input_file],
        outputs = [output_file],
        arguments = [args],
        executable = sdk.spirv_cross,
        tools = sdk.tools["spirv_cross"],
        env = sdk.env,
        progress_message = "Running spirv-cross on %s" % input_file.basename,
        mnemonic = "SpirvCross",
    )

    return [
        DefaultInfo(files = depset([output_file])),
        OutputGroupInfo(
            all_files = depset([output_file]),
        ),
        ShaderInfo(
            binary = output_file,
            entry = entry,
            assembly = None,
            reflection = None,
            hash = None,
            depfile = None,
            stage = stage,
            defines = shader_info.defines if shader_info else [],
            target = ctx.attr.backend,
        ),
    ]

spirv_cross = rule(
    implementation = _spirv_cross_impl,
    toolchains = ["//vulkan:toolchain_type"],
    doc = """
    spirv-cross build target.

    This rule allows invoking spirv-cross binary bundled with Vulkan SDK.

    Accepts a standalone SPIR-V file or a shader target. The entry point and stage default to the values
    in `ShaderInfo` when available. Otherwise, SPIRV-Cross selects them from the module.
    """,
    attrs = {
        "src": attr.label(
            mandatory = True,
            allow_single_file = True,
            doc = "Input file",
        ),
        "out": attr.string(
            doc = "Output artifact name. If not specified, will default to <name>.out",
        ),
        "backend": attr.string(
            doc = "Select backend for spirv-cross",
            values = ["vulkan-semantics", "msl", "hlsl", "reflect", "cpp"],
        ),
        "stage": attr.string(
            doc = "Forces use of a certain shader stage",
        ),
        "entry": attr.string(
            doc = "Use a specific entry point",
        ),
        "opts": attr.string_list(
            doc = "Additional arguments to pass to the spirv-cross binary",
        ),
    },
    provides = [ShaderInfo],
)
