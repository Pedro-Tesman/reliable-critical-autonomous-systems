with System.Storage_Elements; use System.Storage_Elements;
with RawSockets; use RawSockets;
with Interfaces.C; use Interfaces.C;
with Interfaces; use Interfaces;

package body relib.engine is

    procedure open (self : in out E) is
        ifr   : ifreq;
        ret   : int;
        flags : int;
        ev    : aliased epoll_event;
    begin
        -- open fd (file descriptor)
        self.fd := socket (AF_PACKET, SOCK_RAW, ETH_P_ALL);
        if self.fd < 0 then
            return;
        end if;

        -- get interface (lo)
        ifr.ifr_name (1 .. 3) := Interfaces.C.To_C ("lo");
        ret := ioctl (self.fd, RawSockets.SIOCGIFINDEX, ifr'Address);
        if ret < 0 then
            return;
        end if;

        self.addr.sll_family   := AF_PACKET;
        self.addr.sll_ifindex  := ifr.ifr_ifindex;
        self.addr.sll_protocol := RawSockets.ETH_P_ALL;

        ret := bind (self.fd, self.addr'Address, self.addr'Size / 8);
        if ret < 0 then
            return;
        end if;

        -- Do not block
        flags := fcntl (self.fd, F_GETFL, 0);
        if flags < 0 then
            return;
        end if;

        flags := int (unsigned_long (flags) or unsigned_long (O_NONBLOCK));
        if fcntl (self.fd, F_SETFL, flags) < 0 then
            return;
        end if;

        -- epoll
        self.epoll_fd := epoll_create1 (0);
        if self.epoll_fd < 0 then
            return;
        end if;

		-- eventfd (converte flags para int)
		self.event_fd := eventfd (0, int (Unsigned_32 (EFD_CLOEXEC) or Unsigned_32 (EFD_NONBLOCK)));
		if self.event_fd < 0 then
			return;
		end if;

		-- set edge-trigger
		ev.events := EPOLLIN or EPOLLET;
		ev.data   := To_Address (Integer_Address (self.fd));
		if epoll_ctl (self.epoll_fd, EPOLL_CTL_ADD, self.fd, ev'Access) < 0 then
			return;
        end if;

        -- Register eventfd
        ev.events := EPOLLIN;
        ev.data   := To_Address (Integer_Address (self.event_fd));
        if epoll_ctl (self.epoll_fd, EPOLL_CTL_ADD, self.event_fd, ev'Access) < 0 then
            return;
        end if;

        self.running := True;
    end open;

    function send (self : in out E; to : in MAC; prot : in ethernet.Protocol; data : in Storage_Array) return Integer is
        Frame : Storage_Array (0 .. 13 + data'Length);
        s     : int;
    begin
        for I in Storage_Offset (0) .. Storage_Offset (5) loop
            Frame (I) := to (I);
        end loop;

        for I in Storage_Offset (0) .. Storage_Offset (5) loop
            Frame (6 + I) := self.e_mac (I);
        end loop;

        Frame (12) := Storage_Element (Integer (prot) / 256);
        Frame (13) := Storage_Element (Integer (prot) mod 256);

        for I in data'Range loop
            Frame (14 + (I - data'First)) := data (I);
        end loop;

        self.addr.sll_addr  := to'Address;
        self.addr.sll_halen := 6;

        s := sendto (sockfd    => self.fd,
                     buf       => Frame'Address,
                     len       => Frame'Length,
                     flags     => 0,
                     dest_addr => self.addr'Address,
                     addrlen   => self.addr'Size / 8);

        return Integer (s);
    end send;

    function wait_for_packet (self : in out E; timeout : int := -1) return Boolean is
        events : array (1 .. 1) of aliased epoll_event;
        nfds   : int;
        fd     : int;
        val    : aliased Unsigned_64;
    begin
        if not self.running then
            return False;
        end if;

        nfds := epoll_wait (self.epoll_fd, events'Address, 1, timeout);
        if nfds <= 0 then
            return False;
        end if;

        -- Conversao de ponteiro retornado no epoll_data para descritor int
        fd := int (To_Integer (events (1).data));

        if fd = self.event_fd then
            -- Halt signal
            if read (self.event_fd, val'Address, 8) = 8 then
                self.running := False;
            end if;
            return False;
        elsif fd = self.fd then
            return True;
        else
            return False;
        end if;
    end wait_for_packet;

    procedure stop (self : in out E) is
        val : aliased Unsigned_64 := 1;
        ret : unsigned_short;
    begin
        if self.event_fd /= -1 then
            ret := write (self.event_fd, val'Address, 8);
        end if;
    end stop;

    function recv (self : in out E; from : out MAC; prot : out ethernet.Protocol; data : out Storage_Array) return Integer is
        s : int;
    begin
        s := recvfrom (self.fd, data'Address, data'Length, 0, System.Null_Address, System.Null_Address);

        for I in Storage_Offset (0) .. Storage_Offset (5) loop
            from (I) := data (I + 6);
        end loop;

        prot := ethernet.Protocol (Natural (data (12)) * 256 + Natural (data (13)));

        return Integer (s);
    end recv;

end relib.engine;
