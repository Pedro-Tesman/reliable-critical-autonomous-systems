with System.Storage_Elements; use System.Storage_Elements;
with RawSockets; use RawSockets;
with Interfaces.C; use Interfaces;

package body relib.engine is
	procedure open(self:E) is
		addr: sockaddr_ll;
		ifr	: ifreq;
		ret	: int;
	begin
		-- open fd (file descriptor)
		self.fd := socket(AF_PACKET, SOCK_RAW, 3);
		if self.fd < 0 then
			-- report error ?
			return;
		end if;

		-- get interface (hope so, eth0 (@TODO to parametrize this))
		ifr.ifr_name := Interfaces.C.To_C ("eth0") & (others => Interfaces.C.nul);
		ret := ioctl (self.fd, RawSockets.SIOCGIFINDEX, ifr'Address);
		if ret < 0 then
			close (self.fd);
			return;
		end if;

		addr.sll_family := AF_PACKET;		-- raw socket
		addr.sll_ifindex := ifr.ifr_ifindex;	-- net interface
		addr.sll_protocol := RawSockets.ETH_P_ALL;		-- all packets (@TODO prob not cool)
		ret := bind (self.fd, addr'Address, addr'size/8);
		if ret < 0 then
			close (self.fd);
			return;
		end if;
	end;

	function send(self:E; to:in MAC; data :in Storage_Array) return Boolean is
	begin
		return false;
	end send;

	function recv(self:E; from:out MAC; data :out Storage_Array) return Boolean is
		s : int;
	begin
		s := recvfrom(E.fd, E.mac, Storage_Array'length, 0, System.Null_Address, System.Null_Address);
		return true;
	end;
end relib.engine;
