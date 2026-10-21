#include "qemu/osdep.h"
#include "qemu/log.h"
#include "qemu/module.h"
#include "qemu/bitops.h"
#include "trace.h"
#include "hw/core/sysbus.h"
#include "migration/vmstate.h"
#include "hw/core/registerfields.h"
#include "hw/core/qdev-properties.h"
#include "hw/misc/gps-dev.h"
#include <time.h>
#include <unistd.h>

REG32(GPS_LAT, 0x00)
REG32(GPS_LON, 0x04)
#define GPS_DEV_R_MAX (R_GPS_LON + 1)

typedef struct GPSDevState {
    SysBusDevice parent_obj;
    MemoryRegion iomem;
    uint32_t regs[GPS_DEV_R_MAX];
    long x0, y0;
    long vx0, vy0;
    unsigned long seed;
    long secchange;
    time_t t0;

    uint32_t debug_mode;
    int32_t debug_x;
    int32_t debug_y;
} GPSDevState;

static uint64_t gps_dev_read(void *opaque, hwaddr offset, unsigned size)
{
    GPSDevState *s = GPS_DEV(opaque);

    if (s->debug_mode) {
        switch (offset) {
            case A_GPS_LAT:
                return (uint32_t)s->debug_x;
            case A_GPS_LON:
                return (uint32_t)s->debug_y;
            default:
                qemu_log_mask(LOG_GUEST_ERROR, "%s: invalid read 0x%" HWADDR_PRIx "\n", __func__, offset);
                return 0;
        }
    }

    long t = (long)(time(NULL) - s->t0);
    long S = s->secchange;
    long k = t / S;
    long r = t % S;
    long px = s->x0, py = s->y0;
    long vx = s->vx0, vy = s->vy0;
    long ax, ay, dt, i;
    unsigned long h;

    for (i = 0; i <= k; i++) {
        dt = (i < k) ? S : r;
        h = s->seed + (unsigned long)i * 0x9E3779B97F4A7C15UL;
        h = (h ^ (h >> 30)) * 0xBF58476D1CE4E5B9UL;
        h = (h ^ (h >> 27)) * 0x94D049BB133111EBUL;
        h ^= h >> 31;
        ax = (long)(h % 5) - 2;
        ay = (long)((h >> 32) % 5) - 2;
        px += vx * dt + (ax * dt * dt) / 2;
        py += vy * dt + (ay * dt * dt) / 2;
        vx += ax * dt;
        vy += ay * dt;
    }

    switch (offset) {
    case A_GPS_LAT:
	return px;
    case A_GPS_LON:
        return py;
    default:
        qemu_log_mask(LOG_GUEST_ERROR, "%s: invalid read 0x%"
                      HWADDR_PRIx "\n", __func__, offset);
        return 0;
    }
}
static void gps_dev_write(void *opaque, hwaddr offset, uint64_t value,
                          unsigned size)
{
    qemu_log_mask(LOG_GUEST_ERROR, "%s: invalid write 0x%"
                  HWADDR_PRIx " valor 0x%" PRIx64 "\n",
                  __func__, offset, value);
}

static const MemoryRegionOps gps_dev_ops = {
    .read = gps_dev_read,
    .write = gps_dev_write,
    .endianness = DEVICE_LITTLE_ENDIAN,
    .valid = {
        .min_access_size = 4,
        .max_access_size = 4,
    },
};

static void gps_dev_instance_init(Object *obj)
{
    struct timespec ts;
    clock_gettime(CLOCK_REALTIME, &ts);

    uint seed = (uint)(ts.tv_sec ^ ts.tv_nsec);
    srand(seed);

    GPSDevState *s = GPS_DEV(obj);
    SysBusDevice *sbd = SYS_BUS_DEVICE(obj);

    s->x0  = rand() % 201 - 100;
    s->y0  = rand() % 201 - 100;
    s->vx0 = rand() % 21 - 10;
    s->vy0 = rand() % 21 - 10;
    s->seed = rand();
    s->secchange = 3;

    s->t0 = time(NULL);

    memory_region_init_io(&s->iomem, obj, &gps_dev_ops, s,
                          TYPE_GPS_DEV, GPS_DEV_R_MAX * 4);
    sysbus_init_mmio(sbd, &s->iomem);
}

static Property gps_dev_properties[] = {
    DEFINE_PROP_UINT32("debug-mode", GPSDevState, debug_mode, false),
    DEFINE_PROP_INT32("debug-x", GPSDevState, debug_x, 0),
    DEFINE_PROP_INT32("debug-y", GPSDevState, debug_y, 0),
};

static void gps_dev_class_init(ObjectClass *klass, const void *data)
{
    DeviceClass *dc = DEVICE_CLASS(klass);
    dc->desc = "GPS device for UFSC INE5XXX";
    dc->user_creatable = true;

    device_class_set_props(dc, gps_dev_properties);
}

static const TypeInfo gps_dev_info = {
    .name          = TYPE_GPS_DEV,
    .parent        = TYPE_SYS_BUS_DEVICE,
    .instance_size = sizeof(GPSDevState),
    .instance_init = gps_dev_instance_init,
    .class_init    = gps_dev_class_init,
};

static void gps_dev_register_types(void)
{
    type_register_static(&gps_dev_info);
}

type_init(gps_dev_register_types)