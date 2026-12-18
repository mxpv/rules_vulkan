"""
Module extension to manage Vulkan SDKs.
"""

load("//vulkan:defs.bzl", "INSTALL_ATTRS", "install_sdk", "local_sdk")

def _register(generated, name, rule, kwargs):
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
        return
    generated[name] = kwargs
    rule(name = name, **kwargs)

def _vulkan_sdk_impl(ctx):
    generated = {}
    for mod in ctx.modules:
        for tag in mod.tags.toolchain:
            name = tag.name if tag.name else "vulkan_sdk_{}".format(tag.version)
            kwargs = {k: getattr(tag, k) for k in INSTALL_ATTRS}
            _register(generated, name, install_sdk, kwargs)
        for tag in mod.tags.local:
            _register(generated, tag.name, local_sdk, {"path": tag.path, "version": tag.version})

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
