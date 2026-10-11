obj-m := ptp.o
ptp-objs := main.o ptp_ada.o

KDIR := ../../khead
PWD  := $(shell pwd)

all:
	gprbuild -f -P ptp.gpr
	cp obj/ptp.o ptp_ada.o
	touch .ptp_ada.o.cmd
	$(MAKE) -C $(KDIR) M=$(PWD) modules
	cp ptp.ko ../../
	mv *.o *.mod *.mod.c obj/

clean:
	gprbuild -P ptp.gpr --clean 2>/dev/null || true
	$(MAKE) -C $(KDIR) M=$(PWD) clean
	rm -rf obj zfp-kernel *.ko *.mod* Module.symvers modules.order .*.cmd
