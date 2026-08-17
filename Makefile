# O semestre acaba sábado...

amount := 5

all:

up-vms:
	for i in $$(seq 1 $(amount)); do \
	qemu-system-x86_64 -cpu YongFeng -kernel vm/kernel/bzImage -hda vm/disk/rootfs.img -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw " -device virtio-net-pci,netdev=net0 -netdev socket,id=net0,mcast=230.0.0.1:1234 -daemonize -snapshot; \
	done

up-vm:
	qemu-system-x86_64 -cpu YongFeng -kernel vm/kernel/bzImage -hda vm/disk/rootfs.img -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init" -device virtio-net-pci,netdev=net0 -netdev socket,id=net0,mcast=230.0.0.1:1234 -nographic -snapshot

stop-vms:
	killall qemu-system-x86_64

.PHONY: all up-vms stop-vms
