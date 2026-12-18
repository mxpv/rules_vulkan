"""
An example how to aggregate information from a group of shaders.

This demonstrates how to use ShaderInfo to build shader databases by:
- Collecting shader metadata (entry points, stages, compilation targets)
- Organizing additional compiler outputs (assembly, reflection, dependencies)
- Creating summary statistics about the shader collection
- Generating a structured JSON database for runtime use
"""

load("@bazel_skylib//lib:paths.bzl", "paths")
load("@rules_pkg//pkg:providers.bzl", "PackageFilesInfo")
load("@rules_vulkan//vulkan:providers.bzl", "ShaderGroupInfo", "ShaderInfo")

def _packaged_shaders(dep):
    if ShaderInfo in dep:
        info = dep[ShaderInfo]
        return [(info.binary.basename, info)]

    # A shader may be packaged under multiple prefixes in nested groups.
    by_binary = {info.binary: info for info in dep[ShaderGroupInfo].list}
    return [
        (dest, by_binary[src])
        for dest, src in dep[PackageFilesInfo].dest_src_map.items()
        if src in by_binary
    ]

def _shader_metadata_impl(ctx):
    shader_database = []
    reflection_files = []
    assembly_files = []
    dependency_files = []

    for dep in ctx.attr.deps:
        for dest, info in _packaged_shaders(dep):
            shader_entry = {
                "entry_point": info.entry,
                "stage": info.stage,
                "target": info.target,
                "defines": info.defines,
                "compiled_shader": [dest],
            }

            # shader_group packages additional outputs alongside the binary.
            optional_outputs = {}
            for field in ["assembly", "reflection", "hash", "depfile"]:
                output = getattr(info, field, None)
                if output:
                    optional_outputs[field] = paths.join(paths.dirname(dest), output.basename)

            if "assembly" in optional_outputs:
                assembly_files.append(optional_outputs["assembly"])
            if "reflection" in optional_outputs:
                reflection_files.append(optional_outputs["reflection"])
            if "depfile" in optional_outputs:
                dependency_files.append(optional_outputs["depfile"])

            if optional_outputs:
                shader_entry["additional_outputs"] = optional_outputs

            shader_database.append(shader_entry)

    # Create summary statistics
    stages_set = {}
    targets_set = {}
    for shader in shader_database:
        if shader["stage"]:
            stages_set[shader["stage"]] = True
        if shader["target"]:
            targets_set[shader["target"]] = True

    summary = {
        "total_shaders": len(shader_database),
        "stages": sorted(stages_set.keys()),
        "targets": sorted(targets_set.keys()),
        "reflection_files_count": len(reflection_files),
        "assembly_files_count": len(assembly_files),
        "dependency_files_count": len(dependency_files),
    }

    metadata = {
        "summary": summary,
        "shaders": shader_database,
        "reflection_files": reflection_files,
        "assembly_files": assembly_files,
        "dependency_files": dependency_files,
    }

    out = ctx.actions.declare_file(ctx.attr.out)
    ctx.actions.write(
        output = out,
        content = json.encode_indent(metadata, indent = "  "),
    )

    return [DefaultInfo(files = depset([out]))]

gather_metadata = rule(
    implementation = _shader_metadata_impl,
    attrs = {
        "out": attr.string(
            mandatory = True,
            doc = "JSON file name to write metadata output",
        ),
        "deps": attr.label_list(
            doc = """
	    List of shader targets to gather metadata from.
	    """,
            providers = [[ShaderInfo], [ShaderGroupInfo, PackageFilesInfo]],
        ),
    },
)
