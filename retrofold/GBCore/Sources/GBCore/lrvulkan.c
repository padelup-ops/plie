// RetroFold : le rendu matériel de l'hôte libretro, avec Vulkan (voir lrvulkan.h).
// Le cœur reçoit l'interface Vulkan de libretro (libretro_vulkan.h) : une instance, un périphérique et une file,
// créés ici sur le pilote MoltenVK. Il dessine dans sa propre image et la donne avec set_image ; lrvk_read la
// recopie dans un tampon lisible et attend la fin de la copie, donc rien de ce que l'hôte soumet n'est encore en
// cours quand le cœur reprend la main. Pas de surface ni de chaîne d'images : l'app affiche l'image elle-même.
#define VK_NO_PROTOTYPES
#include "libretro.h"
#include "libretro_vulkan.h"
#include "lrvulkan.h"
#include <dlfcn.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

// Every Vulkan function this file calls, looked up by name in the driver.
#define GLOBAL_FUNCTIONS(X) X(vkCreateInstance) X(vkEnumerateInstanceExtensionProperties)
#define INSTANCE_FUNCTIONS(X) \
    X(vkDestroyInstance) X(vkEnumeratePhysicalDevices) X(vkGetPhysicalDeviceProperties) \
    X(vkGetPhysicalDeviceQueueFamilyProperties) X(vkEnumerateDeviceExtensionProperties) X(vkCreateDevice) \
    X(vkGetDeviceProcAddr) X(vkGetPhysicalDeviceMemoryProperties)
#define DEVICE_FUNCTIONS(X) \
    X(vkDestroyDevice) X(vkGetDeviceQueue) X(vkDeviceWaitIdle) X(vkQueueSubmit) X(vkCreateCommandPool) \
    X(vkDestroyCommandPool) X(vkAllocateCommandBuffers) X(vkBeginCommandBuffer) X(vkEndCommandBuffer) \
    X(vkResetCommandBuffer) X(vkCreateFence) X(vkDestroyFence) X(vkWaitForFences) X(vkResetFences) \
    X(vkCreateBuffer) X(vkDestroyBuffer) X(vkGetBufferMemoryRequirements) X(vkAllocateMemory) X(vkFreeMemory) \
    X(vkBindBufferMemory) X(vkMapMemory) X(vkUnmapMemory) X(vkCmdPipelineBarrier) X(vkCmdCopyImageToBuffer)

#define DECLARE(name) static PFN_##name name;
GLOBAL_FUNCTIONS(DECLARE)
INSTANCE_FUNCTIONS(DECLARE)
DEVICE_FUNCTIONS(DECLARE)
#undef DECLARE

enum { MAX_CORE_SEMAPHORES = 8, MAX_CORE_COMMANDS = 8 };

static struct {
    char driver_path[1024];
    void *driver;
    bool driver_failed;
    PFN_vkGetInstanceProcAddr get_instance_proc_addr;

    // What the core asked for.
    struct retro_hw_render_callback render;
    bool requested;
    const struct retro_hw_render_context_negotiation_interface_vulkan *negotiation;

    VkInstance instance;
    VkPhysicalDevice gpu;
    VkDevice device;
    VkQueue queue;
    uint32_t queue_family;
    bool core_made_device;
    struct retro_hw_render_interface_vulkan interface;
    bool alive, stopped, stuck;
    pthread_mutex_t queue_lock;
    // How many times the core has submitted work to the queue (it locks the queue around each submit).
    pthread_mutex_t submit_lock;
    pthread_cond_t submitted;
    uint64_t core_submits, seen_submits;

    // What the core last handed over.
    struct retro_vulkan_image image;
    bool has_image;
    VkSemaphore core_semaphores[MAX_CORE_SEMAPHORES];
    uint32_t core_semaphore_count;
    VkCommandBuffer core_commands[MAX_CORE_COMMANDS];
    uint32_t core_command_count;
    VkSemaphore signal_semaphore;

    // The copy to memory.
    VkCommandPool pool;
    VkCommandBuffer commands;
    VkFence fence;
    VkBuffer buffer;
    VkDeviceMemory memory;
    VkDeviceSize capacity;
    void *mapped;
    bool format_noted;

    uint64_t frames;
    char device_name[VK_MAX_PHYSICAL_DEVICE_NAME_SIZE];
    char error[256];
} vk = {
    .queue_lock = PTHREAD_MUTEX_INITIALIZER, .submit_lock = PTHREAD_MUTEX_INITIALIZER,
    .submitted = PTHREAD_COND_INITIALIZER,
};

static void note(const char *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    fputs("lrvk: ", stderr);
    vfprintf(stderr, format, arguments);
    fputc('\n', stderr);
    va_end(arguments);
}

static bool fail(const char *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    vsnprintf(vk.error, sizeof vk.error, format, arguments);
    va_end(arguments);
    note("%s", vk.error);
    return false;
}

const char *lrvk_error(void) { return vk.error; }
const char *lrvk_device_name(void) { return vk.alive ? vk.device_name : ""; }
uint64_t lrvk_frames(void) { return vk.frames; }
bool lrvk_requested(void) { return vk.requested; }
bool lrvk_alive(void) { return vk.alive; }

void lrvk_set_driver(const char *path) {
    const char *wanted = path ? path : "";
    if (strcmp(wanted, vk.driver_path) == 0) return;
    // A driver that is already open stays open (and stays the driver): one process, one Vulkan driver.
    snprintf(vk.driver_path, sizeof vk.driver_path, "%s", wanted);
    vk.driver_failed = false;
}

static bool load_driver(void) {
    if (vk.driver) return true;
    if (!vk.driver_path[0]) return fail("no Vulkan driver was given");
    if (vk.driver_failed) return fail("the Vulkan driver is not available");
    vk.driver = dlopen(vk.driver_path, RTLD_NOW | RTLD_GLOBAL);
    if (!vk.driver) {
        vk.driver_failed = true;
        return fail("the Vulkan driver did not open: %s", dlerror());
    }
    vk.get_instance_proc_addr = (PFN_vkGetInstanceProcAddr)dlsym(vk.driver, "vkGetInstanceProcAddr");
    if (vk.get_instance_proc_addr) {
#define LOAD(name) name = (PFN_##name)vk.get_instance_proc_addr(VK_NULL_HANDLE, #name);
        GLOBAL_FUNCTIONS(LOAD)
#undef LOAD
    }
    if (!vk.get_instance_proc_addr || !vkCreateInstance || !vkEnumerateInstanceExtensionProperties) {
        dlclose(vk.driver);
        vk.driver = NULL;
        vk.driver_failed = true;
        return fail("the Vulkan driver has no entry points");
    }
    return true;
}

// MARK: - The interface handed to the core

static void RETRO_CALLCONV if_set_image(void *handle, const struct retro_vulkan_image *image, uint32_t count,
                                        const VkSemaphore *semaphores, uint32_t source_queue_family) {
    (void)handle; (void)source_queue_family;
    vk.has_image = image != NULL;
    if (image) vk.image = *image;
    vk.core_semaphore_count = count > MAX_CORE_SEMAPHORES ? MAX_CORE_SEMAPHORES : count;
    for (uint32_t i = 0; i < vk.core_semaphore_count; i++) vk.core_semaphores[i] = semaphores[i];
}

// One frame in flight at most: each copy is finished before the core runs again, so there is one sync index.
static uint32_t RETRO_CALLCONV if_get_sync_index(void *handle) { (void)handle; return 0; }
static uint32_t RETRO_CALLCONV if_get_sync_index_mask(void *handle) { (void)handle; return 1; }
static void RETRO_CALLCONV if_wait_sync_index(void *handle) { (void)handle; }

static void RETRO_CALLCONV if_set_command_buffers(void *handle, uint32_t count, const VkCommandBuffer *commands) {
    (void)handle;
    vk.core_command_count = count > MAX_CORE_COMMANDS ? MAX_CORE_COMMANDS : count;
    for (uint32_t i = 0; i < vk.core_command_count; i++) vk.core_commands[i] = commands[i];
}

static void RETRO_CALLCONV if_lock_queue(void *handle) { (void)handle; pthread_mutex_lock(&vk.queue_lock); }
static void RETRO_CALLCONV if_unlock_queue(void *handle) {
    (void)handle;
    pthread_mutex_unlock(&vk.queue_lock);
    pthread_mutex_lock(&vk.submit_lock);
    vk.core_submits++;
    pthread_cond_signal(&vk.submitted);
    pthread_mutex_unlock(&vk.submit_lock);
}

/// A core may submit its frame from a worker thread, a moment after it has handed the picture over. The copy has
/// to be queued behind that work, so it waits (a little) for the core to have submitted something since the last
/// copy. Past the wait the copy goes ahead: at worst it shows the frame before.
static void wait_for_core_submit(void) {
    struct timespec deadline;
    clock_gettime(CLOCK_REALTIME, &deadline);
    deadline.tv_nsec += 50 * 1000000L;
    if (deadline.tv_nsec >= 1000000000L) { deadline.tv_sec++; deadline.tv_nsec -= 1000000000L; }
    pthread_mutex_lock(&vk.submit_lock);
    while (vk.core_submits == vk.seen_submits)
        if (pthread_cond_timedwait(&vk.submitted, &vk.submit_lock, &deadline) != 0) break;
    vk.seen_submits = vk.core_submits;
    pthread_mutex_unlock(&vk.submit_lock);
}

static void RETRO_CALLCONV if_set_signal_semaphore(void *handle, VkSemaphore semaphore) {
    (void)handle;
    vk.signal_semaphore = semaphore;
}

static uintptr_t RETRO_CALLCONV no_framebuffer(void) { return 0; }
static retro_proc_address_t RETRO_CALLCONV no_proc_address(const char *symbol) { (void)symbol; return NULL; }

int lrvk_environment(unsigned command, void *data) {
    switch (command) {
        case RETRO_ENVIRONMENT_GET_PREFERRED_HW_RENDER:
            if (!load_driver()) { *(unsigned *)data = RETRO_HW_CONTEXT_NONE; return 0; }
            *(unsigned *)data = RETRO_HW_CONTEXT_VULKAN;
            return 1;
        case RETRO_ENVIRONMENT_SET_HW_RENDER: {
            struct retro_hw_render_callback *callback = data;
            if (!callback || callback->context_type != RETRO_HW_CONTEXT_VULKAN || !load_driver()) return 0;
            callback->get_current_framebuffer = no_framebuffer;
            callback->get_proc_address = no_proc_address;
            vk.render = *callback;
            vk.requested = true;
            return 1;
        }
        case RETRO_ENVIRONMENT_GET_HW_RENDER_CONTEXT_NEGOTIATION_INTERFACE_SUPPORT: {
            struct retro_hw_render_context_negotiation_interface *query = data;
            if (!query || query->interface_type != RETRO_HW_RENDER_CONTEXT_NEGOTIATION_INTERFACE_VULKAN) return 0;
            query->interface_version = 1;  // get_application_info, create_device, destroy_device
            return 1;
        }
        case RETRO_ENVIRONMENT_SET_HW_RENDER_CONTEXT_NEGOTIATION_INTERFACE: {
            const struct retro_hw_render_context_negotiation_interface *base = data;
            if (!base || base->interface_type != RETRO_HW_RENDER_CONTEXT_NEGOTIATION_INTERFACE_VULKAN) return 0;
            vk.negotiation = data;
            return 1;
        }
        case RETRO_ENVIRONMENT_GET_HW_RENDER_INTERFACE:
            if (!vk.alive) return 0;
            *(const struct retro_hw_render_interface **)data = (const struct retro_hw_render_interface *)&vk.interface;
            return 1;
        default:
            return -1;
    }
}

// MARK: - Instance and device

static bool has_extension(const VkExtensionProperties *list, uint32_t count, const char *name) {
    for (uint32_t i = 0; i < count; i++) if (strcmp(list[i].extensionName, name) == 0) return true;
    return false;
}

static bool create_instance(void) {
    static VkExtensionProperties available[256];
    uint32_t available_count = 256;
    vkEnumerateInstanceExtensionProperties(NULL, &available_count, available);

    // The surface extensions are on because the core asks its device for the swapchain extension, which needs
    // them on the instance; nothing here makes a surface.
    static const char *const wanted[] = {
        "VK_KHR_surface", "VK_EXT_metal_surface", "VK_KHR_get_physical_device_properties2",
        "VK_KHR_get_surface_capabilities2", "VK_EXT_swapchain_colorspace", "VK_KHR_portability_enumeration",
    };
    const char *enabled[8];
    uint32_t enabled_count = 0;
    bool portability = false;
    for (size_t i = 0; i < sizeof wanted / sizeof *wanted; i++) {
        if (!has_extension(available, available_count, wanted[i])) continue;
        enabled[enabled_count++] = wanted[i];
        if (strcmp(wanted[i], "VK_KHR_portability_enumeration") == 0) portability = true;
    }

    VkApplicationInfo fallback = {
        .sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .pApplicationName = "RetroFold", .pEngineName = "RetroFold",
        .apiVersion = VK_API_VERSION_1_1,
    };
    const VkApplicationInfo *application = NULL;
    if (vk.negotiation && vk.negotiation->get_application_info) application = vk.negotiation->get_application_info();
    if (!application) application = &fallback;

    VkInstanceCreateInfo info = {
        .sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO,
        .flags = portability ? VK_INSTANCE_CREATE_ENUMERATE_PORTABILITY_BIT_KHR : 0,
        .pApplicationInfo = application,
        .enabledExtensionCount = enabled_count, .ppEnabledExtensionNames = enabled,
    };
    VkResult result = vkCreateInstance(&info, NULL, &vk.instance);
    if (result != VK_SUCCESS) { vk.instance = VK_NULL_HANDLE; return fail("vkCreateInstance failed (%d)", (int)result); }
#define LOAD(name) name = (PFN_##name)vk.get_instance_proc_addr(vk.instance, #name);
    INSTANCE_FUNCTIONS(LOAD)
#undef LOAD
    if (!vkEnumeratePhysicalDevices || !vkCreateDevice || !vkGetDeviceProcAddr) return fail("the Vulkan instance has no entry points");
    return true;
}

/// The device for a core that has no negotiation interface (or whose own attempt failed).
static bool create_own_device(void) {
    VkQueueFamilyProperties families[16];
    uint32_t family_count = 16;
    vkGetPhysicalDeviceQueueFamilyProperties(vk.gpu, &family_count, families);
    uint32_t family = UINT32_MAX;
    for (uint32_t i = 0; i < family_count && family == UINT32_MAX; i++)
        if (families[i].queueFlags & VK_QUEUE_GRAPHICS_BIT) family = i;
    if (family == UINT32_MAX) return fail("no graphics queue");

    static VkExtensionProperties available[512];
    uint32_t available_count = 512;
    vkEnumerateDeviceExtensionProperties(vk.gpu, NULL, &available_count, available);
    const char *enabled[2];
    uint32_t enabled_count = 0;
    if (has_extension(available, available_count, "VK_KHR_swapchain")) enabled[enabled_count++] = "VK_KHR_swapchain";
    if (has_extension(available, available_count, "VK_KHR_portability_subset")) enabled[enabled_count++] = "VK_KHR_portability_subset";

    float priority = 1;
    VkDeviceQueueCreateInfo queue = {
        .sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueFamilyIndex = family, .queueCount = 1,
        .pQueuePriorities = &priority,
    };
    VkDeviceCreateInfo info = {
        .sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .queueCreateInfoCount = 1, .pQueueCreateInfos = &queue,
        .enabledExtensionCount = enabled_count, .ppEnabledExtensionNames = enabled,
    };
    VkResult result = vkCreateDevice(vk.gpu, &info, NULL, &vk.device);
    if (result != VK_SUCCESS) { vk.device = VK_NULL_HANDLE; return fail("vkCreateDevice failed (%d)", (int)result); }
    PFN_vkGetDeviceQueue get_queue = (PFN_vkGetDeviceQueue)vkGetDeviceProcAddr(vk.device, "vkGetDeviceQueue");
    get_queue(vk.device, family, 0, &vk.queue);
    vk.queue_family = family;
    return true;
}

static bool create_device(void) {
    VkPhysicalDevice gpus[4];
    uint32_t gpu_count = 4;
    vkEnumeratePhysicalDevices(vk.instance, &gpu_count, gpus);
    if (gpu_count == 0) return fail("no Vulkan device");
    vk.gpu = gpus[0];

    vk.core_made_device = false;
    if (vk.negotiation && vk.negotiation->create_device) {
        static const VkPhysicalDeviceFeatures features;  // nothing beyond what the core enables for itself
        struct retro_vulkan_context context = { 0 };
        bool created = vk.negotiation->create_device(&context, vk.instance, vk.gpu, VK_NULL_HANDLE,
                                                     vk.get_instance_proc_addr, NULL, 0, NULL, 0, &features);
        if (created && context.device && context.queue) {
            vk.gpu = context.gpu ? context.gpu : vk.gpu;
            vk.device = context.device;
            vk.queue = context.queue;
            vk.queue_family = context.queue_family_index;
            vk.core_made_device = true;
        } else {
            note("the core's create_device failed; making a default device");
        }
    }
    if (!vk.device && !create_own_device()) return false;

#define LOAD(name) name = (PFN_##name)vkGetDeviceProcAddr(vk.device, #name);
    DEVICE_FUNCTIONS(LOAD)
#undef LOAD
    if (!vkQueueSubmit || !vkCreateCommandPool || !vkCmdCopyImageToBuffer) return fail("the Vulkan device has no entry points");

    VkPhysicalDeviceProperties properties;
    vkGetPhysicalDeviceProperties(vk.gpu, &properties);
    snprintf(vk.device_name, sizeof vk.device_name, "%s", properties.deviceName);
    note("device \"%s\", Vulkan %u.%u.%u, queue family %u, made by %s", properties.deviceName,
         VK_VERSION_MAJOR(properties.apiVersion), VK_VERSION_MINOR(properties.apiVersion),
         VK_VERSION_PATCH(properties.apiVersion), vk.queue_family, vk.core_made_device ? "the core" : "the host");
    return true;
}

static bool create_copy_objects(void) {
    VkCommandPoolCreateInfo pool = {
        .sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO, .flags = VK_COMMAND_POOL_CREATE_RESET_COMMAND_BUFFER_BIT,
        .queueFamilyIndex = vk.queue_family,
    };
    if (vkCreateCommandPool(vk.device, &pool, NULL, &vk.pool) != VK_SUCCESS) return fail("no command pool");
    VkCommandBufferAllocateInfo allocate = {
        .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = vk.pool,
        .level = VK_COMMAND_BUFFER_LEVEL_PRIMARY, .commandBufferCount = 1,
    };
    if (vkAllocateCommandBuffers(vk.device, &allocate, &vk.commands) != VK_SUCCESS) return fail("no command buffer");
    VkFenceCreateInfo fence = { .sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO };
    if (vkCreateFence(vk.device, &fence, NULL, &vk.fence) != VK_SUCCESS) return fail("no fence");
    return true;
}

static void destroy_copy_buffer(void) {
    if (vk.mapped) vkUnmapMemory(vk.device, vk.memory);
    if (vk.buffer) vkDestroyBuffer(vk.device, vk.buffer, NULL);
    if (vk.memory) vkFreeMemory(vk.device, vk.memory, NULL);
    vk.mapped = NULL;
    vk.buffer = VK_NULL_HANDLE;
    vk.memory = VK_NULL_HANDLE;
    vk.capacity = 0;
}

/// A buffer the CPU can read, large enough for one picture. It is only used by copies that have finished.
static bool ensure_copy_buffer(VkDeviceSize size) {
    if (vk.buffer && vk.capacity >= size) return true;
    destroy_copy_buffer();
    VkBufferCreateInfo info = {
        .sType = VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO, .size = size, .usage = VK_BUFFER_USAGE_TRANSFER_DST_BIT,
        .sharingMode = VK_SHARING_MODE_EXCLUSIVE,
    };
    if (vkCreateBuffer(vk.device, &info, NULL, &vk.buffer) != VK_SUCCESS) { vk.buffer = VK_NULL_HANDLE; return false; }
    VkMemoryRequirements needs;
    vkGetBufferMemoryRequirements(vk.device, vk.buffer, &needs);
    VkPhysicalDeviceMemoryProperties memory;
    vkGetPhysicalDeviceMemoryProperties(vk.gpu, &memory);
    const VkMemoryPropertyFlags wanted = VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
    uint32_t type = UINT32_MAX;
    for (uint32_t i = 0; i < memory.memoryTypeCount && type == UINT32_MAX; i++)
        if ((needs.memoryTypeBits & (1u << i)) && (memory.memoryTypes[i].propertyFlags & wanted) == wanted) type = i;
    VkMemoryAllocateInfo allocate = {
        .sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = needs.size, .memoryTypeIndex = type,
    };
    if (type == UINT32_MAX || vkAllocateMemory(vk.device, &allocate, NULL, &vk.memory) != VK_SUCCESS) {
        vk.memory = VK_NULL_HANDLE;
        destroy_copy_buffer();
        return false;
    }
    if (vkBindBufferMemory(vk.device, vk.buffer, vk.memory, 0) != VK_SUCCESS ||
        vkMapMemory(vk.device, vk.memory, 0, VK_WHOLE_SIZE, 0, &vk.mapped) != VK_SUCCESS) {
        vk.mapped = NULL;
        destroy_copy_buffer();
        return false;
    }
    vk.capacity = size;
    return true;
}

bool lrvk_start(void) {
    vk.error[0] = 0;
    if (!vk.requested) return fail("the core did not ask for a Vulkan context");
    if (!load_driver()) return false;
    if (!create_instance() || !create_device() || !create_copy_objects()) return false;

    vk.interface = (struct retro_hw_render_interface_vulkan){
        .interface_type = RETRO_HW_RENDER_INTERFACE_VULKAN, .interface_version = RETRO_HW_RENDER_INTERFACE_VULKAN_VERSION,
        .handle = &vk, .instance = vk.instance, .gpu = vk.gpu, .device = vk.device,
        .get_device_proc_addr = vkGetDeviceProcAddr, .get_instance_proc_addr = vk.get_instance_proc_addr,
        .queue = vk.queue, .queue_index = vk.queue_family,
        .set_image = if_set_image, .get_sync_index = if_get_sync_index, .get_sync_index_mask = if_get_sync_index_mask,
        .set_command_buffers = if_set_command_buffers, .wait_sync_index = if_wait_sync_index,
        .lock_queue = if_lock_queue, .unlock_queue = if_unlock_queue, .set_signal_semaphore = if_set_signal_semaphore,
    };
    vk.alive = true;
    vk.stopped = false;
    vk.stuck = false;
    vk.has_image = false;
    vk.frames = 0;
    vk.core_submits = vk.seen_submits = 0;
    if (vk.render.context_reset) vk.render.context_reset();
    return true;
}

static void barrier(VkImage image, const VkImageSubresourceRange *range, VkImageLayout from, VkImageLayout to,
                    VkAccessFlags source, VkAccessFlags destination) {
    VkImageMemoryBarrier change = {
        .sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER, .srcAccessMask = source, .dstAccessMask = destination,
        .oldLayout = from, .newLayout = to, .srcQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED,
        .dstQueueFamilyIndex = VK_QUEUE_FAMILY_IGNORED, .image = image, .subresourceRange = *range,
    };
    vkCmdPipelineBarrier(vk.commands, VK_PIPELINE_STAGE_ALL_COMMANDS_BIT, VK_PIPELINE_STAGE_ALL_COMMANDS_BIT, 0,
                         0, NULL, 0, NULL, 1, &change);
}

bool lrvk_read(unsigned width, unsigned height, uint32_t *rgba) {
    if (!vk.alive || vk.stopped || vk.stuck || !vk.has_image || !rgba || width == 0 || height == 0) return false;
    VkImage image = vk.image.create_info.image;
    if (!image) return false;
    size_t size = (size_t)width * height * 4;
    if (!ensure_copy_buffer(size)) return false;

    if (vk.core_command_count == 0) wait_for_core_submit();
    VkImageLayout layout = vk.image.image_layout;
    VkImageSubresourceRange range = {
        VK_IMAGE_ASPECT_COLOR_BIT, vk.image.create_info.subresourceRange.baseMipLevel, 1,
        vk.image.create_info.subresourceRange.baseArrayLayer, 1,
    };
    vkResetCommandBuffer(vk.commands, 0);
    VkCommandBufferBeginInfo begin = {
        .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO, .flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT,
    };
    if (vkBeginCommandBuffer(vk.commands, &begin) != VK_SUCCESS) return false;
    barrier(image, &range, layout, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, VK_ACCESS_MEMORY_WRITE_BIT, VK_ACCESS_TRANSFER_READ_BIT);
    VkBufferImageCopy region = {
        .imageSubresource = { VK_IMAGE_ASPECT_COLOR_BIT, range.baseMipLevel, range.baseArrayLayer, 1 },
        .imageExtent = { width, height, 1 },
    };
    vkCmdCopyImageToBuffer(vk.commands, image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, vk.buffer, 1, &region);
    barrier(image, &range, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, layout, VK_ACCESS_TRANSFER_READ_BIT, VK_ACCESS_MEMORY_READ_BIT);
    if (vkEndCommandBuffer(vk.commands) != VK_SUCCESS) return false;

    // The core's own command buffers for this frame, if it gave any, go first, then the copy.
    VkCommandBuffer batch[MAX_CORE_COMMANDS + 1];
    uint32_t batch_count = 0;
    for (uint32_t i = 0; i < vk.core_command_count; i++) batch[batch_count++] = vk.core_commands[i];
    batch[batch_count++] = vk.commands;
    vk.core_command_count = 0;
    VkPipelineStageFlags stages[MAX_CORE_SEMAPHORES];
    for (uint32_t i = 0; i < vk.core_semaphore_count; i++) stages[i] = VK_PIPELINE_STAGE_ALL_COMMANDS_BIT;
    VkSubmitInfo submit = {
        .sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .waitSemaphoreCount = vk.core_semaphore_count,
        .pWaitSemaphores = vk.core_semaphores, .pWaitDstStageMask = stages,
        .commandBufferCount = batch_count, .pCommandBuffers = batch,
        .signalSemaphoreCount = vk.signal_semaphore ? 1 : 0, .pSignalSemaphores = &vk.signal_semaphore,
    };
    pthread_mutex_lock(&vk.queue_lock);
    VkResult result = vkQueueSubmit(vk.queue, 1, &submit, vk.fence);
    pthread_mutex_unlock(&vk.queue_lock);
    vk.core_semaphore_count = 0;
    vk.signal_semaphore = VK_NULL_HANDLE;
    if (result != VK_SUCCESS) { vk.stuck = true; return fail("the picture copy was refused (%d)", (int)result); }
    result = vkWaitForFences(vk.device, 1, &vk.fence, VK_TRUE, 5000000000ull);
    if (result != VK_SUCCESS) { vk.stuck = true; return fail("the picture copy did not finish (%d)", (int)result); }
    vkResetFences(vk.device, 1, &vk.fence);

    const uint8_t *source = vk.mapped;
    VkFormat format = vk.image.create_info.format;
    if (format == VK_FORMAT_B8G8R8A8_UNORM || format == VK_FORMAT_B8G8R8A8_SRGB) {
        uint8_t *destination = (uint8_t *)rgba;
        for (size_t i = 0; i < size; i += 4) {
            destination[i] = source[i + 2];
            destination[i + 1] = source[i + 1];
            destination[i + 2] = source[i];
            destination[i + 3] = 0xFF;
        }
    } else {
        if (!vk.format_noted && format != VK_FORMAT_R8G8B8A8_UNORM && format != VK_FORMAT_R8G8B8A8_SRGB &&
            format != VK_FORMAT_A8B8G8R8_UNORM_PACK32 && format != VK_FORMAT_A8B8G8R8_SRGB_PACK32) {
            vk.format_noted = true;
            note("picture format %d is read as R8G8B8A8", (int)format);
        }
        memcpy(rgba, source, size);
    }
    vk.frames++;
    return true;
}

void lrvk_stop(void) {
    if (!vk.alive || vk.stopped) return;
    vk.stopped = true;
    vk.has_image = false;
    if (vk.render.context_destroy) vk.render.context_destroy();
}

void lrvk_destroy(void) {
    if (vk.device) {
        pthread_mutex_lock(&vk.queue_lock);
        if (vkDeviceWaitIdle) vkDeviceWaitIdle(vk.device);
        pthread_mutex_unlock(&vk.queue_lock);
        destroy_copy_buffer();
        if (vk.fence) vkDestroyFence(vk.device, vk.fence, NULL);
        if (vk.pool) vkDestroyCommandPool(vk.device, vk.pool, NULL);
        if (vk.core_made_device && vk.negotiation && vk.negotiation->destroy_device) vk.negotiation->destroy_device();
        vkDestroyDevice(vk.device, NULL);
    }
    if (vk.instance && vkDestroyInstance) vkDestroyInstance(vk.instance, NULL);
    vk.fence = VK_NULL_HANDLE;
    vk.pool = VK_NULL_HANDLE;
    vk.commands = VK_NULL_HANDLE;
    vk.device = VK_NULL_HANDLE;
    vk.queue = VK_NULL_HANDLE;
    vk.gpu = VK_NULL_HANDLE;
    vk.instance = VK_NULL_HANDLE;
    vk.alive = vk.stopped = vk.stuck = false;
    vk.has_image = false;
    vk.requested = false;
    vk.negotiation = NULL;
    vk.core_made_device = false;
    vk.core_semaphore_count = vk.core_command_count = 0;
    vk.signal_semaphore = VK_NULL_HANDLE;
    vk.format_noted = false;
    vk.error[0] = 0;
    memset(&vk.render, 0, sizeof vk.render);
}
