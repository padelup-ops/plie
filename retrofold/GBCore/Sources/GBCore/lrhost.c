// RetroFold : un hôte libretro minimal pour la Game Pak. Le cœur (un framework de l'app) est ouvert avec dlopen ;
// ses fonctions retro_* sont prises avec dlsym, donc deux cœurs ne se gênent pas. Un seul cœur tourne à la fois.
#include "gbcore.h"
#include "libretro.h"
#include "lrvulkan.h"
#include <dlfcn.h>
#include <fcntl.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#define LR_RING (1 << 15)

static struct {
    void *lib;
    void (*init)(void);
    void (*deinit)(void);
    void (*set_environment)(retro_environment_t);
    void (*set_video_refresh)(retro_video_refresh_t);
    void (*set_audio_sample)(retro_audio_sample_t);
    void (*set_audio_sample_batch)(retro_audio_sample_batch_t);
    void (*set_input_poll)(retro_input_poll_t);
    void (*set_input_state)(retro_input_state_t);
    void (*get_system_info)(struct retro_system_info *);
    void (*get_system_av_info)(struct retro_system_av_info *);
    void (*set_controller_port_device)(unsigned, unsigned);
    void (*run)(void);
    bool (*load_game)(const struct retro_game_info *);
    void (*unload_game)(void);
    size_t (*serialize_size)(void);
    bool (*serialize)(void *, size_t);
    bool (*unserialize)(const void *, size_t);
    void *(*get_memory_data)(unsigned);
    size_t (*get_memory_size)(unsigned);
    void (*cheat_reset)(void);
    void (*cheat_set)(unsigned, bool, const char *);
    bool loaded;
    int format;  // RETRO_PIXEL_FORMAT_*
    double fps, rate, aspect;
    uint32_t *pixels;
    int width, height, capacity;
    int16_t ring[LR_RING * 2];
    _Atomic size_t wpos, rpos;
    uint32_t buttons;
    int px, py, pressed;
    int16_t analog[2][2];  // left / right stick, x / y
    char system_dir[1024], save_dir[1024];
    char error[256];
    void *rom_map;
    size_t rom_size;
    char rom_path[1024];
    // Hardware rendering (lrvulkan.c): off for this core once it has failed, and the sign of a game the core
    // could not start in its context_reset (it then sends empty frames).
    bool hw_off, hw_nogame;
    unsigned messages;  // what the core asked to show on screen so far (a game it can't open is one)
} lr;

const char *lr_error(void) { return lr.error; }

// Core options. The core lists its options and their values (SET_VARIABLES, or the newer SET_CORE_OPTIONS_V2);
// RetroFold sets a few by name (lr_set_option) and answers GET_VARIABLE with the core's own spelling of the value
// whose name or label matches. Options it doesn't set keep the core's default (GET_VARIABLE answers false).
#define LR_OPTS 128
#define LR_VALS 48
static struct {
    char key[64];
    char values[LR_VALS][64];
    char labels[LR_VALS][64];
    int count;
} lr_defs[LR_OPTS];
static int lr_def_count;
static struct { char key[64]; char want[64]; } lr_wants[32];
static int lr_want_count;
// The value an option takes when hardware rendering isn't available (lr_set_hw_fallback).
static struct { char key[64]; char want[64]; } lr_fallbacks[4];
static int lr_fallback_count;

static void def_add(const char *key, const char *value, const char *label) {
    if (!key || !value) return;
    int i = 0;
    while (i < lr_def_count && strcmp(lr_defs[i].key, key) != 0) i++;
    if (i == lr_def_count) {
        if (lr_def_count == LR_OPTS) return;
        lr_def_count++;
        snprintf(lr_defs[i].key, sizeof lr_defs[i].key, "%s", key);
        lr_defs[i].count = 0;
    }
    int n = lr_defs[i].count;
    if (n == LR_VALS) return;
    snprintf(lr_defs[i].values[n], 64, "%s", value);
    snprintf(lr_defs[i].labels[n], 64, "%s", label ? label : value);
    lr_defs[i].count = n + 1;
}

// "Description; value1|value2|value3"
static void def_add_legacy(const char *key, const char *spec) {
    const char *p = spec ? strstr(spec, "; ") : NULL;
    if (!p) return;
    p += 2;
    while (*p) {
        const char *bar = strchr(p, '|');
        size_t len = bar ? (size_t)(bar - p) : strlen(p);
        char v[64];
        if (len >= sizeof v) len = sizeof v - 1;
        memcpy(v, p, len);
        v[len] = 0;
        def_add(key, v, v);
        if (!bar) break;
        p = bar + 1;
    }
}

static const char *option_value(const char *key) {
    const char *want = NULL;
    if (lr.hw_off)
        for (int f = 0; f < lr_fallback_count && !want; f++)
            if (strcmp(lr_fallbacks[f].key, key) == 0) want = lr_fallbacks[f].want;
    for (int w = 0; w < lr_want_count && !want; w++)
        if (strcmp(lr_wants[w].key, key) == 0) want = lr_wants[w].want;
    if (!want) return NULL;
    for (int i = 0; i < lr_def_count; i++) {
        if (strcmp(lr_defs[i].key, key) != 0) continue;
        for (int n = 0; n < lr_defs[i].count; n++)
            if (strcasecmp(lr_defs[i].values[n], want) == 0) return lr_defs[i].values[n];
        for (int n = 0; n < lr_defs[i].count; n++)
            if (strcasecmp(lr_defs[i].labels[n], want) == 0) return lr_defs[i].values[n];
    }
    return NULL;  // not a value this core knows: its default
}

void lr_clear_options(void) { lr_want_count = 0; lr_fallback_count = 0; }

void lr_set_hw_fallback(const char *key, const char *value) {
    if (lr_fallback_count == 4) return;
    snprintf(lr_fallbacks[lr_fallback_count].key, 64, "%s", key);
    snprintf(lr_fallbacks[lr_fallback_count].want, 64, "%s", value);
    lr_fallback_count++;
}

void lr_set_vulkan_driver(const char *path) { lrvk_set_driver(path); }
const char *lr_hw_device(void) { return lrvk_device_name(); }
unsigned long long lr_hw_frames(void) { return lrvk_frames(); }

void lr_set_option(const char *key, const char *value) {
    for (int w = 0; w < lr_want_count; w++)
        if (strcmp(lr_wants[w].key, key) == 0) { snprintf(lr_wants[w].want, 64, "%s", value); return; }
    if (lr_want_count == 32) return;
    snprintf(lr_wants[lr_want_count].key, 64, "%s", key);
    snprintf(lr_wants[lr_want_count].want, 64, "%s", value);
    lr_want_count++;
}

static void lr_log(enum retro_log_level level, const char *fmt, ...) {
    if (level < RETRO_LOG_WARN) return;
    va_list ap;
    va_start(ap, fmt);
    vfprintf(stderr, fmt, ap);
    va_end(ap);
}

static bool environment(unsigned cmd, void *data) {
    if (!lr.hw_off) {
        int hw = lrvk_environment(cmd, data);
        if (hw >= 0) return hw != 0;
    }
    switch (cmd) {
        case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT: {
            int f = *(const enum retro_pixel_format *)data;
            if (f == RETRO_PIXEL_FORMAT_XRGB8888 || f == RETRO_PIXEL_FORMAT_RGB565 || f == RETRO_PIXEL_FORMAT_0RGB1555) {
                lr.format = f;
                return true;
            }
            return false;
        }
        case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY:
            *(const char **)data = lr.system_dir;
            return true;
        case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:
            *(const char **)data = lr.save_dir;
            return true;
        case RETRO_ENVIRONMENT_GET_CORE_ASSETS_DIRECTORY:
            *(const char **)data = lr.system_dir;
            return true;
        case RETRO_ENVIRONMENT_GET_LOG_INTERFACE:
            ((struct retro_log_callback *)data)->log = lr_log;
            return true;
        case RETRO_ENVIRONMENT_GET_CAN_DUPE:
            *(bool *)data = true;
            return true;
        case RETRO_ENVIRONMENT_GET_LANGUAGE:
            *(unsigned *)data = RETRO_LANGUAGE_ENGLISH;
            return true;
        case RETRO_ENVIRONMENT_GET_INPUT_BITMASKS:
            return true;
        case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:
            *(bool *)data = false;
            return true;
        case RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION:
            // 2 when RetroFold sets options for this core (it then gives values and labels), else 0 as before.
            *(unsigned *)data = lr_want_count > 0 ? 2 : 0;
            return true;
        case RETRO_ENVIRONMENT_SET_GEOMETRY: {
            const struct retro_game_geometry *g = data;
            if (g && g->aspect_ratio > 0) lr.aspect = g->aspect_ratio;
            return true;
        }
        case RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO: {
            const struct retro_system_av_info *av = data;
            if (av && av->geometry.aspect_ratio > 0) lr.aspect = av->geometry.aspect_ratio;
            return true;
        }
        case RETRO_ENVIRONMENT_SET_VARIABLES: {
            for (const struct retro_variable *v = data; v && v->key; v++) def_add_legacy(v->key, v->value);
            return true;
        }
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2:
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2_INTL: {
            const struct retro_core_options_v2 *o = cmd == RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2
                ? data : (data ? ((const struct retro_core_options_v2_intl *)data)->us : NULL);
            if (!o || !o->definitions) return false;
            for (const struct retro_core_option_v2_definition *d = o->definitions; d->key; d++)
                for (int n = 0; n < RETRO_NUM_CORE_OPTION_VALUES_MAX && d->values[n].value; n++)
                    def_add(d->key, d->values[n].value, d->values[n].label);
            return true;
        }
        case RETRO_ENVIRONMENT_GET_VARIABLE: {
            struct retro_variable *v = data;
            if (!v || !v->key) return false;
            const char *value = option_value(v->key);
            if (!value) return false;
            v->value = value;
            return true;
        }
        case RETRO_ENVIRONMENT_SET_MESSAGE: {
            const struct retro_message *m = data;
            lr.messages++;
            if (m && m->msg) fprintf(stderr, "lrhost: the core says: %s\n", m->msg);
            return true;
        }
        case RETRO_ENVIRONMENT_SET_PERFORMANCE_LEVEL:
        case RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS:
        case RETRO_ENVIRONMENT_SET_CONTROLLER_INFO:
        case RETRO_ENVIRONMENT_SET_SUPPORT_ACHIEVEMENTS:
        case RETRO_ENVIRONMENT_SET_SERIALIZATION_QUIRKS:
        case RETRO_ENVIRONMENT_SET_MEMORY_MAPS:
        case RETRO_ENVIRONMENT_SET_SUBSYSTEM_INFO:
        case RETRO_ENVIRONMENT_SET_CONTENT_INFO_OVERRIDE:
            return true;
        default:
            return false;
    }
}

static void ensure_capacity(int w, int h) {
    if (w * h > lr.capacity) {
        free(lr.pixels);
        lr.capacity = w * h;
        lr.pixels = calloc((size_t)lr.capacity, 4);
    }
}

static void video(const void *data, unsigned w, unsigned h, size_t pitch) {
    if (data == RETRO_HW_FRAME_BUFFER_VALID) {
        // The core drew with Vulkan into its own image: copy it here.
        if (!lrvk_alive() || w == 0 || h == 0) return;
        ensure_capacity((int)w, (int)h);
        if (lr.pixels && lrvk_read(w, h, lr.pixels)) {
            lr.width = (int)w;
            lr.height = (int)h;
        }
        return;
    }
    if (!data && w == 0 && h == 0 && lrvk_alive() && lrvk_frames() == 0) lr.hw_nogame = true;
    if (!data || w == 0 || h == 0) return;
    ensure_capacity((int)w, (int)h);
    if (!lr.pixels) return;
    for (unsigned y = 0; y < h; y++) {
        uint32_t *dst = lr.pixels + (size_t)y * w;
        const uint8_t *row = (const uint8_t *)data + y * pitch;
        if (lr.format == RETRO_PIXEL_FORMAT_XRGB8888) {
            const uint32_t *src = (const uint32_t *)row;
            for (unsigned x = 0; x < w; x++) {
                uint32_t c = src[x];
                dst[x] = ((c >> 16) & 0xFF) | (c & 0xFF00) | ((c & 0xFF) << 16) | 0xFF000000u;
            }
        } else {
            const uint16_t *src = (const uint16_t *)row;
            for (unsigned x = 0; x < w; x++) {
                uint16_t c = src[x];
                uint32_t r, g, b;
                if (lr.format == RETRO_PIXEL_FORMAT_RGB565) {
                    r = (c >> 11) & 0x1F; g = (c >> 5) & 0x3F; b = c & 0x1F;
                    r = (r << 3) | (r >> 2); g = (g << 2) | (g >> 4); b = (b << 3) | (b >> 2);
                } else {
                    r = (c >> 10) & 0x1F; g = (c >> 5) & 0x1F; b = c & 0x1F;
                    r = (r << 3) | (r >> 2); g = (g << 3) | (g >> 2); b = (b << 3) | (b >> 2);
                }
                dst[x] = r | (g << 8) | (b << 16) | 0xFF000000u;
            }
        }
    }
    lr.width = (int)w;
    lr.height = (int)h;
}

static size_t audio_batch(const int16_t *data, size_t frames) {
    size_t w = atomic_load_explicit(&lr.wpos, memory_order_relaxed);
    size_t r = atomic_load_explicit(&lr.rpos, memory_order_acquire);
    for (size_t i = 0; i < frames; i++) {
        if (w - r >= LR_RING) break;
        size_t j = (w % LR_RING) * 2;
        lr.ring[j] = data[i * 2];
        lr.ring[j + 1] = data[i * 2 + 1];
        w++;
    }
    atomic_store_explicit(&lr.wpos, w, memory_order_release);
    return frames;
}

static void audio_sample(int16_t l, int16_t r) {
    int16_t s[2] = { l, r };
    audio_batch(s, 1);
}

static void input_poll(void) {}

static int16_t input_state(unsigned port, unsigned device, unsigned index, unsigned id) {
    if (port != 0) return 0;
    if (device == RETRO_DEVICE_JOYPAD) {
        if (id == RETRO_DEVICE_ID_JOYPAD_MASK) return (int16_t)lr.buttons;
        return (lr.buttons >> id) & 1;
    }
    if (device == RETRO_DEVICE_ANALOG && index < 2 && id < 2) return lr.analog[index][id];
    if (device == RETRO_DEVICE_POINTER) {
        if (lr.width == 0 || lr.height == 0) return 0;
        switch (id) {
            case RETRO_DEVICE_ID_POINTER_X: return (int16_t)((lr.px * 0xFFFF) / lr.width - 0x7FFF);
            case RETRO_DEVICE_ID_POINTER_Y: return (int16_t)((lr.py * 0xFFFF) / lr.height - 0x7FFF);
            case RETRO_DEVICE_ID_POINTER_PRESSED: return (int16_t)lr.pressed;
            default: return 0;
        }
    }
    return 0;
}

static void connect_core(void) {
    lr.set_environment(environment);
    lr.init();
    lr.set_video_refresh(video);
    lr.set_audio_sample(audio_sample);
    lr.set_audio_sample_batch(audio_batch);
    lr.set_input_poll(input_poll);
    lr.set_input_state(input_state);
}

#define SYM(field, name) do { *(void **)&lr.field = dlsym(lr.lib, name); if (!lr.field) { snprintf(lr.error, sizeof lr.error, "missing %s", name); dlclose(lr.lib); lr.lib = NULL; return -2; } } while (0)

int lr_open(const char *core_path, const char *system_dir, const char *save_dir) {
    lr_close();
    lr.error[0] = 0;
    lr.lib = dlopen(core_path, RTLD_NOW | RTLD_LOCAL);
    if (!lr.lib) {
        snprintf(lr.error, sizeof lr.error, "%s", dlerror() ?: "dlopen failed");
        return -1;
    }
    SYM(init, "retro_init"); SYM(deinit, "retro_deinit");
    SYM(set_environment, "retro_set_environment"); SYM(set_video_refresh, "retro_set_video_refresh");
    SYM(set_audio_sample, "retro_set_audio_sample"); SYM(set_audio_sample_batch, "retro_set_audio_sample_batch");
    SYM(set_input_poll, "retro_set_input_poll"); SYM(set_input_state, "retro_set_input_state");
    SYM(get_system_info, "retro_get_system_info"); SYM(get_system_av_info, "retro_get_system_av_info");
    SYM(set_controller_port_device, "retro_set_controller_port_device");
    SYM(run, "retro_run"); SYM(load_game, "retro_load_game"); SYM(unload_game, "retro_unload_game");
    SYM(serialize_size, "retro_serialize_size"); SYM(serialize, "retro_serialize"); SYM(unserialize, "retro_unserialize");
    SYM(get_memory_data, "retro_get_memory_data"); SYM(get_memory_size, "retro_get_memory_size");
    // Optional: not every core takes cheat codes.
    *(void **)&lr.cheat_reset = dlsym(lr.lib, "retro_cheat_reset");
    *(void **)&lr.cheat_set = dlsym(lr.lib, "retro_cheat_set");
    snprintf(lr.system_dir, sizeof lr.system_dir, "%s", system_dir);
    snprintf(lr.save_dir, sizeof lr.save_dir, "%s", save_dir);
    lr.format = RETRO_PIXEL_FORMAT_0RGB1555;
    lr.hw_off = lr.hw_nogame = false;
    connect_core();
    return 0;
}

/// The game, then the Vulkan context when the core asked for one (a core that draws with Vulkan only starts
/// the game once it has the context). 0, -3 (the core refused the game) or -4 (no context).
static int start_game(void) {
    struct retro_game_info game = { .path = lr.rom_path, .data = lr.rom_map, .size = lr.rom_map ? lr.rom_size : 0 };
    lr.hw_nogame = false;
    if (!lr.load_game(&game)) return -3;
    if (!lrvk_requested()) return 0;
    unsigned before = lr.messages;
    if (!lrvk_start()) {
        lr.unload_game();
        return -4;
    }
    // A core that draws with Vulkan opens the game while its renderer starts, and a game it can't open (one made
    // for another model of the console) only shows as a message for the screen: the game is refused all the same.
    if (lr.messages != before) {
        lrvk_stop();
        lr.unload_game();
        return -3;
    }
    return 0;
}

/// Starts the core again with hardware rendering off (its options then take their fallback values).
static void restart_without_hw(void) {
    lr.deinit();
    lrvk_destroy();
    lr.hw_off = true;
    lr_def_count = 0;
    connect_core();
}

int lr_load(const char *rom_path) {
    if (!lr.lib) return -1;
    struct retro_system_info sys = {0};
    lr.get_system_info(&sys);
    snprintf(lr.rom_path, sizeof lr.rom_path, "%s", rom_path);
    if (!sys.need_fullpath) {
        int fd = open(rom_path, O_RDONLY);
        if (fd < 0) { snprintf(lr.error, sizeof lr.error, "can't open the game"); return -1; }
        struct stat st;
        fstat(fd, &st);
        lr.rom_size = (size_t)st.st_size;
        lr.rom_map = mmap(NULL, lr.rom_size, PROT_READ, MAP_PRIVATE, fd, 0);
        close(fd);
        if (lr.rom_map == MAP_FAILED) { lr.rom_map = NULL; snprintf(lr.error, sizeof lr.error, "can't read the game"); return -1; }
    }
    int started = start_game();
    if (started != 0 && !lr.hw_off && lr_fallback_count > 0 && (started == -4 || lrvk_error()[0])) {
        // No Vulkan here (no driver, or the context could not be made): once more, drawn in software.
        fprintf(stderr, "lrhost: hardware rendering is off for this game: %s\n", lrvk_error());
        restart_without_hw();
        started = start_game();
    }
    if (started != 0) { snprintf(lr.error, sizeof lr.error, "the core refused the game"); return -3; }
    lr.loaded = true;
    lr.set_controller_port_device(0, RETRO_DEVICE_JOYPAD);
    struct retro_system_av_info av = {0};
    lr.get_system_av_info(&av);
    lr.fps = av.timing.fps > 1 ? av.timing.fps : 60;
    lr.rate = av.timing.sample_rate > 1000 ? av.timing.sample_rate : 32768;
    lr.aspect = av.geometry.aspect_ratio > 0 ? av.geometry.aspect_ratio : 0;
    return 0;
}

void lr_close(void) {
    if (!lr.lib) return;
    // A core that draws with Vulkan lets go of its renderer before its game (as in RetroArch); the device and
    // the instance go once the core is done.
    if (lr.loaded) { lrvk_stop(); lr.unload_game(); }
    lr.deinit();
    lrvk_destroy();
    lr.hw_off = lr.hw_nogame = false;
    dlclose(lr.lib);
    lr.lib = NULL;
    lr.loaded = false;
    lr.aspect = 0;
    if (lr.rom_map) { munmap(lr.rom_map, lr.rom_size); lr.rom_map = NULL; }
    free(lr.pixels);
    lr.pixels = NULL;
    lr.capacity = lr.width = lr.height = 0;
    lr.buttons = 0;
    lr.pressed = 0;
    memset(lr.analog, 0, sizeof lr.analog);
    lr_def_count = 0;
    atomic_store(&lr.wpos, 0);
    atomic_store(&lr.rpos, 0);
}

double lr_fps(void) { return lr.fps; }
double lr_sample_rate(void) { return lr.rate; }
double lr_aspect(void) { return lr.aspect; }
void lr_run_frame(void) {
    if (!lr.loaded) return;
    lr.run();
    if (lr.hw_nogame && !lr.hw_off && lr_fallback_count > 0) {
        // The core could not start the game with its Vulkan renderer: once more, drawn in software.
        fprintf(stderr, "lrhost: the game did not start with hardware rendering; starting it in software\n");
        lrvk_stop();
        lr.unload_game();
        restart_without_hw();
        lr.loaded = start_game() == 0;
    }
    lr.hw_nogame = false;
}

const uint32_t *lr_pixels(int *width, int *height) {
    *width = lr.width;
    *height = lr.height;
    return lr.pixels;
}

size_t lr_read_audio(int16_t *out, size_t max_frames) {
    size_t r = atomic_load_explicit(&lr.rpos, memory_order_relaxed);
    size_t w = atomic_load_explicit(&lr.wpos, memory_order_acquire);
    size_t n = w - r;
    if (n > max_frames) n = max_frames;
    for (size_t j = 0; j < n; j++) {
        size_t i = ((r + j) % LR_RING) * 2;
        out[j * 2] = lr.ring[i];
        out[j * 2 + 1] = lr.ring[i + 1];
    }
    atomic_store_explicit(&lr.rpos, r + n, memory_order_release);
    return n;
}

void lr_set_button(int id, int pressed) {
    if (id < 0 || id > 15) return;
    if (pressed) lr.buttons |= (1u << id); else lr.buttons &= ~(1u << id);
}

void lr_set_pointer(int x, int y, int pressed) { lr.px = x; lr.py = y; lr.pressed = pressed; }

int lr_set_cheats(const char *codes) {
    if (!lr.lib || !lr.loaded || !lr.cheat_reset || !lr.cheat_set) return -1;
    lr.cheat_reset();
    int index = 0;
    const char *p = codes ? codes : "";
    while (*p) {
        const char *end = strchr(p, '\n');
        size_t len = end ? (size_t)(end - p) : strlen(p);
        char line[256];
        if (len > 0 && len < sizeof line) {
            memcpy(line, p, len);
            line[len] = 0;
            lr.cheat_set((unsigned)index++, true, line);
        }
        if (!end) break;
        p = end + 1;
    }
    return index;
}

void lr_set_analog(int stick, int x, int y) {
    if (stick < 0 || stick > 1) return;
    lr.analog[stick][0] = (int16_t)x;
    lr.analog[stick][1] = (int16_t)y;
}

size_t lr_sram_size(void) { return lr.loaded ? lr.get_memory_size(RETRO_MEMORY_SAVE_RAM) : 0; }
uint8_t *lr_sram(void) { return lr.loaded ? lr.get_memory_data(RETRO_MEMORY_SAVE_RAM) : NULL; }
size_t lr_state_size(void) { return lr.loaded ? lr.serialize_size() : 0; }
int lr_state_save(uint8_t *out, size_t size) { return lr.loaded && lr.serialize(out, size) ? 0 : -1; }
int lr_state_load(const uint8_t *data, size_t size) { return lr.loaded && lr.unserialize(data, size) ? 0 : -1; }
