with System.Storage_Elements; use System.Storage_Elements;
with Interfaces.C; use Interfaces.C;
with concurrency; use concurrency;
with System; use System;
with RawSockets; use RawSockets;

package relib.engine is
	type MAC is new Storage_Array(0..5);

	type Engine is tagged limited record
		e_mac	: MAC;
		fd	: int;
		buffer	: System.Address;
		buflen	: int;
		addr: sockaddr_ll;

		sem : Semaphore(10);
	end record; -- Just ethernet now
	subtype E is Engine; -- Relabeling

  	procedure send(self: in out E; to:in MAC; data :in Storage_Array);
	procedure recv(self: in out E; from:out MAC; data :out Storage_Array);
	procedure open(self: in out E);
end relib.engine;
