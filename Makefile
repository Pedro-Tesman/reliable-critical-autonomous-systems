# O semestre acaba sábado...
amount := 5

all: clean-ada build-ada install
	-$(MAKE) stop-vms
	$(MAKE) up-vms
	@echo "[PRES] Aguardando 15 segundos para as VMs (boot + latência)..."
	sleep 15
	-$(MAKE) stop-vms
	@echo "[PRES] Gerando gráficos com plot_latency.py..."
	@python -m venv .venv
	.venv/bin/pip install -r requirements.txt
	.venv/bin/python3 plot_latency.py


up-vms:
	mkdir -p logs
	for i in $$(seq 1 $(amount)); do \
	qemu-system-x86_64   -cpu host -enable-kvm   -m 128M   -kernel vm/kernel/bzImage   -hda vm/disk/rootfs.img   -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=$$i"   -device virtio-net-pci,netdev=net0,mac=52:54:00:12:34:5$$i   -netdev socket,id=net0,mcast=230.0.0.1:1234   -daemonize -snapshot -display none -serial file:logs/vm_$$i.log ; \
	done

up-vm:
	qemu-system-x86_64   -cpu host -enable-kvm   -m 128M   -kernel vm/kernel/bzImage   -hda vm/disk/rootfs.img   -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=1"   -device virtio-net-pci,netdev=net0   -netdev socket,id=net0,mcast=230.0.0.1:1234   -nographic -snapshot

stop-vms:
#	killall qemu-system-x86_64
	-killall qemu-system-x86_64 2>/dev/null || true


build-ada:
	@echo "[SETUP] :: Setting up Ada environment..."
	@mkdir -p build/bin
	@echo "[SETUP] :: Running placeholder program..."
	@gprbuild -P main.gpr

install:
	./install-app.sh build/bin/main

clean-ada: clean-ada-build clean-ada-cache

clean-ada-build:
	rm -rf build/bin/* build/obj/* config

.PHONY: all up-vms stop-vms build-ada clean-ada clean-ada-build clean-ada-cache
