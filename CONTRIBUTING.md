# Contributing

Pull requests are welcome!

## Before Opening a PR

Please ensure the following checks pass:

1. Tests are passing:
   ```bash
   bazelisk test //...
   ```

2. Formatting is correct:
   ```bash
   bazelisk run //tools:fmt
   ```

3. Lints are passing:
   ```bash
   bazelisk run //tools:lint
   ```

## Updating Vulkan SDK versions

Run `bazelisk run //tools:update_versions` to refresh
`vulkan/private/versions.json` from LunarG. Bazel selects the Python toolchain.
The updater checks each platform's catalog, so it picks up packages added
after a release. It reuses cached checksums and skips unchanged writes.

Run `bazelisk test --build_tests_only //tools:all` to test the updater offline.

## Documentation

Document public APIs in the `.bzl` files. When adding a new symbol, include it in
the `//tools:docs_rules` target in `tools/BUILD`.

Run `bazelisk build //tools:docs` to preview the Markdown in `bazel-bin/tools/index.md`.
GitHub Actions publishes the [API reference](https://mxpv.github.io/rules_vulkan/)
when changes to its inputs land on `main`.

## PR Guidelines

PR title will be included in the changelog, so make sure it clearly communicates the change.

PR body should communicate the intent of the change - what it does and why.
