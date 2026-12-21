#include <dlfcn.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <vulkan/vulkan.h>

int main(int argc, char** argv) {
    if (argc != 3) {
        fprintf(stderr, "Expected the KosmicKrisp library and manifest paths\n");
        return 1;
    }

    const char* manifest = getenv("VK_ADD_DRIVER_FILES");
    if (!manifest || !*manifest || strcmp(manifest, argv[2]) != 0) {
        fprintf(stderr, "Expected VULKAN_ENV to add KosmicKrisp at %s\n", argv[2]);
        return 1;
    }

    char library[PATH_MAX];
    if (!realpath(argv[1], library)) {
        perror("Resolving KosmicKrisp library");
        return 1;
    }

    // RTLD_NOLOAD checks whether the driver is resident without loading it ourselves.
    if (dlopen(library, RTLD_NOLOAD | RTLD_LAZY)) {
        fprintf(stderr, "KosmicKrisp was loaded before Vulkan instance creation\n");
        return 1;
    }

    // Stop before physical device enumeration, which needs a Metal 4 GPU.
    VkInstanceCreateInfo info = {.sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO};
    VkInstance instance;
    VkResult result = vkCreateInstance(&info, NULL, &instance);
    void* driver = dlopen(library, RTLD_NOLOAD | RTLD_LAZY);

    // VK_DRIVER_FILES replaces the driver added by VULKAN_ENV.
    const char* override = getenv("VK_DRIVER_FILES");
    if (override) {
        if (driver) {
            fprintf(stderr, "Vulkan loaded KosmicKrisp despite VK_DRIVER_FILES=%s\n", override);
            return 1;
        }
        printf("VK_DRIVER_FILES replaced KosmicKrisp\n");
        return 0;
    }

    if (result != VK_SUCCESS) {
        fprintf(stderr, "vkCreateInstance failed for %s (error %d)\n", manifest, result);
        return 1;
    }

    if (!driver) {
        fprintf(stderr, "Vulkan did not load %s\n", library);
        vkDestroyInstance(instance, NULL);
        return 1;
    }
    printf("Vulkan loaded %s\n", library);
    dlclose(driver);
    vkDestroyInstance(instance, NULL);
    return 0;
}
