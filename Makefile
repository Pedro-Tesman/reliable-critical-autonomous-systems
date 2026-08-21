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

build-ada:
#	@echo "[SETUP] :: Setting up Ada environment..."
#	@mkdir -p build/bin
#	@curl -L -o alire.zip https://github.com/alire-project/alire/releases/download/v2.1.1/alr-2.1.1-bin-x86_64-linux.zip	
#	@unzip -j -o alire.zip bin/alr -d build/bin
#-	@rm alire.zip
#	@chmod +x build/bin/alr
#	@./build/bin/alr --non-interactive build
#	@echo "[SETUP] :: Running placeholder program..."
	@./build/bin/alr run

clean-ada: clean-ada-build clean-ada-cache

clean-ada-build:
	rm -rf build/bin/* build/obj/* alire.zip alire config

clean-ada-cache:
	rm -rf ~/.config/alire ~/.local/share/alire

.PHONY: all up-vms stop-vms build-ada clean-ada clean-ada-build clean-ada-cache
