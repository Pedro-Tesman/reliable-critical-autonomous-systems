with Ada.Text_IO; use Ada.Text_IO;
with Interfaces; use Interfaces;
with IPC;        use IPC;
with RawSockets; use RawSockets;

package body relib.engine.IPCEngine is
    Magic_Word : constant Unsigned_32 := 16#5245_4C42#;  --  "RELB"
    Perm       : constant := 8#666#;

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
        origin_pid : int;
        isout        : Boolean;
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

    ---------------------------------------------------------------------------
    --  Announcement exchanged through the System V message queues.
    ---------------------------------------------------------------------------
    type Ann_Msg is record
        mtype : long;   --  mandatory, must be > 0
        id    : int;
        pid   : int;
        efd   : int;    --  the eventfd number in the sender's fd table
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
            declare
                R : constant int := DoOp (semid, num, -1, SEM_UNDO);
            begin
                if R = 0 then
                    exit;
                else
                    Put_Line ("DEBUG: Lock DoOp failed, R=" & R'Image);
                    Flush;
                end if;
            end;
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

    function Hex_Value (C : Character) return Unsigned_8 is
    begin
        case C is
            when '0' .. '9' => return Unsigned_8 (Character'Pos (C) - Character'Pos ('0'));
            when 'a' .. 'f' => return Unsigned_8 (Character'Pos (C) - Character'Pos ('a') + 10);
            when 'A' .. 'F' => return Unsigned_8 (Character'Pos (C) - Character'Pos ('A') + 10);
            when others     => raise Constraint_Error;
        end case;
    end Hex_Value;

    function Read_MAC (Iface : String) return MAC is
        Path : constant String := "/sys/class/net/" & Iface & "/address";
        File : File_Type;
        Line : String (1 .. 64);
        Last : Natural;
        Result : MAC := (others => 0);
        Idx    : Natural := Line'First;
        Byte_I : Natural := 0;
    begin
        Open (File, In_File, Path);
        Get_Line (File, Line, Last);
        Close (File);

        while Byte_I < MAC'Length loop
            while Idx <= Last and then Line (Idx) = ':' loop
                Idx := Idx + 1;
            end loop;

            exit when Idx + 1 > Last;

            declare
                Hi : constant Unsigned_8 := Hex_Value (Line (Idx));
                Lo : constant Unsigned_8 := Hex_Value (Line (Idx + 1));
            begin
                Result (Storage_Offset (Byte_I)) := Storage_Element ((Hi * 16) + Lo);
            end;

            Idx    := Idx + 2;
            Byte_I := Byte_I + 1;
        end loop;

        if Byte_I /= MAC'Length then
            raise Program_Error with "MAC malformed: " & Line (1 .. Last);
        end if;

        return Result;
    end Read_MAC;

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
    begin
        self.pid := RawSockets.getpid;
        self.e_mac := Read_MAC ("eth0");

        key := ftok (c_path'Address, 1);
        self.shmid := shmget (key, Ring_Bytes, IPC_CREAT + IPC_EXCL + Perm);
        creator := self.shmid >= 0;
        if not creator then
            self.shmid := shmget (key, Ring_Bytes, IPC_CREAT + Perm);
        end if;

        self.shmem := shmat (self.shmid, System.Null_Address, 0);

        -- semafore list get
        key := ftok (c_path'Address, 2);
        self.semid := semget (key, N_Sems, IPC_CREAT + IPC_EXCL + Perm);
        if self.semid >= 0 then
            ret := semctl (self.semid, int (Sem_Ring), SETVAL, 1);
            ret := semctl (self.semid, int (Sem_Reg), SETVAL, 1);
        else
            self.semid := semget (key, N_Sems, IPC_CREAT + Perm);
            if self.semid < 0 then
                Put_Line ("DEBUG: IPCEngine.open failed at semget");
                Put_Line ("DEBUG: IPCEngine.open failed at line 172");
                Flush;
                return;
            end if;
            --  semget cannot create and initialize atomically: wait until the
            --  creator has published the initial values (a held mutex also
            --  reads as 0, hence the bounded wait).
            while semctl (self.semid, int (Sem_Reg), GETVAL, 0) = 0
            loop
                delay 0.001;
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

                key := ftok (c_path'Address, 3);
                for I in 1 .. Integer (N_Proc) loop
                    ret := msgget (key + int (I), Perm);
                    if ret >= 0 then
                        ret := msgctl (ret, IPC_RMID, System.Null_Address);
                    end if;
                end loop;

                R.hdr.magic := Magic_Word;
            else
                while R.hdr.magic /= Magic_Word loop
                    delay 0.001;
                end loop;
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

        if self.id < 1 or else self.id > N_Proc then
            Put_Line ("DEBUG: IPCEngine.open failed at N_Proc limit");
            return;  --  more processes than the medium was sized for
        end if;

        -- message queue creation
        key := ftok (c_path'Address, 3);
        for I in 1 .. Integer (N_Proc) loop
            self.mqids (I) := msgget (key + int (I), IPC_CREAT + Perm);
            if self.mqids (I) < 0 then
                Put_Line ("DEBUG: IPCEngine.open failed at msgget");
                Put_Line ("DEBUG: IPCEngine.open failed at line 231");
                Flush;
                return;
            end if;
        end loop;

        -- epoll
        self.epoll_fd := epoll_create1 (0);
        if self.epoll_fd < 0 then
            Put_Line ("DEBUG: IPCEngine.open failed at epoll_create1");
            Put_Line ("DEBUG: IPCEngine.open failed at line 239");
            Flush;
            return;
        end if;

        self.event_fd := eventfd (0, int (Unsigned_32 (EFD_SEMAPHORE) or Unsigned_32 (EFD_NONBLOCK)));

        self.stop_fd := eventfd (0,
               int (Unsigned_32 (EFD_CLOEXEC) or Unsigned_32 (EFD_NONBLOCK)));
        if self.stop_fd < 0 then
            Put_Line ("DEBUG: IPCEngine.open failed at line 247");
            Flush;
            return;
        end if;

        -- Register eventfd
        ev.events := EPOLLIN or EPOLLET;
        ev.fd := self.event_fd;
        ev.pad := 0;
        if epoll_ctl (self.epoll_fd, EPOLL_CTL_ADD, self.event_fd, ev'Access) < 0
        then
            Put_Line ("DEBUG: IPCEngine.open failed at line 256");
            Flush;
            return;
        end if;

        ev.events := EPOLLIN;
        ev.fd := self.stop_fd;
        ev.pad := 0;
        if epoll_ctl (self.epoll_fd, EPOLL_CTL_ADD, self.stop_fd, ev'Access) < 0
        then
            Put_Line ("DEBUG: IPCEngine.open failed at line 264");
            Flush;
            return;
        end if;

        -- its own msgqueue should be filled with pid and id n-1 times
        self.efids (Integer (self.id)) := self.event_fd;

        ann.mtype := 1;
        ann.id := self.id;
        ann.pid := self.pid;
        ann.efd := self.event_fd;
        for I in 1 .. Integer (N_Proc) loop
            if int (I) /= self.id then
                ret := msgsnd (self.mqids (I), ann'Address, Ann_Payload, 0);
                if ret < 0 then
                    Put_Line ("DEBUG: IPCEngine.open failed at line 278");
                    Flush;
                    return;
                end if;
            end if;
        end loop;

        for I in 1 .. Integer (N_Proc) - 1 loop
            got :=
               msgrcv
                  (self.mqids (Integer (self.id)),
                   ann'Address,
                   Ann_Payload,
                   0,
                   0);
            if got /= Ann_Payload or else ann.id < 1 or else ann.id > N_Proc
            then
                Put_Line ("DEBUG: IPCEngine.open failed at msgrcv validation: got=" & got'Image & ", ann.id=" & ann.id'Image);
                Put_Line ("DEBUG: IPCEngine.open failed at line 294");
                Flush;
                return;
            end if;

            pfd := int (syscall (SYS_pidfd_open, long (ann.pid), 0, 0));
            if pfd < 0 then
                Put_Line ("DEBUG: IPCEngine.open failed at pidfd_open");
                Put_Line ("DEBUG: IPCEngine.open failed at line 300");
                Flush;
                return;
            end if;
            self.efids (Integer (ann.id)) :=
               int (syscall (SYS_pidfd_getfd, long (pfd), long (ann.efd), 0));
            ret := close (pfd);
            if self.efids (Integer (ann.id)) < 0 then
                Put_Line ("DEBUG: IPCEngine.open failed at pidfd_getfd");
                Put_Line ("DEBUG: IPCEngine.open failed at line 307");
                Flush;
                return;
            end if;
        end loop;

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

        if self.shmid >= 0 then
            ret := shmctl (self.shmid, IPC_RMID, System.Null_Address);
        end if;

        for I in 1 .. Integer (N_Proc) loop
            if self.mqids (I) >= 0 then
                ret := msgctl (self.mqids (I), IPC_RMID, System.Null_Address);
            end if;
        end loop;
    end stop;

    overriding
    procedure send
       (self : in out IPCEngine;
        to   : in MAC;
        prot : in EthProtocol;
        data : in Storage_Array;
        code : out Integer)
    is
        one   : aliased Unsigned_64 := 1;
        idx   : Integer;
        outs  : Boolean;
    begin
        code := -1;
        if self.shmem = System.Null_Address then
            return;
        end if;

        outs := to /= self.e_mac;
        declare
            R : Ring;
            pragma Import (Ada, R);
            for R'Address use self.shmem;
        begin
            Lock (self.semid, Sem_Ring);
            idx := Integer (R.hdr.w_seq);
            R.slots (idx).origin_pid := self.pid;
            R.slots (idx).isout := outs;
            R.slots (idx).frame := data;
            R.hdr.w_seq := (R.hdr.w_seq + 1) mod npos;
            Unlock (self.semid, Sem_Ring);
        end;

        for I in 1 .. Integer (N_Proc) loop
            if self.efids (I) >= 0 then
                if write (self.efids (I), one'Address, 8) = 8 then
                    null;
                end if;
            end if;
        end loop;

        code := 1;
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
            if self.r_seq /= R.hdr.w_seq then
                idx := Integer (self.r_seq);
                n := R.slots (idx).frame'Length;

                data := R.slots (idx).frame;
                self.r_seq := (self.r_seq + 1) mod npos;

                code := 1;
            else
                code := 0;
                return;
            end if;
        end;

        if n = 0 then
            return;
        end if;

        code := Integer (n);
    end recv;

    overriding function Get_MAC (self : IPCEngine) return MAC is
    begin
        return self.e_mac;
    end Get_MAC;

end relib.engine.IPCEngine;
