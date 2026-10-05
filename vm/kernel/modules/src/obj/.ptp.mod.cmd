savedcmd_obj/ptp.mod := printf '%s\n'   obj/ptp.o | awk '!x[$$0]++ { print("./"$$0) }' > obj/ptp.mod
