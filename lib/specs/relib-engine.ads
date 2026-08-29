with System.Storage_Elements; use System.Storage_Elements;
with Interfaces.C; use Interfaces.C;
with System; use System;
with RawSockets; use RawSockets;
with relib.ethernet;

package relib.engine is
	subtype MAC is ethernet.Address;

	type Engine is tagged limited record
		e_mac    : MAC;
		dest_mac : MAC := (others => 0);  -- persistent dest for sll_addr
		fd       : int;
		addr     : sockaddr_ll;

        epoll_fd : int := -1;
        event_fd : int := -1;
        running  : Boolean := True;
    end record; -- Just ethernet now

    subtype E is Engine; -- Relabeling

    function send (self : in out E; to : in MAC; prot : ethernet.Protocol; data : in Storage_Array) return Integer;
    function wait_for_packet (self : in out E; timeout : int := -1) return Boolean;
    function recv (self : in out E; from : out MAC; prot : out ethernet.Protocol; data : out Storage_Array) return Integer;

    procedure open (self : in out E);
    procedure stop (self : in out E);
end relib.engine;
