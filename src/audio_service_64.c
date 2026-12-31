#include <stddef.h>
#include <stdint.h>

// Exact little-endian libc++ std::string layout verified in vendor/lib64/libc++.so
typedef struct {
    uint64_t cap;   // (allocated_capacity | 1) for long string
    uint64_t size;
    const char *data;
} libcxx_long_str;

typedef struct {
    uint8_t s[24];
} libcxx_short_str;

extern void _ZN7android8hardware22configureRpcThreadpoolEmb(size_t maxThreads, int callerWillJoin);
extern void _ZN7android8hardware17joinRpcThreadpoolEv(void);
extern int _ZN7android8hardware40registerPassthroughServiceImplementationERKNSt3__112basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEES9_S9_(
    const void *interfaceName,
    const void *expectInterfaceName,
    const void *serviceName);
extern int __android_log_print(int prio, const char *tag, const char *fmt, ...);

static const char IF_DEV[] = "android.hardware.audio@7.1::IDevicesFactory";
static const char IF_EFF[] = "android.hardware.audio.effect@7.0::IEffectsFactory";

static const libcxx_long_str S_DEV = { 65, sizeof(IF_DEV) - 1, IF_DEV };
static const libcxx_long_str S_EFF = { 65, sizeof(IF_EFF) - 1, IF_EFF };
static const libcxx_short_str S_DEF = { { 14, 'd', 'e', 'f', 'a', 'u', 'l', 't', 0 } };

int main(void) {
    __android_log_print(4, "audio.service64", "Starting 64-bit audio HAL wrapper (lavender)");
    _ZN7android8hardware22configureRpcThreadpoolEmb(16, 1);
    int r1 = _ZN7android8hardware40registerPassthroughServiceImplementationERKNSt3__112basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEES9_S9_(&S_DEV, &S_DEV, &S_DEF);
    __android_log_print(4, "audio.service64", "register IDevicesFactory@7.1 rc=%d", r1);
    int r2 = _ZN7android8hardware40registerPassthroughServiceImplementationERKNSt3__112basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEES9_S9_(&S_EFF, &S_EFF, &S_DEF);
    __android_log_print(4, "audio.service64", "register IEffectsFactory@7.0 rc=%d", r2);
    _ZN7android8hardware17joinRpcThreadpoolEv();
    return 0;
}

// Minimal bionic entry point: _start -> __libc_init(raw_args, onexit, main, structs)
struct structors {
    void (**preinit_array)(void);
    void (**init_array)(void);
    void (**fini_array)(void);
};
extern void __libc_init(void *raw_args, void (*onexit)(void), int (*slingshot)(int, char **, char **), const struct structors *structors);

__attribute__((used)) const struct structors empty_structors = { 0, 0, 0 };

__attribute__((noreturn, naked)) void _start(void) {
    __asm__ volatile(
        "mov x0, sp\n"
        "mov x1, xzr\n"
        "adrp x2, main\n"
        "add  x2, x2, :lo12:main\n"
        "adrp x3, empty_structors\n"
        "add  x3, x3, :lo12:empty_structors\n"
        "bl   __libc_init\n"
    );
}
