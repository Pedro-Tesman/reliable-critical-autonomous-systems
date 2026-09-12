VM_WAIT     := 15   # segundos aguardando boot + execução de cada fase
LOGS_DIR    := logs
DOC_DIR     := doc

all: build clean-logs build install run plot

# building and running tests
build:
	@echo "[BUILD] :: Compilando main (COM drenagem de socket)..."
	@mkdir -p build/bin build/obj build/lib/obj
	@gprbuild -P vm/src/t1/main.gpr

install:
	@echo "[INSTALL] :: Instalando main como /student/app no rootfs..."
	@./scripts/install-app.sh build/bin/main
run:
	-$(MAKE) stop-vms-silent
	$(MAKE) up-vms-append
	@echo "[WAIT] :: Aguardando $(VM_WAIT)s (boot + execução)..."
	@sleep $(VM_WAIT)
	-$(MAKE) stop-vms-silent
	@echo "[OK] :: Fase 2 concluída. Todos os pings respondidos."

NUM_VMS ?= 5
up-vms-append:
	mkdir -p $(LOGS_DIR)
	for i in $$(seq 1 $(NUM_VMS)); do \
	qemu-system-x86_64 -cpu host -enable-kvm -m 128M \
	  -kernel vm/kernel/bzImage \
	  -hda vm/disk/rootfs.img \
	  -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=$$i" \
	  -device virtio-net-pci,netdev=net0,mac=52:54:00:12:34:5$$i \
	  -netdev socket,id=net0,mcast=230.0.0.1:1234 \
	  -daemonize -snapshot -display none \
	  -chardev file,id=char0,path=$(LOGS_DIR)/vm_$$i.log,append=on -serial chardev:char0 ; \
	done

up-vms:
	mkdir -p $(LOGS_DIR)
	for i in $$(seq 1 5); do \
	qemu-system-x86_64 -cpu host -enable-kvm -m 128M \
	  -kernel vm/kernel/bzImage \
	  -hda vm/disk/rootfs.img \
	  -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=$$i" \
	  -device virtio-net-pci,netdev=net0,mac=52:54:00:12:34:5$$i \
	  -netdev socket,id=net0,mcast=230.0.0.1:1234 \
	  -daemonize -snapshot -display none \
	  -serial file:$(LOGS_DIR)/vm_$$i.log ; \
	done

up-vm:
	qemu-system-x86_64 -cpu host -enable-kvm -m 128M \
	  -kernel vm/kernel/bzImage \
	  -hda vm/disk/rootfs.img \
	  -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=1" \
	  -device virtio-net-pci,netdev=net0 \
	  -netdev socket,id=net0,mcast=230.0.0.1:1234 \
	  -nographic -snapshot

stop-vms-silent:
	killall qemu-system-x86_64 2>/dev/null || true

stop-vms:
	killall qemu-system-x86_64

# statistics
plot: setup-venv plot-latency plot-tests

setup-venv:
	@python3 -m venv .venv
	@.venv/bin/pip install -q -r scripts/requirements.txt

plot-latency:
	@echo "[PLOT] :: Gerando boxplot de latência (Fase 2 — COM drenagem)..."
	@.venv/bin/python3 scripts/plot-latency.py \
	  --logs-dir $(LOGS_DIR) --out-dir $(DOC_DIR)

plot-tests:
	@echo "[PLOT] :: Gerando gráfico comparativo drain vs. no-drain..."
	@.venv/bin/python3 scripts/plot-tests.py \
	  --logs-dir $(LOGS_DIR)

# package-capture
init-capture:
	dumpcap -q -i any -f 'udp port 1234' -w $(LOGS_DIR)/fleet.pcapng &
	CAPTURE_PID=$$!

stop-capture:
	kill -TERM $$CAPTURE_PID || kill -KILL $$CAPTURE_PID

# cleaning
clean-logs:
	@echo "[CLEAN] :: Removendo logs antigos..."
	@rm -f $(LOGS_DIR)/vm_*.log

clean:
	rm -rf build/*

.PHONY: all \
        build \
        install \
        run \
        up-vms up-vms-append up-vm \
        stop-vms stop-vms-silent \
        plot setup-venv plot-latency plot-tests \
        init-capture stop-capture \
        clean-logs clean

