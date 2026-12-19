#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <vulkan/vulkan.h>

#ifdef _WIN32
#include <windows.h>

// The Vulkan loader ignores VK_ADD_LAYER_PATH for elevated processes.
// Only skip layer activation if the process token confirms elevation.
// If the token query fails, a missing validation layer still fails the test.
static int is_elevated(void) {
    HANDLE token;
    if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) {
        return 0;
    }
    TOKEN_ELEVATION elevation;
    DWORD size;
    BOOL ok = GetTokenInformation(token, TokenElevation, &elevation, sizeof(elevation), &size);
    CloseHandle(token);
    return ok && elevation.TokenIsElevated;
}
#endif

// Return nonzero if the named file in the SDK layer directory is readable.
// Check the SDK directly because a system-wide layer can mask a missing file.
static int check_layer_file(const char* directory, const char* filename) {
    size_t size = strlen(directory) + strlen(filename) + 2;
    char* path = malloc(size);
    if (!path) {
        return 0;
    }
    snprintf(path, size, "%s/%s", directory, filename);
    FILE* file = fopen(path, "rb");
    if (!file) {
        perror(path);
        free(path);
        return 0;
    }
    fclose(file);
    free(path);
    return 1;
}

int main() {
    const char* layer_path = getenv("VK_ADD_LAYER_PATH");
    if (!layer_path || !*layer_path) {
        fprintf(stderr, "VK_ADD_LAYER_PATH is missing\n");
        return 1;
    }
    if (!check_layer_file(layer_path, "VkLayer_khronos_validation.json")) {
        return 1;
    }
#ifdef _WIN32
    if (!check_layer_file(layer_path, "VkLayer_khronos_validation.dll")) {
        return 1;
    }
#endif

    uint32_t version = 0;
    VkResult res = vkEnumerateInstanceVersion(&version);

    if (res == VK_SUCCESS) {
        printf("Vulkan version: %u.%u.%u\n",
            VK_VERSION_MAJOR(version),
            VK_VERSION_MINOR(version),
            VK_VERSION_PATCH(version));
    } else {
        printf("Failed to query Vulkan version (error %d)\n", res);
        return 1;
    }

    uint32_t layer_count = 0;
    res = vkEnumerateInstanceLayerProperties(&layer_count, NULL);
    if (res != VK_SUCCESS) {
        fprintf(stderr, "Failed to query instance layer count (error %d)\n", res);
        return 1;
    }

    VkLayerProperties* layers = NULL;
    if (layer_count) {
        layers = malloc(layer_count * sizeof(*layers));
        if (!layers) {
            return 1;
        }
        res = vkEnumerateInstanceLayerProperties(&layer_count, layers);
        if (res != VK_SUCCESS) {
            fprintf(stderr, "Failed to enumerate instance layers (error %d)\n", res);
            free(layers);
            return 1;
        }
    }

    printf("Available instance layers (%u):\n", layer_count);
    int has_validation = 0;
    for (uint32_t i = 0; i < layer_count; i++) {
        printf("  %s\n", layers[i].layerName);
        if (strcmp(layers[i].layerName, "VK_LAYER_KHRONOS_validation") == 0) {
            has_validation = 1;
        }
    }
    free(layers);

    if (!has_validation) {
#ifdef _WIN32
        if (is_elevated()) {
            printf("SDK validation files verified. Skipping layer activation in an elevated process.\n");
            return 0;
        }
#endif
        printf("ERROR: VK_LAYER_KHRONOS_validation not found\n");
        return 1;
    }

    VkInstanceCreateInfo create_info = {
        .sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
        .enabledLayerCount = 1,
        .ppEnabledLayerNames = (const char*[]){
            "VK_LAYER_KHRONOS_validation",
        },
    };

#ifdef __APPLE__
    // Portability enumeration is required for MoltenVK on macOS.
    const char* portability_ext = VK_KHR_PORTABILITY_ENUMERATION_EXTENSION_NAME;
    create_info.flags = VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR;
    create_info.enabledExtensionCount = 1;
    create_info.ppEnabledExtensionNames = &portability_ext;
#endif

    VkInstance instance;
    res = vkCreateInstance(&create_info, NULL, &instance);
    if (res != VK_SUCCESS) {
        printf("Failed to create Vulkan instance (error %d)\n", res);
        return 1;
    }

    printf("Vulkan instance created OK\n");
    vkDestroyInstance(instance, NULL);
    return 0;
}
