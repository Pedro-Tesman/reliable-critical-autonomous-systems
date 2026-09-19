with Interfaces; use Interfaces;
with IPC; use IPC;

package body relib.engine.IPCEngine is

    function DoOp (semid : int; num : unsigned_short; op : short; flg : short)
                   return int is
        Buf : aliased sembuf := (sem_num => num, sem_op  => op, sem_flg => flg);
    begin
        return semop (semid, Buf'Address, 1);
    end DoOp;

    overriding procedure open (self : in out IPCEngine) is
        path : constant String := "."; -- Actual dir

        key : int;
        ev    : aliased epoll_event;
    begin
        -- shared memory get
        key := ftok (to_c (path)'Address, 1);
        self.shmid := shmget (key, 1024, IPC_CREAT);
        self.shmem := shmat (self.shmid, System.Null_Address, 0);

        -- semafore list get
        key := ftok (to_c (path)'Address, 2);
        self.semid := semget (key, nproc, IPC_CREAT);

        -- message queue creation
        key := ftok (to_c (path)'Address, 3);
        for I in 1 .. nproc loop
            self.mqids (I) := msgget (key + int (I), IPC_CREAT);
        end loop;

        -- epoll
        self.epoll_fd := epoll_create1 (0);
        if self.epoll_fd < 0 then
            return;
        end if;

        -- eventfd
        self.event_fd := eventfd (0, int (Unsigned_32 (EFD_CLOEXEC) or Unsigned_32 (EFD_NONBLOCK)));
        if self.event_fd < 0 then
            return;
        end if;

        -- Register eventfd
        ev.events := EPOLLIN or EPOLLET;
        ev.fd     := self.event_fd;
        ev.pad    := 0;
        if epoll_ctl (self.epoll_fd, EPOLL_CTL_ADD, self.event_fd, ev'Access) < 0 then
            return;
        end if;

        -- its own msgqueue should be filled with pid and id n-1 times
        for I in 1 .. nproc loop
            null;
            -- should read the others queues to obtain others fds
            -- should write down the eventfd at self.efids
        end loop;

        self.running := True;
    end open;

    overriding procedure stop (self : in out IPCEngine) is
    begin
        null; -- @TODO
    end stop;

    overriding procedure send (self : in out IPCEngine; to : in MAC; prot : EthProtocol; data : in Storage_Array; code : out Integer) is
        Frame : Storage_Array (0 .. 13 + data'Length);
        s     : int;
        ret   : int;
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

        -- @TODO
        -- 0 is the universal empty semaphore
        -- it should be a post on it, subsequent
        -- of multiple warnings about new data
        -- over all eventfd.
        -- 1 is the buffer muttex

        ret := doop (self.semid, 0, 1, SEM_UNDO);
        if ret = -1 then
            null;
        end if;

        ret := doop (self.semid, 1, -1, SEM_UNDO);
        if ret = -1 then
            null;
        end if;

        -- write at self.shmem at index i (consider data'lenght always 64)
        -- where is i? maybe we can accordd it is first 2 bytes of shmem
        -- (the remaining, the buffer)

        ret := doop (self.semid, 1, 1, SEM_UNDO);
        if ret = -1 then
            null;
        end if;

        -- here, post on all consumer (full semaphores)
        -- after that, notify all in all eventfd (except by ourselfs)!!

        code := Integer (s);
    end send;

    overriding procedure wait_for_packet (self : in out IPCEngine; timeout : int := -1; isUp : out Boolean) is
        events : array (1 .. 1) of aliased epoll_event;
        nfds   : int;
        fd     : int;
        val    : aliased Unsigned_64;
    begin
        if not self.running then
            isUp := False;
        end if;

        nfds := epoll_wait (self.epoll_fd, events'Address, 1, timeout);
        if nfds <= 0 then
            isUp := False;
        end if;

        fd := events (1).fd;

        if fd = self.event_fd then -- verify the value of eventfd: if it is
            if read (self.event_fd, val'Address, 8) = 8 then
                self.running := False;
            end if;
            isUp := False;
        else
            isUp := False;
        end if;
    end wait_for_packet;

    overriding procedure recv (self : in out IPCEngine; from : out MAC; prot : out EthProtocol; data : out Storage_Array; code : out Integer) is
    begin
        null; -- @TODO
              -- the inverse of send method,
              -- but instead we should wait on
              -- our own semaphore (our consumer full sem)
    end recv;
end relib.engine.IPCEngine;
