with relib.ethernet; use relib.ethernet;

package relib.Engine.IPCEngine with SPARK_Mode => On is
    pragma Elaborate_Body;

    npos      : constant := 256;   --  slots of the circular queue
    Max_Nproc : constant := 16;
    Frame_Max : constant := relib.ethernet.MTU;  --  biggest frame a slot can hold

    type Queue_array is array (1 .. Max_Nproc) of int;
    type Efd_array is array (1 .. Max_Nproc) of int;
    type IPCEngine is new Engine with record
        nproc    : int := 3;       --  processes sharing the medium
        e_mac    : MAC;
        dest_mac : MAC := (others => 0);

        epoll_fd : int := -1;
        event_fd : int := -1;   --  "new frame" bell, shared with the peers
        stop_fd  : int := -1;   --  local only, wakes up wait_for_packet

        shmem : System.Address := System.Null_Address;
        semid : int := -1;
        shmid : int := -1;
        mqids : Queue_array := (others => -1);
        efids : Efd_array := (others => -1);

        id      : int := 0;  --  1 .. nproc, claimed at open
        pid     : int := 0;
        r_seq   : Interfaces.Unsigned_64 := 0;  --  own read cursor
        running : Boolean := True;
    end record;

    overriding procedure open (self : in out IPCEngine);
    overriding procedure stop (self : in out IPCEngine);

    overriding procedure send (self : in out IPCEngine; to : in MAC; prot : EthProtocol; data : in Storage_Array; code : out Integer);
    overriding procedure wait_for_packet (self : in out IPCEngine; timeout : int := -1; isUp : out Boolean);
    overriding procedure recv (self : in out IPCEngine; from : out MAC; prot : out EthProtocol; data : out Storage_Array; code : out Integer);
    overriding function get_mac (self : IPCEngine) return MAC;

end relib.engine.IPCEngine;
