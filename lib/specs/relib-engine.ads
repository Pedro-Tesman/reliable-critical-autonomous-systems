with System.Storage_Elements; use System.Storage_Elements;
with Interfaces.C; use Interfaces.C;
with concurrency; use concurrency;
with System; use System;

package relib.engine is
	type MAC is new Storage_Array(0..6);

	type Engine is tagged limited record
		mac	: System.Address;
		fd	: int;
		buffer	: System.Address;
		buflen	: int;

		sem : Semaphore(10);
	end record; -- Just ethernet now
	subtype E is Engine; -- Relabeling

  	function send(self: in out E; to:in MAC; data :in Storage_Array) return Boolean;
	function recv(self: in out E; from:out MAC; data :out Storage_Array) return Boolean;
	procedure open(self: in out E);
end relib.engine;
