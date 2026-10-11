#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/fs.h>
#include <linux/cdev.h>
#include <linux/device.h>
#include <linux/uaccess.h>
#include <linux/types.h>
#include <linux/timekeeping.h>
#include <linux/math64.h>

MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("Antonio Augusto");
MODULE_AUTHOR("Certainly Claude");

extern void ada_init_module(void);
extern void ada_cleanup_module(void);
extern u64  ada_read_offset(void);
extern void ada_write_pair(u64 a, u64 b);

void ptp_printk(const char *msg) {
    if (msg)
        pr_info("%s", msg);
}


u64 ptp_read_epoch(void)
{
    return div_u64(ktime_get_real_ns(), 1000);
}

#define DEVICE_NAME "ptp"
#define CLASS_NAME  "ptp"

static dev_t        ptp_dev;
static struct cdev  ptp_cdev;
static struct class *ptp_class;

int synced = 0;

static ssize_t ptp_read(struct file *f, char __user *buf,
                        size_t len, loff_t *off)
{
    u64 epoch;

    if (len < sizeof(u64))
        return -EINVAL;

    epoch = ada_read_offset() + ptp_read_epoch();

    if (copy_to_user(buf, &epoch, sizeof(epoch)))
        return -EFAULT;

    return sizeof(epoch);
}

static ssize_t ptp_write(struct file *f, const char __user *buf,
                         size_t len, loff_t *off)
{
    u64 pair[2];

    if (len < sizeof(pair))
        return -EINVAL;

    if (copy_from_user(pair, buf, sizeof(pair)))
        return -EFAULT;

    ada_write_pair(pair[0], pair[1]);

    *off += sizeof(pair);
    return sizeof(pair);
}

static int ptp_open(struct inode *inode, struct file *f)    { return 0; }
static int ptp_release(struct inode *inode, struct file *f) { return 0; }

static const struct file_operations ptp_fops = {
    .owner   = THIS_MODULE,
    .open    = ptp_open,
    .read    = ptp_read,
    .write   = ptp_write,
    .release = ptp_release,
};

static int __init ptp_kernel_init(void)
{
    int ret;

    pr_info("init\n");

    ret = alloc_chrdev_region(&ptp_dev, 0, 1, DEVICE_NAME);
    if (ret < 0) {
        pr_err("alloc_chrdev_region failed: %d\n", ret);
        return ret;
    }

    cdev_init(&ptp_cdev, &ptp_fops);
    ptp_cdev.owner = THIS_MODULE;
    ret = cdev_add(&ptp_cdev, ptp_dev, 1);
    if (ret < 0) {
        unregister_chrdev_region(ptp_dev, 1);
        pr_err("cdev_add failed: %d\n", ret);
        return ret;
    }

    ptp_class = class_create(CLASS_NAME);
    if (IS_ERR(ptp_class)) {
        cdev_del(&ptp_cdev);
        unregister_chrdev_region(ptp_dev, 1);
        return PTR_ERR(ptp_class);
    }

    if (IS_ERR(device_create(ptp_class, NULL, ptp_dev, NULL, DEVICE_NAME))) {
        class_destroy(ptp_class);
        cdev_del(&ptp_cdev);
        unregister_chrdev_region(ptp_dev, 1);
        return -ENODEV;
    }

    ada_init_module();
    return 0;
}

static void __exit ptp_kernel_exit(void)
{
    ada_cleanup_module();

    device_destroy(ptp_class, ptp_dev);
    class_destroy(ptp_class);
    cdev_del(&ptp_cdev);
    unregister_chrdev_region(ptp_dev, 1);

    pr_info("exit\n");
}

module_init(ptp_kernel_init);
module_exit(ptp_kernel_exit);
