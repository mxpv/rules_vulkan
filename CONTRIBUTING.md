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
   bazelisk run :fmt
   ```

3. Lints are passing:
   ```bash
   bazelisk run :lint
   ```

## Documentation

Document public APIs in the `.bzl` files. When adding a new symbol, include it in
the `//:docs` target in the root `BUILD` file.

Run `bazelisk build //:docs` to preview the Markdown in `bazel-bin/index.md`.
GitHub Actions publishes the [API reference](https://mxpv.github.io/rules_vulkan/)
when changes to its inputs land on `main`.

## PR Guidelines

PR title will be included in the changelog, so make sure it clearly communicates the change.

PR body should communicate the intent of the change - what it does and why.
