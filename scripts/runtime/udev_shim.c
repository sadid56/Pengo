/* Minimal libudev monitor shim for non-root Android PRoot.
 * Android blocks AF_NETLINK/NETLINK_KOBJECT_UEVENT with EACCES, causing
 * udev_monitor_new_from_netlink() to return NULL and KWin 6.x to SIGSEGV.
 * Return an inert handle backed by a non-blocking eventfd instead.
 *
 * Build (NDK clang):
 *   clang --target=aarch64-linux-gnu -fuse-ld=lld -shared -fPIC -nostdlib -O2 \
 *     -Wall -Wextra -o scripts/runtime/liblm-udev-shim.so scripts/runtime/udev_shim.c
 */
struct udev;
struct udev_device;
struct udev_monitor {
    int fd;
    int ref;
};

static struct udev_monitor g_mon = { -1, 0 };

static long sys2(long n, long a, long b) {
    register long x8 __asm__("x8") = n;
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    __asm__ volatile("svc 0" : "+r"(x0) : "r"(x8), "r"(x1) : "memory");
    return x0;
}

/* SYS_eventfd2 = 19, EFD_NONBLOCK = 0x800, EFD_CLOEXEC = 0x80000 */
static int make_dummy_fd(void) {
    long fd = sys2(19, 0, 0x80800);
    return fd >= 0 ? (int)fd : -1;
}

struct udev_monitor *udev_monitor_new_from_netlink(struct udev *u, const char *name) {
    (void)u;
    (void)name;
    if (g_mon.fd < 0) {
        g_mon.fd = make_dummy_fd();
    }
    if (g_mon.fd < 0) return (struct udev_monitor *)0;
    g_mon.ref++;
    return &g_mon;
}

int udev_monitor_filter_add_match_subsystem_devtype(struct udev_monitor *m, const char *sub, const char *dev) {
    (void)m; (void)sub; (void)dev;
    return 0;
}

int udev_monitor_filter_add_match_tag(struct udev_monitor *m, const char *tag) {
    (void)m; (void)tag;
    return 0;
}

int udev_monitor_enable_receiving(struct udev_monitor *m) {
    return m ? 0 : -22;
}

int udev_monitor_get_fd(struct udev_monitor *m) {
    return m ? m->fd : -1;
}

struct udev_device *udev_monitor_receive_device(struct udev_monitor *m) {
    (void)m;
    return (struct udev_device *)0;
}

struct udev_monitor *udev_monitor_ref(struct udev_monitor *m) {
    if (m) m->ref++;
    return m;
}

struct udev_monitor *udev_monitor_unref(struct udev_monitor *m) {
    if (m && --m->ref <= 0) {
        m->ref = 0;
        return (struct udev_monitor *)0;
    }
    return m;
}
