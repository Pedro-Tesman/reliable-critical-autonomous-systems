with Interfaces.C; use Interfaces.C;
with Ada.Text_IO; use Ada.Text_IO;
with IPC; use IPC;

procedure test_shm is
   function strerror (errnum : int) return Strings.chars_ptr;
   pragma Import (C, strerror, "strerror");

   function get_errno return int;
   pragma Import (C, get_errno, "__get_errno");

   key : key_t := 16777218;
   size : size_t := 395280;
   shmid : int;
begin
   Put_Line ("Testing shmget...");
   shmid := shmget (key, size, IPC_CREAT + IPC_EXCL + 8#666#);
   Put_Line ("shmid = " & int'Image(shmid));
   if shmid < 0 then
      Put_Line ("errno = " & int'Image(get_errno));
   end if;
end test_shm;
