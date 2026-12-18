"""
A rule to group shaders and forward their metadata.
"""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_pkg//pkg:providers.bzl", "PackageFilesInfo")
load("//vulkan:providers.bzl", "ShaderGroupInfo", "ShaderInfo")

def _add_file(src_map, dest, src):
    dest = paths.normalize(dest)
    existing = src_map.get(dest)
    if existing != None and existing != src:
        fail("Shader outputs '{}' and '{}' both map to '{}'. Use distinct output names or pkg_prefix values.".format(
            existing.short_path,
            src.short_path,
            dest,
        ))
    src_map[dest] = src

def _shader_group_impl(ctx):
    all_infos = []
    src_map = {}

    prefix = ctx.attr.pkg_prefix or ""

    for dep in ctx.attr.deps:
        if ShaderInfo in dep:
            all_infos.append(dep[ShaderInfo])
        elif ShaderGroupInfo in dep:
            all_infos.extend(dep[ShaderGroupInfo].list)

        # Recursively merge dest_src_map if dep already provides PackageFilesInfo
        if PackageFilesInfo in dep:
            for dest, src in dep[PackageFilesInfo].dest_src_map.items():
                _add_file(src_map, paths.join(prefix, dest), src)
        else:
            if OutputGroupInfo in dep and hasattr(dep[OutputGroupInfo], "all_files"):
                files = dep[OutputGroupInfo].all_files
            else:
                files = dep[DefaultInfo].files

            for f in files.to_list():
                _add_file(src_map, paths.join(prefix, f.basename), f)

    return [
        DefaultInfo(files = depset(src_map.values())),
        ShaderGroupInfo(list = all_infos),
        PackageFilesInfo(dest_src_map = src_map),
    ]

shader_group = rule(
    implementation = _shader_group_impl,
    doc = """
    `shader_group` is a rule to group multiple shaders together.

    A `filegroup` forwards only files, so the `ShaderInfo` metadata of the shaders it wraps is lost. Bazel does not
    plan to change this, because there is no generic way to merge several providers of the same type (see
    [bazelbuild/bazel#8904](https://github.com/bazelbuild/bazel/issues/8904)). `shader_group` performs that merge
    for shaders, which makes it possible to build shader libraries and databases.

    The rule expects dependencies from shader compiler targets such as `hlsl_shader`, `glsl_shader`, `slang_shader`,
    and `spirv_cross`. Shader groups can also depend on other shader groups, creating hierarchical structures. Each
    `shader_group` accumulates ShaderInfo structures from all its dependencies and returns a ShaderGroupInfo provider
    containing the collected shader information.

    The group collects every output of its shaders: the compiled binary and any secondary outputs that a shader
    declares in its `all_files` output group, such as reflection data, assembly listings, hashes, and depfiles.
    Building the group builds all of these files.

    Common use cases include:
    - Grouping related shaders together (e.g. vertex + fragment shader pair).
    - Building large shader libraries or databases. See the `e2e/smoke` example for implementation details.

    **Example:**

    ```starlark
    load("@rules_vulkan//vulkan:defs.bzl", "hlsl_shader", "glsl_shader", "shader_group")

    hlsl_shader(
        name = "vertex_shader",
        src = "vertex.hlsl",
        entry = "VSMain",
        target = "vs_6_0",
    )

    glsl_shader(
        name = "fragment_shader",
        src = "fragment.glsl",
        stage = "frag",
    )

    shader_group(
        name = "graphics_shaders",
        deps = [
            ":vertex_shader",
            ":fragment_shader",
        ],
        pkg_prefix = "shaders/",
    )
    ```

    **Rules_pkg Integration:**

    The `shader_group` rule integrates with `rules_pkg` for creating shader archives. It always provides
    `PackageFilesInfo`, which `pkg_zip` and other packaging rules consume directly, so it can replace `pkg_files`
    without listing each shader output by hand.

    Each output is placed in the archive under its file name, inside `pkg_prefix` when one is set. Nested groups keep
    the paths of their own package layout, under the outer group's prefix. The build fails if two different files
    map to the same archive path; give the outputs distinct names or use different `pkg_prefix` values.

    ```starlark
    load("@rules_pkg//:pkg.bzl", "pkg_zip")

    pkg_zip(
        name = "shader_database",
        srcs = [":graphics_shaders"],  # All shaders will be placed in shaders/ subdirectory
        out = "shaders.zip",
    )
    ```
    """,
    attrs = {
        "deps": attr.label_list(
            doc = """
            List of shader targets to group together.

            Accepts individual shader targets (HLSL, GLSL, Slang, or spirv_cross) and other `shader_group` targets for
            hierarchical grouping.
            """,
            allow_files = True,
            providers = [[ShaderInfo], [ShaderGroupInfo]],
        ),
        "pkg_prefix": attr.string(
            doc = "Subdirectory for the shader outputs in archives built with `rules_pkg`.",
        ),
    },
    provides = [ShaderGroupInfo, PackageFilesInfo],
)
