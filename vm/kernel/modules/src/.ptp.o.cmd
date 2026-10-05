savedcmd_ptp.o := ld -m elf_x86_64 -z noexecstack --no-warn-rwx-segments   -r -o ptp.o @ptp.mod  ; /home/pedro-tesman/Curso/so2/kernel/linux/tools/objtool/objtool --hacks=jump_label --hacks=noinstr --ibt --static-call --uaccess  --link  --module ptp.o

ptp.o: $(wildcard /home/pedro-tesman/Curso/so2/kernel/linux/tools/objtool/objtool)
