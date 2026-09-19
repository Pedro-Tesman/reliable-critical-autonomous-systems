with RawSockets; use RawSockets;

package relib.Engine.IPCEngine with SPARK_Mode => On is
    pragma Elaborate_Body;

    npos  : constant := 256;
    nproc : constant := 3;
    type Queue_array is array (1 .. nproc) of int;
    type Efd_array is array (1 .. nproc) of int;
    type IPCEngine is new Engine with record
        e_mac    : MAC;
        dest_mac : MAC := (others => 0);

        epoll_fd : int := -1;
        event_fd : int := -1;

        shmem : System.Address;
        semid : int;
        shmid : int;
        mqids : Queue_array;
        efids : Efd_array;
        running  : Boolean := True;
    end record;

    overriding procedure open (self : in out IPCEngine);
    overriding procedure stop (self : in out IPCEngine);

    overriding procedure send (self : in out IPCEngine; to : in MAC; prot : EthProtocol; data : in Storage_Array; code : out Integer);
    overriding procedure wait_for_packet (self : in out IPCEngine; timeout : int := -1; isUp : out Boolean);
    overriding procedure recv (self : in out IPCEngine; from : out MAC; prot : out EthProtocol; data : out Storage_Array; code : out Integer);

end relib.engine.IPCEngine;
