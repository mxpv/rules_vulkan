"""
Module extension to manage Vulkan SDKs.
"""

load("//vulkan:defs.bzl", "INSTALL_ATTRS", "local_sdk")
load("//vulkan/private:install.bzl", "linked_sdk", "resolve_download")
load("//vulkan/private:sdk_files.bzl", "sdk_files")

def _is_new(generated, name, kwargs):
    """Records a repository. Returns False for an exact duplicate and fails on a conflict."""
    if name in generated:
        if generated[name] != kwargs:
            fail(
                ("Conflicting vulkan_sdk tags resolve to the " +
                 "same repository '{}' but request different attributes:\n" +
                 "  {}\n" +
                 "vs\n" +
                 "  {}\n" +
                 "Give one of the tags a distinct `name` to install both.").format(
                    name,
                    generated[name],
                    kwargs,
                ),
            )
        return False
    generated[name] = kwargs
    return True

def _vulkan_sdk_impl(ctx):
    generated = {}
    for mod in ctx.modules:
        for tag in mod.tags.toolchain:
            name = tag.name if tag.name else "vulkan_sdk_{}".format(tag.version)
            if not _is_new(generated, name, {k: getattr(tag, k) for k in INSTALL_ATTRS}):
                continue

            # The repository name is part of the cache key. Derive it from the download, so that workspaces which
            # name their SDK differently can still share the files.
            download = resolve_download(ctx, tag)
            files = "sdk_files_{}_{}".format(download["version"], hash(repr(download)))
            if _is_new(generated, files, download):
                sdk_files(name = files, **download)
            linked_sdk(
                name = name,
                components = download["components"],
                files = "@{}//:BUILD".format(files),
                windows_skip_runtime = tag.windows_skip_runtime,
            )
        for tag in mod.tags.local:
            kwargs = {"path": tag.path, "version": tag.version}
            if _is_new(generated, tag.name, kwargs):
                local_sdk(name = tag.name, **kwargs)

    return ctx.extension_metadata(
        reproducible = True,
    )

_toolchain_tag = tag_class(
    attrs = dict(INSTALL_ATTRS, **{
        "name": attr.string(
            doc = """
            Optional repository name alias.

            If not specified, will use "vulkan_sdk_{version}".
            """,
        ),
    }),
)

vulkan_sdk = module_extension(
    implementation = _vulkan_sdk_impl,
    doc = """
    Module extension to manage Vulkan SDKs.
    """,
    tag_classes = {
        "local": tag_class(
            doc = "Use an installed Vulkan SDK without downloading or installing components.",
            attrs = {
                "name": attr.string(mandatory = True, doc = "Repository name for the local SDK."),
                "path": attr.string(doc = "Absolute SDK root. Defaults to VULKAN_SDK."),
                "version": attr.string(doc = "Optional required Vulkan header version or exact SDK release."),
            },
        ),
        "toolchain": _toolchain_tag,
    },
    os_dependent = True,
    arch_dependent = True,
)
