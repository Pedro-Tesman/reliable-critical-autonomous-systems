# O semestre acaba sábado...
amount := 5

all:

up-vms:
	for i in $$(seq 1 $(amount)); do \
	qemu-system-x86_64   -cpu host -enable-kvm   -m 128M   -kernel vm/kernel/bzImage   -hda vm/disk/rootfs.img   -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init "   -device virtio-net-pci,netdev=net0   -netdev socket,id=net0,mcast=230.0.0.1:1234   -daemonize -snapshot \
	done

up-vm:
	qemu-system-x86_64   -cpu host -enable-kvm   -m 128M   -kernel vm/kernel/bzImage   -hda vm/disk/rootfs.img   -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init "   -device virtio-net-pci,netdev=net0   -netdev socket,id=net0,mcast=230.0.0.1:1234   -nographic -snapshot

stop-vms:
	killall qemu-system-x86_64

build-ada:
	@echo "[SETUP] :: Setting up Ada environment..."
	@mkdir -p build/bin
	@echo "[SETUP] :: Running placeholder program..."
	@gprbuild -P main.gpr

install:
	sudo mount vm/disk/rootfs.img tmp
	sudo cp build/bin/main tmp/main
	sudo umount tmp

clean-ada: clean-ada-build clean-ada-cache

clean-ada-build:
	rm -rf build/bin/* build/obj/* config

.PHONY: all up-vms stop-vms build-ada clean-ada clean-ada-build clean-ada-cache
