#!/usr/bin/env bash

set -o errexit -o nounset -o pipefail

# Argument provided by reusable workflow caller, see
# https://github.com/bazel-contrib/.github/blob/d197a6427c5435ac22e56e33340dff912bc9334e/.github/workflows/release_ruleset.yaml#L72
TAG=$1

PREFIX="rules_vulkan-${TAG:1}"
ARCHIVE="rules_vulkan-$TAG.tar.gz"

# NB: configuration for 'git archive' is in /.gitattributes
git archive --format=tar --prefix=${PREFIX}/ ${TAG} | gzip > $ARCHIVE

cat << EOF
Requires Bazel 8 or later with Bzlmod. Add to your \`MODULE.bazel\` file:

\`\`\`starlark
bazel_dep(name = "rules_vulkan", version = "${TAG:1}")

vulkan_sdk = use_extension("@rules_vulkan//vulkan:extensions.bzl", "vulkan_sdk")
vulkan_sdk.toolchain(name = "vk_sdk", version = "1.4.370")
use_repo(vulkan_sdk, "vk_sdk")

register_toolchains("@vk_sdk//:all")
\`\`\`

See the [README](https://github.com/mxpv/rules_vulkan/blob/${TAG}/README.md) for usage.

EOF
