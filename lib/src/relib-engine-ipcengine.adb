with Interfaces; use Interfaces;
with IPC;        use IPC;
with RawSockets; use RawSockets;
with Ada.Text_IO;

package body relib.engine.IPCEngine is

    ---------------------------------------------------------------------------
    --  The medium: a circular queue of npos slots living in shared memory.
    --
    --  Every slot is a message M = {origin, payload}: origin_pid/origin_mac
    --  identify the producer (so the frame can be answered) and frame/len are
    --  the payload, i.e. the very same ethernet frame NetEngine would put on
    --  the wire.  seq is the absolute sequence number of the frame, which is
    --  what makes the queue a broadcast bus: every process keeps its own read
    --  cursor (r_seq) and therefore sees every frame, exactly like a NIC in
    --  promiscuous mode.  Filtering by destination MAC stays where it already
    --  was, one layer above.
    ---------------------------------------------------------------------------

    Magic_Word : constant Unsigned_32 := 16#5245_4C42#;  --  "RELB"
    Perm       : constant := 8#666#;

    --  0 is the queue mutex, 1 is the registration mutex.
    Sem_Ring : constant unsigned_short := 0;
    Sem_Reg  : constant unsigned_short := 1;
    N_Sems   : constant := 2;

    type Header is record
        magic : Unsigned_32;
        n_reg : Unsigned_32;   --  how many processes already claimed an id
        w_seq : Unsigned_64;   --  next sequence number to be produced
    end record;
    pragma Convention (C, Header);
    pragma Volatile (Header);

    type Slot is record
        seq        : Unsigned_64;
        origin_pid : int;
        origin_mac : MAC;
        len        : Unsigned_32;
        frame      : Storage_Array (0 .. Frame_Max - 1);
    end record;
    pragma Convention (C, Slot);

    type Slot_Array is array (0 .. npos - 1) of Slot;

    type Ring is record
        hdr   : Header;
        slots : Slot_Array;
    end record;
    pragma Convention (C, Ring);

    Ring_Bytes : constant size_t := size_t (Ring'Max_Size_In_Storage_Elements);

    Shm_Failed : constant System.Address := System'To_Address (-1);

    ---------------------------------------------------------------------------
    --  Announcement exchanged through the System V message queues.
    ---------------------------------------------------------------------------
    type Ann_Msg is record
        mtype : long;   --  mandatory, must be > 0
        id    : int;
        pid   : int;
        efd   : int;    --  the eventfd number *in the sender's* fd table
    end record;
    pragma Convention (C, Ann_Msg);

    Ann_Payload : constant size_t := size_t (3 * (int'Size / 8));

    ---------------------------------------------------------------------------
    --  pidfd_open/pidfd_getfd (Linux >= 5.6) have no glibc wrapper on older
    --  distributions, so they are reached through syscall(2) directly.
    ---------------------------------------------------------------------------
    SYS_pidfd_open  : constant := 434;
    SYS_pidfd_getfd : constant := 438;

    EFD_SEMAPHORE : constant := 16#1#;

    function syscall (num : long; a1 : long; a2 : long; a3 : long) return long;
    pragma Import (C, syscall, "syscall");

    function DoOp
       (semid : int; num : unsigned_short; op : short; flg : short) return int
    is
        Buf : aliased sembuf := (sem_num => num, sem_op => op, sem_flg => flg);
    begin
        return semop (semid, Buf'Address, 1);
    end DoOp;

    procedure Lock (semid : int; num : unsigned_short) is
    begin
        loop
            exit when semid < 0;              --  nothing to lock on
            exit when DoOp (semid, num, -1, SEM_UNDO) = 0;
        end loop;                             --  retry on EINTR
    end Lock;

    procedure Unlock (semid : int; num : unsigned_short) is
        ret : int;
        pragma Unreferenced (ret);
    begin
        if semid >= 0 then
            ret := DoOp (semid, num, 1, SEM_UNDO);
        end if;
    end Unlock;

    --  Protocol::Physical_Address of a process.  Locally administered unicast
    --  (0x02), then the id and the pid: unique inside the VM, and it does not
    --  ask any other VM to know about our pids.
    function Mac_Of (id : int; pid : int) return MAC is
        P : constant Unsigned_32 := Unsigned_32 (pid);
    begin
        return
           (16#02#,
            Storage_Element (id mod 256),
            Storage_Element (Shift_Right (P, 24) and 16#FF#),
            Storage_Element (Shift_Right (P, 16) and 16#FF#),
            Storage_Element (Shift_Right (P, 8) and 16#FF#),
            Storage_Element (P and 16#FF#));
    end Mac_Of;

    overriding
    procedure open (self : in out IPCEngine) is
        path   : constant String := ".";  -- Actual dir
        c_path : aliased constant char_array := To_C (path);

        key     : int;
        ev      : aliased epoll_event;
        ann     : aliased Ann_Msg;
        creator : Boolean;
        ret     : int;
        got     : size_t;
        pfd     : int;
        tries   : Natural;
    begin
        self.pid := RawSockets.getpid;  --  IPC.GETPID hides it

        -- shared memory get: the one that manages to create it is the one
        -- that initializes it, everybody else waits for the magic word.
        key := ftok (c_path'Address, 1);
        self.shmid := shmget (key, Ring_Bytes, IPC_CREAT + IPC_EXCL + Perm);
        creator := self.shmid >= 0;
        if not creator then
            self.shmid := shmget (key, Ring_Bytes, IPC_CREAT + Perm);
        end if;
        if self.shmid < 0 then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (148));
            return;
        end if;

        self.shmem := shmat (self.shmid, System.Null_Address, 0);
        if self.shmem = Shm_Failed or else self.shmem = System.Null_Address
        then
            self.shmem := System.Null_Address;
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (155));
            return;
        end if;

        -- semafore list get
        key := ftok (c_path'Address, 2);
        self.semid := semget (key, N_Sems, IPC_CREAT + IPC_EXCL + Perm);
        if self.semid >= 0 then
            ret := semctl (self.semid, int (Sem_Ring), SETVAL, 1);
            ret := semctl (self.semid, int (Sem_Reg), SETVAL, 1);
        else
            self.semid := semget (key, N_Sems, IPC_CREAT + Perm);
            if self.semid < 0 then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (167));
                return;
            end if;
            --  semget cannot create and initialize atomically: wait until the
            --  creator has published the initial values (a held mutex also
            --  reads as 0, hence the bounded wait).
            tries := 0;
            while tries < 1000
               and then semctl (self.semid, int (Sem_Reg), GETVAL, 0) = 0
            loop
                delay 0.001;
                tries := tries + 1;
            end loop;
        end if;

        declare
            R : Ring;
            pragma Import (Ada, R);
            for R'Address use self.shmem;
        begin
            if creator then
                R.hdr.n_reg := 0;
                R.hdr.w_seq := 0;
                for I in R.slots'Range loop
                    R.slots (I).seq := 0;
                end loop;

                --  message queues left over by a previous run would be read as
                --  if they were announcements of this one, so the creator wipes
                --  them before anyone is allowed in.
                key := ftok (c_path'Address, 3);
                for I in 1 .. nproc loop
                    ret := msgget (key + int (I), Perm);
                    if ret >= 0 then
                        ret := msgctl (ret, IPC_RMID, System.Null_Address);
                    end if;
                end loop;

                R.hdr.magic := Magic_Word;
            else
                tries := 0;
                while tries < 1000 and then R.hdr.magic /= Magic_Word loop
                    delay 0.001;
                    tries := tries + 1;
                end loop;
                if R.hdr.magic /= Magic_Word then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (212));
                    return;
                end if;
            end if;

            --  claim an identity...
            Lock (self.semid, Sem_Reg);
            self.id := int (R.hdr.n_reg) + 1;
            R.hdr.n_reg := R.hdr.n_reg + 1;
            Unlock (self.semid, Sem_Reg);

            --  ...and start reading from the current tail, so that whatever
            --  was produced before we attached is not delivered to us.
            Lock (self.semid, Sem_Ring);
            self.r_seq := R.hdr.w_seq;
            Unlock (self.semid, Sem_Ring);
        end;

        if self.id < 1 or else self.id > nproc then
            return;  --  more processes than the medium was sized for

        end if;

        self.e_mac := Mac_Of (self.id, self.pid);

        -- message queue creation
        key := ftok (c_path'Address, 3);
        for I in 1 .. nproc loop
            self.mqids (I) := msgget (key + int (I), IPC_CREAT + Perm);
            if self.mqids (I) < 0 then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (241));
                return;
            end if;
        end loop;

        -- epoll
        self.epoll_fd := epoll_create1 (0);
        if self.epoll_fd < 0 then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (248));
            return;
        end if;

        -- eventfd: EFD_SEMAPHORE so that one read means exactly one frame
        -- announced, and no wake up is ever collapsed into another.
        self.event_fd :=
           eventfd
              (0,
               int
                  (Unsigned_32 (EFD_SEMAPHORE) or Unsigned_32 (EFD_NONBLOCK)));
        if self.event_fd < 0 then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (259));
            return;
        end if;

        self.stop_fd :=
           eventfd
              (0,
               int (Unsigned_32 (EFD_CLOEXEC) or Unsigned_32 (EFD_NONBLOCK)));
        if self.stop_fd < 0 then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (267));
            return;
        end if;

        -- Register eventfd
        ev.events := EPOLLIN;
        ev.fd := self.event_fd;
        ev.pad := 0;
        if epoll_ctl (self.epoll_fd, EPOLL_CTL_ADD, self.event_fd, ev'Access)
           < 0
        then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (277));
            return;
        end if;

        ev.events := EPOLLIN;
        ev.fd := self.stop_fd;
        ev.pad := 0;
        if epoll_ctl (self.epoll_fd, EPOLL_CTL_ADD, self.stop_fd, ev'Access)
           < 0
        then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (286));
            return;
        end if;

        -- its own msgqueue should be filled with pid and id n-1 times
        self.efids (Integer (self.id)) := self.event_fd;

        ann.mtype := 1;
        ann.id := self.id;
        ann.pid := self.pid;
        ann.efd := self.event_fd;
        for I in 1 .. nproc loop
            if int (I) /= self.id then
                ret := msgsnd (self.mqids (I), ann'Address, Ann_Payload, 0);
                if ret < 0 then
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (300));
                    return;
                end if;
            end if;
        end loop;

        -- should read the others queues to obtain others fds
        -- should write down the eventfd at self.efids
        --
        -- this is a rendezvous: open only returns once the nproc processes
        -- have announced themselves.
        for I in 1 .. nproc - 1 loop
            got :=
               msgrcv
                  (self.mqids (Integer (self.id)),
                   ann'Address,
                   Ann_Payload,
                   0,
                   0);
            if got /= Ann_Payload or else ann.id < 1 or else ann.id > nproc
            then
                Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "msgrcv fail");
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (321));
                return;
            end if;

            pfd := int (syscall (SYS_pidfd_open, long (ann.pid), 0, 0));
            if pfd < 0 then
                Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "pidfd_open fail pid=" & Integer'Image (Integer (ann.pid)));
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (327));
                return;
            end if;
            self.efids (Integer (ann.id)) :=
               int (syscall (SYS_pidfd_getfd, long (pfd), long (ann.efd), 0));
            ret := close (pfd);
            if self.efids (Integer (ann.id)) < 0 then
                Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "pidfd_getfd fail efd=" & Integer'Image (Integer (ann.efd)));
            Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, "Early return at line " & Integer'Image (334));
                return;
            end if;
        end loop;

        Ada.Text_IO.Put_Line ("IPCEngine OPEN SUCCESS");
        self.running := True;
    end open;

    overriding
    procedure stop (self : in out IPCEngine) is
        val : aliased Unsigned_64 := 1;
        ret : int;
        pragma Unreferenced (ret);
    begin
        if self.stop_fd /= -1 then
            if write (self.stop_fd, val'Address, 8) = 8 then
                null;
            end if;
        end if;

        --  System V objects outlive the processes, and a stale segment would
        --  make the next run find n_reg already exhausted.  Marking them for
        --  removal here frees the keys as soon as everybody detaches.
        if self.shmid >= 0 then
            ret := shmctl (self.shmid, IPC_RMID, System.Null_Address);
        end if;
        --  the semaphore set is deliberately NOT removed: a peer still
        --  draining the queue would get EIDRM on every semop.  SEM_UNDO keeps
        --  it balanced at 1/1, so the next run just reuses it as is.
        for I in 1 .. nproc loop
            if self.mqids (I) >= 0 then
                ret := msgctl (self.mqids (I), IPC_RMID, System.Null_Address);
            end if;
        end loop;
    end stop;

    overriding
    procedure send
       (self : in out IPCEngine;
        to   : in MAC;
        prot : EthProtocol;
        data : in Storage_Array;
        code : out Integer)
    is
        Frame : Storage_Array (0 .. 13 + data'Length);
        len   : constant Storage_Offset := Frame'Length;
        one   : aliased Unsigned_64 := 1;
        idx   : Integer;
    begin
        code := -1;
        if self.shmem = System.Null_Address or else len > Frame_Max then
            return;
        end if;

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

        --  producing: one single mutex (semaphore 0) is enough, the queue
        --  never blocks the producer.  A slot whose consumers are too slow is
        --  simply run over, which is exactly what a real NIC does.
        declare
            R : Ring;
            pragma Import (Ada, R);
            for R'Address use self.shmem;
        begin
            Lock (self.semid, Sem_Ring);
            idx := Integer (R.hdr.w_seq mod npos);
            R.slots (idx).seq := R.hdr.w_seq;
            R.slots (idx).origin_pid := self.pid;
            R.slots (idx).origin_mac := self.e_mac;
            R.slots (idx).len := Unsigned_32 (len);
            R.slots (idx).frame (0 .. len - 1) := Frame;
            R.hdr.w_seq := R.hdr.w_seq + 1;
            Unlock (self.semid, Sem_Ring);
        end;

        --  ring everybody's bell, ourselves included: the medium is a bus and
        --  our own frames must be walked over (and dropped) by our NIC just
        --  like they are on `lo`.
        for I in 1 .. nproc loop
            if self.efids (I) >= 0 then
                if write (self.efids (I), one'Address, 8) = 8 then
                    null;
                end if;
            end if;
        end loop;

        code := Integer (len);
    end send;

    overriding procedure wait_for_packet
       (self : in out IPCEngine; timeout : int := -1; isUp : out Boolean)
    is
        events : array (1 .. 2) of epoll_event;
        nfds   : int;
        buf    : Storage_Array (1 .. 8);
    begin
        isUp := False;
        if not self.running then
            return;
        end if;

        nfds := epoll_wait (self.epoll_fd, events'Address, 2, timeout);
        if nfds < 0 then
            return;
        end if;

        for I in 1 .. nfds loop
            if events (Integer (I)).fd = self.event_fd then
                if read (self.event_fd, buf'Address, 8) = 8 then
                    isUp := True;
                    return;
                end if;
            elsif events (Integer (I)).fd = self.stop_fd then
                isUp := False;
                return;
            end if;
        end loop;
    end wait_for_packet;

    overriding
    procedure recv
       (self : in out IPCEngine;
        from : out MAC;
        prot : out EthProtocol;
        data : out Storage_Array;
        code : out Integer)
    is
        n   : Storage_Offset := 0;
        idx : Integer;
        raw : Natural;
    begin
        from := (others => 0);
        prot := EthProtocol'First;
        code := -1;
        if self.shmem = System.Null_Address then
            return;
        end if;

        declare
            R : Ring;
            pragma Import (Ada, R);
            for R'Address use self.shmem;
        begin
            Lock (self.semid, Sem_Ring);

            if self.r_seq < R.hdr.w_seq then
                --  lapped by the producers: the frames we missed are lost,
                --  resynchronize on the oldest one still alive.
                if R.hdr.w_seq - self.r_seq > npos then
                    self.r_seq := R.hdr.w_seq - npos;
                end if;

                idx := Integer (self.r_seq mod npos);
                n := Storage_Offset (R.slots (idx).len);
                if n > data'Length then
                    n := data'Length;
                end if;
                data (data'First .. data'First + n - 1) :=
                   R.slots (idx).frame (0 .. n - 1);
                from := R.slots (idx).origin_mac;  --  M = {origin, payload}
                self.r_seq := self.r_seq + 1;
            end if;

            Unlock (self.semid, Sem_Ring);
        end;

        if n = 0 then
            return;  --  spurious wake up, nothing was there for us

        end if;

        if n >= 14 then
            --  EthProtocol starts at 16#0600#, so a bogus ethertype must not
            --  be converted blindly (it would raise Constraint_Error).
            raw :=
               Natural (data (data'First + 12))
               * 256
               + Natural (data (data'First + 13));
            if raw >= Natural (EthProtocol'First) then
                prot := EthProtocol (raw);
            end if;
        end if;
        code := Integer (n);
    end recv;

    overriding function get_mac (self : IPCEngine) return MAC is
    begin
        return self.e_mac;
    end get_mac;

end relib.engine.IPCEngine;
