with Interfaces.C;
with System;

package IPC is
    use Interfaces.C;

    ---------------------------------------------------------------------------
    --  Commons
    ---------------------------------------------------------------------------
    IPC_CREAT  : constant := 8#1000#;  --  512
    IPC_EXCL   : constant := 8#2000#;  -- 1024
    IPC_NOWAIT : constant := 8#4000#;  -- 2048

    IPC_RMID   : constant := 0;
    IPC_SET    : constant := 1;
    IPC_STAT   : constant := 2;
    IPC_INFO   : constant := 3;

    ---------------------------------------------------------------------------
    --  Shared memory
    ---------------------------------------------------------------------------
    SHM_RDONLY : constant := 8#10000#;   --  4096
    SHM_RND    : constant := 8#20000#;   --  8192
    SHM_REMAP  : constant := 8#40000#;   -- 16384
    SHM_EXEC   : constant := 8#100000#;  -- 32768

    ---------------------------------------------------------------------------
    --  Semaphores
    ---------------------------------------------------------------------------
    GETPID   : constant := 11;
    GETVAL   : constant := 12;
    GETALL   : constant := 13;
    GETNCNT  : constant := 14;
    GETZCNT  : constant := 15;
    SETVAL   : constant := 16;
    SETALL   : constant := 17;
    SEM_STAT : constant := 18;
    SEM_INFO : constant := 19;

    SEM_UNDO : constant := 8#10000#;  -- 0x1000 = 4096

    ---------------------------------------------------------------------------
    --  Message queues
    ---------------------------------------------------------------------------
    MSG_NOERROR : constant := 8#1000#;  --  4096: trunca payload grande
    MSG_EXCEPT  : constant := 8#2000#;  --  8192: Linux: pega tipo != msgtyp
    MSG_COPY    : constant := 8#4000#;  -- 16384: Linux: copia sem remover

    ---------------------------------------------------------------------------
    --  Subtyping
    ---------------------------------------------------------------------------
    subtype key_t  is int;
    subtype pid_t  is int;
    subtype time_t is long;

    ---------------------------------------------------------------------------
    --  struct ipc_perm
    ---------------------------------------------------------------------------
    type ipc_perm is record
        key  : key_t;
        uid  : int;   --  uid_t
        gid  : int;   --  gid_t
        cuid : int;   --  uid_t
        cgid : int;   --  gid_t
        mode : unsigned_short;
        seq  : unsigned_short;
    end record;
    pragma Convention (C, ipc_perm);

    ---------------------------------------------------------------------------
    --  Semaphores: struct sembuf, semid_ds, semun
    ---------------------------------------------------------------------------
    type sembuf is record
        sem_num : unsigned_short;
        sem_op  : short;
        sem_flg : short;
    end record;
    pragma Convention (C, sembuf);

    type semid_ds is record
        sem_perm  : ipc_perm;
        sem_otime : time_t;
        sem_ctime : time_t;
        sem_nsems : unsigned_long;
    end record;
    pragma Convention (C, semid_ds);

    type semun (discr : int := 0) is record
        case discr is
            when 0 =>
                val   : int;
            when 1 =>
                buf   : System.Address;  --  semid_ds*
            when 2 =>
                array_ptr : System.Address;  --  unsigned short*
            when 3 =>
                buff : System.Address;  --  seminfo*
            when others =>
                null;
        end case;
    end record;
    pragma Unchecked_Union (semun);
    pragma Convention (C, semun);


    Msg_Max_Default : constant := 24;

    subtype Msg_Text is char_array (0 .. Msg_Max_Default - 1);

    type msgbuf is record
        mtype : long;
        mtext : Msg_Text;
    end record;
    pragma Convention (C, msgbuf);

    --  struct msqid_ds (Linux x86_64).
    type msqid_ds is record
        msg_perm   : ipc_perm;
        msg_stime  : time_t;
        msg_rtime  : time_t;
        msg_ctime  : time_t;
        msg_cbytes : unsigned_long;
        msg_qnum   : unsigned_long;
        msg_qbytes : unsigned_long;
        msg_lspid  : pid_t;
        msg_lrpid  : pid_t;
    end record;
    pragma Convention (C, msqid_ds);


    ---------------------------------------------------------------------------
    --  ftok
    ---------------------------------------------------------------------------
    function ftok (pathname : System.Address; proj_id : int) return int;
    pragma Import (C, ftok, "ftok");

    ---------------------------------------------------------------------------
    --  Shared memory
    ---------------------------------------------------------------------------
    function shmget (key : int; size : size_t; shmflg : int) return int;
    pragma Import (C, shmget, "shmget");

    function shmat (shmid : int; shmaddr : System.Address; shmflg : int)
        return System.Address;
    pragma Import (C, shmat, "shmat");

    function shmdt (shmaddr : System.Address) return int;
    pragma Import (C, shmdt, "shmdt");

    function shmctl (shmid : int; cmd : int; buf : System.Address) return int;
    pragma Import (C, shmctl, "shmctl");

    ---------------------------------------------------------------------------
    --  Semaphores
    ---------------------------------------------------------------------------
    function semget (key : key_t; nsems : int; semflg : int) return int;
    pragma Import (C, semget, "semget");

    function semop (semid : int; sops : System.Address; nsops : size_t)
        return int;
    pragma Import (C, semop, "semop");

    function semctl (semid : int; semnum : int; cmd : int; arg : int)
        return int;
    pragma Import (C, semctl, "semctl");

    ---------------------------------------------------------------------------
    --  Message queues
    ---------------------------------------------------------------------------
    function msgget (key : key_t; msgflg : int) return int;
    pragma Import (C, msgget, "msgget");

    function msgsnd (msqid  : int;
                     msgp   : System.Address;
                     msgsz  : size_t;
                     msgflg : int) return int;
    pragma Import (C, msgsnd, "msgsnd");

    function msgrcv (msqid  : int;
                     msgp   : System.Address;
                     msgsz  : size_t;
                     msgtyp : long;
                     msgflg : int) return size_t;
    pragma Import (C, msgrcv, "msgrcv");

    function msgctl (msqid : int; cmd : int; buf : System.Address)
        return int;
    pragma Import (C, msgctl, "msgctl");

end IPC;
