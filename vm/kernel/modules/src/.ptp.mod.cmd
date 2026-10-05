savedcmd_ptp.mod := printf '%s\n'   main.o ptp_ada.o | awk '!x[$$0]++ { print("./"$$0) }' > ptp.mod
