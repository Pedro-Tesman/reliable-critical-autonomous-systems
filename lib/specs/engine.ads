with Ada.Storage_Elements; use Ada.Storage_Elements;
with concurrency; use concurrency;
with RawSockets; use RawSockets;
with System;

package relib.engine is
	type MAC is Storage_Array(0..6)

	type Engine is record
		mac : System.Address;
		sem : Semaphore(10);
	end record; -- Just ethernet now
	subtype E is Engine -- Relabeling

	function send(self:E; to:in MAC; data :in Storage_Array) return Boolean;
	function recv(self:E; from:out MAC; data :out Storage_Array) return Boolean;
end relib.engine;
