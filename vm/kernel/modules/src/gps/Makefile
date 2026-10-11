obj-m := gps.o
gps-objs := main.o gps_ada.o

KDIR := ../../khead
PWD  := $(shell pwd)

all:
	gprbuild -f -P gps.gpr
	cp obj/gps.o gps_ada.o
	touch .gps_ada.o.cmd
	$(MAKE) -C $(KDIR) M=$(PWD) modules
	cp gps.ko ../../
	mv *.o *.mod *.mod.c obj/

clean:
	gprbuild -P gps.gpr --clean 2>/dev/null || true
	$(MAKE) -C $(KDIR) M=$(PWD) clean
	rm -rf obj zfp-kernel *.ko *.mod* Module.symvers modules.order .*.cmd
