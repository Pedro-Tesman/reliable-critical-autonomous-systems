VM_WAIT     := 15
LOGS_DIR    := logs
DOC_DIR     := doc
NUM_VMS     ?= 5

TESTS ?= $(shell ls -d vm/src/t*/ 2>/dev/null | xargs -n1 basename 2>/dev/null | sort -V)

all: clean-logs
	$(MAKE) run-all
	$(MAKE) plot

build-test:
	@test -n "$(TEST)" || (echo "[ERRO] TEST nao definido"; exit 1)
	@echo "[BUILD] :: Compilando $(TEST)..."
	@mkdir -p build/bin build/obj build/lib/obj
	@# Limpa objetos do teste anterior: ambos os .gpr usam build/obj,
	@# e como os dois tem main.adb, gprbuild pode considerar main.o atualizado
	@rm -f build/obj/main.o build/obj/main.ali build/bin/main
	@gprbuild -P vm/src/$(TEST)/main.gpr

install-test:
	@test -n "$(TEST)" || (echo "[ERRO] TEST nao definido"; exit 1)
	@echo "[INSTALL] :: Instalando $(TEST) como /student/app..."
	@./scripts/install-app.sh build/bin/main

execute-test:
	@test -n "$(TEST)" || (echo "[ERRO] TEST nao definido"; exit 1)
	@echo "[RUN] :: Executando bateria $(TEST)..."
	-$(MAKE) stop-vms-silent
	$(MAKE) up-vms-append
	@echo "[WAIT] :: $(VM_WAIT)s aguardando execucao do $(TEST)..."
	@sleep $(VM_WAIT)
	-$(MAKE) stop-vms-silent
	@echo "[OK] :: $(TEST) concluido."

run-one:
	@test -n "$(TEST)" || (echo "[ERRO] TEST nao definido"; exit 1)
	$(MAKE) --no-print-directory build-test   TEST=$(TEST)
	$(MAKE) --no-print-directory install-test TEST=$(TEST)
	$(MAKE) --no-print-directory execute-test TEST=$(TEST)

run-all:
	@test -n "$(TESTS)" || (echo "[ERRO] Nenhum diretorio vm/src/t*/ encontrado"; exit 1)
	@echo "[RUN-ALL] :: Testes detectados: $(TESTS)"
	@for t in $(TESTS); do \
	    echo ""; \
	    echo "=========================================================="; \
	    echo "  TESTE: $$t"; \
	    echo "=========================================================="; \
	    $(MAKE) --no-print-directory run-one TEST=$$t || exit 1; \
	done

list-tests:
	@echo "Testes detectados: $(TESTS)"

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
	for i in $$(seq 1 $(NUM_VMS)); do \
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
	@killall qemu-system-x86_64 2>/dev/null || true

stop-vms:
	killall qemu-system-x86_64

plot: setup-venv plot-latency plot-tests

setup-venv:
	@python3 -m venv .venv
	@.venv/bin/pip install -q -r scripts/requirements.txt

plot-latency:
	@echo "[PLOT] :: Estatisticas por tag..."
	@.venv/bin/python3 scripts/plot-latency.py \
	  --logs-dir $(LOGS_DIR) --out-dir $(DOC_DIR)

plot-tests:
	@echo "[PLOT] :: Comparativo entre testes..."
	@.venv/bin/python3 scripts/plot-tests.py \
	  --logs-dir $(LOGS_DIR) --out-dir $(DOC_DIR)

init-capture:
	dumpcap -q -i any -f 'udp port 1234' -w $(LOGS_DIR)/fleet.pcapng &
	CAPTURE_PID=$$!

stop-capture:
	kill -TERM $$CAPTURE_PID || kill -KILL $$CAPTURE_PID

clean-logs:
	@echo "[CLEAN] :: Removendo logs antigos..."
	@rm -f $(LOGS_DIR)/vm_*.log

clean:
	rm -rf build/*

.PHONY: all \
        build-test install-test execute-test run-one run-all list-tests \
        up-vms up-vms-append up-vm \
        stop-vms stop-vms-silent \
        plot setup-venv plot-latency plot-tests \
        init-capture stop-capture \
        clean-logs clean
