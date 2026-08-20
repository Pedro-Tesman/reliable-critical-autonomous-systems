with Ada.Storage_Elements; use Ada.Storage_Elements;
with concurrency; use concurrency;
with RawSockets; use RawSockets;
with System;

package body relib.engine is

	function open(self:E) is
	declare
		fd	: Integer;
		ifr	: Ifreq;
	begin
		fd := open(AF_PACKET; SOCK_RAW; 3);

		return fd;
	end;

	function send(self:E; to:in MAC; data :in Storage_Array) is
	begin

	end;

	function recv(self:E; from:out MAC; data :out Storage_Array) is
	begin

	end;

end relib.engine;
