with Interfaces.C; use Interfaces.C; -- Here we go again...
with Interfaces.C.Strings; use Interfaces.C.Strings;
with System;
with Interfaces; use Interfaces;

package RawSockets is
	-- As Ada does not have its own native raw socket interface (as fars as I found out),
	-- all this garbage is just importing these primitives from C.
	AF_PACKET : constant := 17;
	SOCK_RAW  : constant := 3;
	ETH_P_ALL : constant := 16#0608#;
	ETH_LOCAL_EXP1   : constant := 16#B588#;   -- 0x88B5 em rede
	type sockaddr_ll is record
		sll_family   : unsigned_short; -- AF_PACKET
		sll_protocol : unsigned_short; -- ETH_P_ALL
		sll_ifindex  : int;            -- Index
		sll_hatype   : unsigned_short; -- ?
		sll_pkttype  : unsigned_char;  -- ?
		sll_halen    : unsigned_char;  -- ?
		sll_addr     : System.Address; -- MAC!
	end record;
	pragma Convention (C, sockaddr_ll);

	type ifreq is record
		ifr_name : Interfaces.C.char_array (1..16);
		ifr_ifindex : int;
	end record;
	pragma Convention (C, ifreq);

	function socket (domain, type_1, protocol : int) return int;
	pragma Import (C, socket, "socket");

	function bind (sockfd : int; addr : System.Address; addrlen : int) return int;
	pragma Import (C, bind, "bind");

	function ioctl (sockfd : int; request : unsigned_long; argp : System.Address) return int;
	pragma Import (C, ioctl, "ioctl");

	function recvfrom (sockfd : int; buf : System.Address; len : size_t; flags : int; src_addr : System.Address; addrlen : System.Address) return int;
	pragma Import (C, recvfrom, "recvfrom");

	function sendto (sockfd : int; buf : System.Address; len : size_t; flags : int; dest_addr : System.Address; addrlen : int) return int;
	pragma Import (C, sendto, "sendto");

	function close (sockfd : int) return int;
	pragma Import (C, close, "close");

	SIOCGIFINDEX : constant unsigned_long := 16#8933#; -- I personally do not know a shit about this

	F_SETOWN : constant int := 8;  --
	F_SETFL  : constant int := 4;  --
	F_GETFL  : constant int := 3;
	O_ASYNC  : constant int := 16#2000#; --

	function fcntl (fd : int; cmd : int; arg : int) return int;
	pragma Import (C, fcntl, "fcntl");

	function getpid return int;
	pragma Import (C, getpid, "getpid");
end RawSockets;
