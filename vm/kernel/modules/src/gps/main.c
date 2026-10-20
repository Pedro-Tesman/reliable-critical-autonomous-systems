#include <linux/timekeeping.h>
#include <linux/math64.h>
#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/fs.h>
#include <linux/cdev.h>
#include <linux/device.h>
#include <linux/uaccess.h>
#include <linux/types.h>
#include <linux/io.h>

MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("gnOSis GPS");
MODULE_AUTHOR("ChatGPT");

extern void ada_init_module(void);
extern void ada_cleanup_module(void);
extern void ada_read_position(s64 *x, s64 *y, u64 now);

void gps_printk(const char *msg) {
    if (msg)
        pr_info("%s", msg);
}

#define DEVICE_NAME "gps"
#define CLASS_NAME  "gps"

static dev_t        gps_dev;
static struct cdev  gps_cdev;
static struct class *gps_class;

static void __iomem *virtgps_addr;

struct gps_position {
    s32 lat;
    s32 lon;
};

static ssize_t gps_read(struct file *f, char __user *buf, size_t len, loff_t *off)
{
    struct gps_position pos;

    if (len < sizeof(pos))
        return -EINVAL;

    pos.lat = readl(virtgps_addr + 0x00);
    pos.lon = readl(virtgps_addr + 0x04);

    if (copy_to_user(buf, &pos, sizeof(pos)))
        return -EFAULT;

    return sizeof(pos);
}

static int gps_open(struct inode *inode, struct file *f)    { return 0; }
static int gps_release(struct inode *inode, struct file *f) { return 0; }

static const struct file_operations gps_fops = {
    .owner   = THIS_MODULE,
    .open    = gps_open,
    .read    = gps_read,
    .release = gps_release,
};

#define GPS_BASE 0xFEB00000
#define GPS_SIZE 0x0000000000000008

static int __init gps_kernel_init(void)
{
    int ret;

    pr_info("gps: init rsrsrsrsrs\n");

    virtgps_addr = ioremap(GPS_BASE, GPS_SIZE);

    if(virtgps_addr == NULL)
	pr_info("gps: deu ruim\n");

    ret = alloc_chrdev_region(&gps_dev, 0, 1, DEVICE_NAME);
    if (ret < 0) {
        pr_err("gps: alloc_chrdev_region failed: %d\n", ret);
        return ret;
    }

    cdev_init(&gps_cdev, &gps_fops);
    gps_cdev.owner = THIS_MODULE;
    ret = cdev_add(&gps_cdev, gps_dev, 1);
    if (ret < 0) {
        unregister_chrdev_region(gps_dev, 1);
        pr_err("gps: cdev_add failed: %d\n", ret);
        return ret;
    }

    gps_class = class_create(CLASS_NAME);
    if (IS_ERR(gps_class)) {
        cdev_del(&gps_cdev);
        unregister_chrdev_region(gps_dev, 1);
        return PTR_ERR(gps_class);
    }

    if (IS_ERR(device_create(gps_class, NULL, gps_dev, NULL, DEVICE_NAME))) {
        class_destroy(gps_class);
        cdev_del(&gps_cdev);
        unregister_chrdev_region(gps_dev, 1);
        return -ENODEV;
    }

//    ada_init_module();
    return 0;
}

static void __exit gps_kernel_exit(void)
{
    ada_cleanup_module();

    device_destroy(gps_class, gps_dev);
    class_destroy(gps_class);
    cdev_del(&gps_cdev);
    unregister_chrdev_region(gps_dev, 1);

    pr_info("gps: exit\n");
}

module_init(gps_kernel_init);
module_exit(gps_kernel_exit);
