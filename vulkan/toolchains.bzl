"""
Vulkan SDK toolchains
"""

VulkanInfo = provider(
    doc = """Information about Vulkan SDK""",
    fields = ["dxc", "slangc", "glslc", "spirv_cross", "env", "tools"],
)

_TOOLS = ["dxc", "slangc", "glslc", "spirv_cross"]

def _vulkan_toolchain_impl(ctx):
    # Stage runfiles both for launchers and at their exec paths for the
    # dynamic loader. Keep the executable File fields available to consumers.
    tools = {}
    for name in _TOOLS:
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
    attrs = dict({
        name: attr.label(
            doc = "Path to {}".format(name),
            executable = True,
            mandatory = True,
            cfg = "exec",
        )
        for name in _TOOLS
    }, **{
        "env": attr.string_dict(
            doc = """
            Environment for compiler actions. `$(REPOSITORY)` expands to the toolchain repository's
            path relative to the execution root.
            """,
        ),
    }),
)
