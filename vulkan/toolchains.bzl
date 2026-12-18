"""
Vulkan SDK toolchains
"""

VulkanInfo = provider(
    doc = """Information about Vulkan SDK""",
    fields = ["dxc", "slangc", "glslc", "spirv_cross", "env", "tools"],
)

def _vulkan_toolchain_impl(ctx):
    # Stage runfiles both for launchers and at their exec paths for the
    # dynamic loader. Keep the executable File fields available to consumers.
    tools = {}
    for name in ["dxc", "slangc", "glslc", "spirv_cross"]:
        info = getattr(ctx.attr, name)[DefaultInfo]
        tools[name] = [info.files_to_run, info.default_runfiles.files]

    toolchain_info = platform_common.ToolchainInfo(
        info = VulkanInfo(
            dxc = ctx.executable.dxc,
            slangc = ctx.executable.slangc,
            glslc = ctx.executable.glslc,
            spirv_cross = ctx.executable.spirv_cross,
            tools = tools,
            env = {
                key: value.replace("$(REPOSITORY)", ctx.label.workspace_root or ".")
                for key, value in ctx.attr.env.items()
            },
        ),
    )

    return [toolchain_info]

vulkan_toolchain = rule(
    implementation = _vulkan_toolchain_impl,
    attrs = {
        "dxc": attr.label(
            doc = "Path to dxc",
            executable = True,
            mandatory = True,
            cfg = "exec",
        ),
        "slangc": attr.label(
            doc = "Path to slangc",
            executable = True,
            mandatory = True,
            cfg = "exec",
        ),
        "glslc": attr.label(
            doc = "Path to glslc",
            executable = True,
            mandatory = True,
            cfg = "exec",
        ),
        "spirv_cross": attr.label(
            doc = "Path to spirv_cross",
            executable = True,
            mandatory = True,
            cfg = "exec",
        ),
        "env": attr.string_dict(
            doc = """
            Environment for compiler actions. `$(REPOSITORY)` expands to the toolchain repository's
            path relative to the execution root.
            """,
        ),
    },
)
