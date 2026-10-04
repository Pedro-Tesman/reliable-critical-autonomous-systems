with Interfaces; use Interfaces;

package body relib.engine.NetEngine is
    overriding
    procedure open (self : in out NetEngine) is
        ifr     : ifreq;
        ret     : int;
        flags   : int;
        ev      : aliased epoll_event;
        ifr_mac : aliased RawSockets.ifreq_hw;
    begin
        -- open fd (file descriptor)
        self.fd := socket (AF_PACKET, SOCK_RAW, ETH_P_ALL);
        if self.fd < 0 then
            return;
        end if;

        -- get interface
        ifr.ifr_name (1 .. 5) := Interfaces.C.To_C ("eth0");
        ret := ioctl (self.fd, RawSockets.SIOCGIFINDEX, ifr'Address);
        if ret < 0 then
            return;
        end if;

        self.addr.sll_family := AF_PACKET;
        self.addr.sll_ifindex := ifr.ifr_ifindex;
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

        -- eventfd
        self.event_fd :=
           eventfd
              (0,
               int (Unsigned_32 (EFD_CLOEXEC) or Unsigned_32 (EFD_NONBLOCK)));
        if self.event_fd < 0 then
            return;
        end if;

        -- set edge-trigger
        ev.events := EPOLLIN or EPOLLET;
        ev.fd := self.fd;
        ev.pad := 0;
        if epoll_ctl (self.epoll_fd, EPOLL_CTL_ADD, self.fd, ev'Access) < 0
        then
            return;
        end if;

        -- Register eventfd
        ev.events := EPOLLIN;
        ev.fd := self.event_fd;
        ev.pad := 0;
        if epoll_ctl (self.epoll_fd, EPOLL_CTL_ADD, self.event_fd, ev'Access)
           < 0
        then
            return;
        end if;

        ifr_mac.ifr_name := ifr.ifr_name;
        ret := ioctl (self.fd, RawSockets.SIOCGIFHWADDR, ifr_mac'Address);
        if ret = 0 then
            for I in Storage_Offset (0) .. Storage_Offset (5) loop
                self.e_mac (I) :=
                   Storage_Element
                      (Interfaces.C.char'Pos
                          (ifr_mac.ifr_hwaddr.sa_data (size_t (I + 1))));
            end loop;
        end if;
        self.running := True;

    end open;

    overriding
    procedure stop (self : in out NetEngine) is
        val : aliased Unsigned_64 := 1;
    begin
        if self.event_fd /= -1 then
            if write (self.event_fd, val'Address, 8) = 8 then
                null;
            end if;
        end if;
    end stop;

    overriding
    procedure send
       (self : in out NetEngine;
        to   : in MAC;
        prot : EthProtocol;
        data : in Storage_Array;
        code : out Integer)
    is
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

        self.dest_mac := to;
        self.addr.sll_addr := self.dest_mac'Address;
        self.addr.sll_halen := 6;

        s :=
           sendto
              (sockfd    => self.fd,
               buf       => Frame'Address,
               len       => Frame'Length,
               flags     => 0,
               dest_addr => self.addr'Address,
               addrlen   => self.addr'Size / 8);

        code := Integer (s);
    end send;

    overriding
    function get_mac (self : NetEngine) return MAC is
    begin
        return self.e_mac;
    end get_mac;

    overriding
    procedure wait_for_packet
       (self : in out NetEngine; timeout : int := -1; isUp : out Boolean)
    is
        events : array (1 .. 1) of aliased epoll_event;
        nfds   : int;
        fd     : int;
        val    : aliased Unsigned_64;
    begin
        isUp := False;
        if not self.running then
            return;
        end if;

        nfds := epoll_wait (self.epoll_fd, events'Address, 1, timeout);
        if nfds <= 0 then
            return;
        end if;

        fd := events (1).fd;

        if fd = self.event_fd then
            if read (self.event_fd, val'Address, 8) = 8 then
                self.running := False;
            end if;
            isUp := False;
        elsif fd = self.fd then
            isUp := True;
        end if;
    end wait_for_packet;

    overriding
    procedure recv
       (self : in out NetEngine;
        from : out MAC;
        prot : out EthProtocol;
        data : out Storage_Array;
        code : out Integer)
    is
        raw      : Natural;
        Eth_Hdr  : constant := 14;
        incoming :
           Storage_Array (0 .. Storage_Offset (data'Length + Eth_Hdr - 1));
    begin
        from := (others => 0);
        prot := EthProtocol'First;

        loop
            code :=
               Integer
                  (recvfrom
                      (self.fd,
                       incoming'Address,
                       incoming'Length,
                       0,
                       System.Null_Address,
                       System.Null_Address));

            if code < Eth_Hdr then
                return;
            end if;

            for I in Storage_Offset (0) .. Storage_Offset (5) loop
                from (I) := incoming (I + 6);
            end loop;

            if from (0) = self.e_mac (0)
               and then from (1) = self.e_mac (1)
               and then from (2) = self.e_mac (2)
               and then from (3) = self.e_mac (3)
               and then from (4) = self.e_mac (4)
               and then from (5) = self.e_mac (5)
            then
                -- Loopback packet. Do not return, just loop and read the next one.
                null;
            else
                raw := Natural (incoming (12)) * 256 + Natural (incoming (13));
                if raw >= Natural (EthProtocol'First) then
                    prot := EthProtocol (raw);
                end if;

                data :=
                   incoming
                      (Storage_Offset (Eth_Hdr)
                       .. Storage_Offset (Eth_Hdr) + Storage_Offset (data'Length) - 1);
                code := code - Eth_Hdr;
                return;
            end if;
        end loop;
    end recv;
end relib.engine.NetEngine;
