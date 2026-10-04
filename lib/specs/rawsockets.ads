with Interfaces.C; use Interfaces.C; -- Here we go again...
with System;
with Interfaces; use Interfaces;

package RawSockets is
	-- As Ada does not have its own native raw socket interface (as fars as I found out),
	-- all this garbage is just importing these primitives from C.
	AF_PACKET : constant := 17;
	SOCK_RAW  : constant := 3;
	ETH_P_ALL : constant := 16#0300#;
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
		ifr_name : Interfaces.C.char_array (1 .. 16);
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

    O_RDONLY : constant int := 0;

    function Open (Path : char_array; Flags : int; Mode : int) return int;
    pragma Import (C, Open, "open");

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

	-- epoll things
	EPOLLIN      : constant := 16#001#;
	EPOLLOUT     : constant := 16#004#;
	EPOLLERR     : constant := 16#008#;
	EPOLLET      : constant := 16#80000000#;
	EPOLL_CTL_ADD : constant := 1;
	EPOLL_CTL_MOD : constant := 2;
	EPOLL_CTL_DEL : constant := 3;

	type epoll_event is record
		events : Unsigned_32;
		fd     : int;
		pad    : int := 0;
	end record;
	pragma Convention (C, epoll_event);

	for epoll_event use record
		events at 0 range 0 .. 31;
		fd     at 4 range 0 .. 31;
		pad    at 8 range 0 .. 31;
	end record;

	function epoll_create1 (flags : int) return int;
	pragma Import (C, epoll_create1, "epoll_create1");

	function epoll_ctl (epfd : int; op : int; fd : int; event : access epoll_event) return int;
	pragma Import (C, epoll_ctl, "epoll_ctl");

	function epoll_wait (epfd : int; events : System.Address; maxevents : int; timeout : int) return int;
	pragma Import (C, epoll_wait, "epoll_wait");

	-- eventfd things
	function eventfd (initval : unsigned; flags : int) return int;
	pragma Import (C, eventfd, "eventfd");

	EFD_CLOEXEC  : constant := 16#80000#;
	EFD_NONBLOCK : constant := 16#800#;

	O_NONBLOCK : constant := 16#800#;

	function read (fd : int; buf : System.Address; count : size_t) return unsigned_short;
	pragma Import (C, read, "read");

	function write (fd : int; buf : System.Address; count : size_t) return unsigned_short;
    pragma Import (C, write, "write");

    -- Const to get the hell MAC (0x8927)
    SIOCGIFHWADDR : constant unsigned_long := 16#8927#;

    -- sockaddr
    type sockaddr is record
        sa_family : unsigned_short;
        sa_data   : Interfaces.C.char_array (1 .. 14);
    end record;
    pragma Convention (C, sockaddr);

    -- struct to get MAC
    type ifreq_hw is record
        ifr_name  : Interfaces.C.char_array (1 .. 16);
        ifr_hwaddr : aliased sockaddr;
    end record;
    pragma Convention (C, ifreq_hw);
end RawSockets;
