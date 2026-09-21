with RawSockets; use RawSockets;

package relib.Engine.NetEngine with SPARK_Mode => On is
    pragma Elaborate_Body;

    type NetEngine is new Engine with record
        e_mac    : MAC;
        dest_mac : MAC := (others => 0);
        fd       : int;
        addr     : sockaddr_ll;

        epoll_fd : int := -1;
        event_fd : int := -1;
        running  : Boolean := True;
    end record;

    overriding procedure open (self : in out NetEngine);
    overriding procedure stop (self : in out NetEngine);

    overriding procedure send (self : in out NetEngine; to : in MAC; prot : EthProtocol; data : in Storage_Array; code : out Integer);
    overriding procedure wait_for_packet (self : in out NetEngine; timeout : int := -1; isUp : out Boolean);
    overriding procedure recv (self : in out NetEngine; from : out MAC; prot : out EthProtocol; data : out Storage_Array; code : out Integer);
    overriding function get_mac (self : NetEngine) return MAC;

end relib.engine.NetEngine;
