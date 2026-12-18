"""
Vulkan SDK toolchains
"""

_COMPILERS = ["dxc", "slangc", "glslc", "spirv_cross"]
_TOOLS = _COMPILERS + ["spirv_opt", "spirv_val"]

VulkanInfo = provider(
    doc = """Information about Vulkan SDK""",
    fields = _TOOLS + ["env", "tools", "validator_runfiles"],
)

def _vulkan_toolchain_impl(ctx):
    # Stage runfiles both for launchers and at their exec paths for the
    # dynamic loader. Keep the executable File fields available to consumers.
    tools = {}
    for name in _TOOLS:
        tool = getattr(ctx.attr, name)
        if not tool:
            continue
        info = tool[DefaultInfo]
        tools[name] = [info.files_to_run, info.default_runfiles.files]

    toolchain_info = platform_common.ToolchainInfo(
        info = VulkanInfo(
            validator_runfiles = ctx.attr.spirv_val[DefaultInfo].default_runfiles if ctx.attr.spirv_val else None,
            tools = tools,
            env = {
                key: value.replace("$(REPOSITORY)", ctx.label.workspace_root or ".")
                for key, value in ctx.attr.env.items()
            },
            **{name: getattr(ctx.executable, name) for name in _TOOLS},
        ),
    )

    return [toolchain_info]

vulkan_toolchain = rule(
    implementation = _vulkan_toolchain_impl,
    attrs = dict({
        name: attr.label(
            doc = "Path to {}".format(name),
            executable = True,
            mandatory = name in _COMPILERS,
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
