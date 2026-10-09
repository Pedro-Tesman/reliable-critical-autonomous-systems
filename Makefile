# Test params #
VM_WAIT     := 8
NUM_VMS     ?= 5

# Dirs
DOC_DIR      := doc
LIB_DIR      := lib
LOGS_DIR     := logs
SCRIPTS_DIR  := scripts
VM_DIR       := vm
BUILD_DIR    := build

LIB_SPECS_DIR := $(LIB_DIR)/specs
LIB_SRC_DIR   := $(LIB_DIR)/src

VM_DISK_DIR   := $(VM_DIR)/disk
VM_KERNEL_DIR := $(VM_DIR)/kernel
TEST_SRC_DIR  := $(VM_DIR)/src

DISK_DIR     := $(VM_DISK_DIR)
ROOTFS_DIR   := $(DISK_DIR)/rootfs

ROOTFS_BIN_DIR      := $(ROOTFS_DIR)/bin
ROOTFS_SBIN_DIR     := $(ROOTFS_DIR)/sbin
ROOTFS_USR_DIR      := $(ROOTFS_DIR)/usr
ROOTFS_USR_BIN_DIR  := $(ROOTFS_USR_DIR)/bin
ROOTFS_USR_SBIN_DIR := $(ROOTFS_USR_DIR)/sbin

ROOTFS_DIRS := \
    $(ROOTFS_BIN_DIR) $(ROOTFS_SBIN_DIR) \
    $(ROOTFS_USR_BIN_DIR) $(ROOTFS_USR_SBIN_DIR)

MODULES_DIR := $(VM_KERNEL_DIR)/modules

MODULES_KMOD_RT_DIR := $(MODULES_DIR)/kmod-rt
MODULES_PTP_DIR     := $(MODULES_DIR)/ptp

KMOD_RT_DIR            := $(MODULES_KMOD_RT_DIR)
KMOD_RT_ADAINCLUDE_DIR := $(KMOD_RT_DIR)/adainclude
KMOD_RT_ADALIB_DIR     := $(KMOD_RT_DIR)/adalib

PTP_DIR       := $(MODULES_PTP_DIR)
PTP_OBJ_DIR   := $(PTP_DIR)/obj
PTP_SPECS_DIR := $(PTP_DIR)/specs
PTP_SRC_DIR   := $(PTP_DIR)/src

DOC_P1_DIR := $(DOC_DIR)/p1
DOC_P2_DIR := $(DOC_DIR)/p2
DOC_P3_DIR := $(DOC_DIR)/p3

SRC_TEST_DIRS := \
    $(TEST_SRC_DIR)/t1 $(TEST_SRC_DIR)/t2 $(TEST_SRC_DIR)/t3 \
    $(TEST_SRC_DIR)/t4 $(TEST_SRC_DIR)/t5 $(TEST_SRC_DIR)/t6 \
    $(TEST_SRC_DIR)/t7 $(TEST_SRC_DIR)/t8 $(TEST_SRC_DIR)/t9_ptp_test

PROJECT_DIRS := \
    $(DOC_P1_DIR) $(DOC_P2_DIR) $(DOC_P3_DIR) \
    $(LIB_SPECS_DIR) $(LIB_SRC_DIR) \
    $(LOGS_DIR) $(SCRIPTS_DIR) \
    $(SRC_TEST_DIRS) \
    $(ROOTFS_DIRS) \
    $(KMOD_RT_ADAINCLUDE_DIR) $(KMOD_RT_ADALIB_DIR) \
    $(PTP_OBJ_DIR) $(PTP_SPECS_DIR) $(PTP_SRC_DIR)

GENERATED_DIRS := \
    $(BUILD_DIR) \
    $(PTP_OBJ_DIR)

TESTS ?= $(shell ls -d $(TEST_SRC_DIR)/t*/ 2>/dev/null | xargs -n1 basename 2>/dev/null | sort -V)

all: clean-logs create-disk
	$(MAKE) run-all
	$(MAKE) plot

create-disk:
	./$(SCRIPTS_DIR)/create-disk.sh

build-test:
	@test -n "$(TEST)" || (echo "[ERRO] TEST nao definido"; exit 1)
	@echo "[BUILD] :: Compilando $(TEST)..."
	@mkdir -p $(BUILD_DIR)/bin $(BUILD_DIR)/obj $(BUILD_DIR)/lib/obj
	@rm -f $(BUILD_DIR)/obj/main.o $(BUILD_DIR)/obj/main.ali $(BUILD_DIR)/bin/main
	@gprbuild -P $(TEST_SRC_DIR)/$(TEST)/main.gpr

install-test:
	@test -n "$(TEST)" || (echo "[ERRO] TEST nao definido"; exit 1)
	@echo "[INSTALL] :: Instalando $(TEST) como /student/app..."
	@./$(SCRIPTS_DIR)/install-app.sh $(BUILD_DIR)/bin/main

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
	@test -n "$(TESTS)" || (echo "[ERRO] Nenhum diretorio $(TEST_SRC_DIR)/t*/ encontrado"; exit 1)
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
	  -kernel $(VM_KERNEL_DIR)/bzImage \
	  -hda $(VM_DISK_DIR)/rootfs.img \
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
	  -kernel $(VM_KERNEL_DIR)/bzImage \
	  -hda $(VM_DISK_DIR)/rootfs.img \
	  -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=$$i" \
	  -device virtio-net-pci,netdev=net0,mac=52:54:00:12:34:5$$i \
	  -netdev socket,id=net0,mcast=230.0.0.1:1234 \
	  -daemonize -snapshot -display none \
	  -serial file:$(LOGS_DIR)/vm_$$i.log ; \
	done

up-vm:
	qemu-system-x86_64 -cpu host -enable-kvm -m 128M \
	  -kernel $(VM_KERNEL_DIR)/bzImage \
	  -hda $(VM_DISK_DIR)/rootfs.img \
	  -append "root=/dev/sda console=ttyS0 earlyprintk=serial rw init=/init so2.vm_id=1" \
	  -device virtio-net-pci,netdev=net0 \
	  -netdev socket,id=net0,mcast=230.0.0.1:1234 \
	  -nographic -snapshot

stop-vms-silent:
	@killall qemu-system-x86_64 2>/dev/null || true

stop-vms:
	killall qemu-system-x86_64

plot: setup-venv plot-latency

setup-venv:
	@python3 -m venv .venv
	@.venv/bin/pip install -q -r $(SCRIPTS_DIR)/requirements.txt

plot-latency:
	@echo "[PLOT] :: Estatisticas por tag..."
	@.venv/bin/python3 scripts/plot-latency.py --logs-dir $(LOGS_DIR) --out-dir $(DOC_DIR)

clean-logs:
	@echo "[CLEAN] :: Removendo logs antigos..."
	@rm -f $(LOGS_DIR)/vm_*.log

clean:
	rm -rf $(BUILD_DIR)/*
	rm -f $(VM_DISK_DIR)/rootfs.img

.PHONY: all \
        build-test install-test execute-test run-one run-all list-tests \
        up-vms up-vms-append up-vm \
        stop-vms stop-vms-silent \
        plot setup-venv plot-latency plot-tests \
        init-capture stop-capture \
        clean-logs clean

