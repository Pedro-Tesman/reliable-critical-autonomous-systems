with System.Storage_Elements; use System.Storage_Elements;
with RawSockets; use RawSockets;
with Interfaces.C; use Interfaces;

package body relib.engine is
	procedure open(self: in out E) is
		ifr	: ifreq;
		ret	: int;
		socketFlags : Unsigned_32;
	begin
		-- open fd (file descriptor)
		self.fd := socket(AF_PACKET, SOCK_RAW, ETH_P_ALL);
		if self.fd < 0 then
			self.fd := close (self.fd);
			return;
		end if;

		-- get interface (hope so, eth0 (@TODO to parametrize this))
		ifr.ifr_name(1..7) := Interfaces.C.To_C ("enp5s0");
		ret := ioctl (self.fd, RawSockets.SIOCGIFINDEX, ifr'Address);
		if ret < 0 then
			self.fd := close (self.fd);
			return;
		end if;

		self.addr.sll_family := AF_PACKET;		-- raw socket
		self.addr.sll_ifindex := ifr.ifr_ifindex;	-- net interface
		self.addr.sll_protocol := RawSockets.ETH_LOCAL_EXP1; -- specific not used type

		ret := bind (self.fd, self.addr'Address, self.addr'size/8);
		if ret < 0 then
			self.fd := close (self.fd);
			return;
		end if;

		-- fcntl to generate sigio interruptions
		-- socketFlags := fcntl(self.fd, F_GETFL, 0) or O_ASYNC;
		if fcntl (self.fd, F_SETFL, O_ASYNC) < 0 then
			self.fd := close (self.fd);
			return;
		end if;

		if fcntl (self.fd, F_SETOWN, getpid) < 0 then
			self.fd := close (self.fd);
			return;
		end if;
	end;

	function send(self:in out E; to:in MAC; prot : in ethernet.protocol; data :in Storage_Array) return Integer is
		Frame : Storage_Array (0 .. 13 + data'Length);
		s : int;
	begin
		for I in Storage_Offset(0) .. Storage_Offset(5) loop
			Frame (I) := to (I);
		end loop;

		for I in Storage_Offset(0) .. Storage_Offset(5)  loop
			Frame (6 + I) := self.e_mac (I);
		end loop;

		Frame (12) := Storage_Element(Integer(prot)  /  256);   -- high order
		Frame (13) := Storage_Element(Integer(prot) mod 256);   -- low order

		for I in data'Range loop
			Frame (14 + (I - data'First)) := data (I);
		end loop;

		self.addr.sll_addr := to'Address;
		self.addr.sll_halen := 6;

		s := sendto (sockfd=> self.fd,
					buf       => Frame'Address,
					len       => Frame'Length,
					flags     => 0,
					dest_addr => self.addr'Address,
					addrlen   => self.addr'Size / 8);

		return Integer (s);
	end send;

	function recv(self:in out E; from:out MAC; prot:out ethernet.Protocol; data :out Storage_Array) return Integer is
		s : int;
	begin
		s := recvfrom(self.fd, data'Address, data'length, 0, System.Null_Address, System.Null_Address);

		for i in Storage_Offset(0) .. Storage_Offset(5) loop
			from (i) := data (i + 6);
		end loop;

		prot := 0; -- By the 99th time, @TODO
		return Integer (s);
	end;
end relib.engine;
