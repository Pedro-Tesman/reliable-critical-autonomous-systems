all: build install bad-tests plot-boxplot

bad-tests:
	-$(MAKE) stop-vms-silent
	$(MAKE) up-vms
	@echo "[PRES] Aguardando 15 segundos para as VMs (boot + latência)..."
	sleep 15
	-$(MAKE) stop-vms-silent

up-vms:
	mkdir -p logs
	for i in $$(seq 1 5); do \
	qemu-system-x86_64 -cpu host -enable-kvm -m 128M -kernel vm/kernel/bzImage -hda vm/disk/rootfs.img -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=$$i" -device virtio-net-pci,netdev=net0,mac=52:54:00:12:34:5$$i -netdev socket,id=net0,mcast=230.0.0.1:1234 -daemonize -snapshot -display none -serial file:logs/vm_$$i.log ; \
	done

up-vm:
	qemu-system-x86_64 -cpu host -enable-kvm -m 128M -kernel vm/kernel/bzImage -hda vm/disk/rootfs.img -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=1" -device virtio-net-pci,netdev=net0 -netdev socket,id=net0,mcast=230.0.0.1:1234 -nographic -snapshot

stop-vms-silent:
	killall qemu-system-x86_64 2>/dev/null || true

stop-vms:
	killall qemu-system-x86_64

build:
	@echo "[SETUP] :: Setting up Ada environment..."
	@mkdir -p build/bin build/obj
	@echo "[SETUP] :: Building program..."
	@gprbuild -P vm/src/t1/main.gpr

install:
	./scripts/install-app.sh build/bin/main

plot-boxplot:
	@echo "[PRES] Gerando gráficos com plot_latency.py..."
	@python -m venv .venv
	.venv/bin/pip install -r scripts/requirements.txt
	.venv/bin/python3 scripts/plot-latency.py

clean:
	rm -rf build/*

.PHONY: all bad-tests up-vms stop-vms stop-vms-silent build plot-boxplot clean
