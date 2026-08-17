# Em ambos (montar sysfs (nao sei pq nao está montando sozinho, coisa do busybox)
mount -t sysfs none /sys

# na VM 1 (mandar pedidos ARP com qualquer IP para quem tiver placas de rede de ouvir)
arping -c 5 -I eth0 192.168.0.1

# na VM 2 (ler número de pacotes ethernet recebidos)
cat /sys/class/net/eth0/statistics/rx_packets
