with Interfaces.C;
with Interfaces.C.Strings;
with System;

package IPC is
    use Interfaces.C;
    use Interfaces.C.Strings;

    IPC_CREAT  : constant := 8#1000#;  --  512
    IPC_EXCL   : constant := 8#2000#;  -- 1024
    IPC_NOWAIT : constant := 8#4000#;  -- 2048

    IPC_RMID   : constant := 0;
    IPC_SET    : constant := 1;
    IPC_STAT   : constant := 2;

    SHM_RDONLY : constant := 8#10000#;   --  4096
    SHM_RND    : constant := 8#20000#;   --  8192
    SHM_REMAP  : constant := 8#40000#;   -- 16384
    SHM_EXEC   : constant := 8#100000#;  -- 32768

    function shmget (key : int; size : size_t; shmflg : int) return int;
    pragma Import (C, shmget, "shmget");

    function shmat (shmid : int; shmaddr : System.Address; shmflg  : int) return System.Address;
    pragma Import (C, shmat, "shmat");

    function shmdt (shmaddr : System.Address) return int;
    pragma Import (C, shmdt, "shmdt");

    function shmctl (shmid : int; cmd : int; buf : System.Address) return int;
    pragma Import (C, shmctl, "shmctl");

    function ftok (pathname : chars_ptr; proj_id  : int) return int;
    pragma Import (C, ftok, "ftok");

end IPC;
