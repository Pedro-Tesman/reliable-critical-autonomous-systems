with System.Storage_Elements; use System.Storage_Elements;
with Interfaces.C; use Interfaces.C;
with System; use System;
with RawSockets; use RawSockets;
with relib.ethernet;

package relib.engine is
	subtype MAC is ethernet.Address;
    subtype EthProtocol is ethernet.Protocol;

    type Engine is tagged limited record
		e_mac    : MAC;
		dest_mac : MAC := (others => 0);  -- persistent dest for sll_addr
		fd       : int;
		addr     : sockaddr_ll;

        epoll_fd : int := -1;
        event_fd : int := -1;
        running  : Boolean := True;
    end record; -- Just ethernet now

    procedure open (self : in out Engine);
    procedure stop (self : in out Engine);

    function send (self : in out Engine; to : in MAC; prot : EthProtocol; data : in Storage_Array) return Integer;
    function wait_for_packet (self : in out Engine; timeout : int := -1) return Boolean;
    function recv (self : in out Engine; from : out MAC; prot : out EthProtocol; data : out Storage_Array) return Integer;
end relib.engine;
