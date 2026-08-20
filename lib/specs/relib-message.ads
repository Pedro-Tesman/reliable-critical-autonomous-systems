with System.Storage_Elements; use System.Storage_Elements;

package relib.message is
	type Message is record
		data : Storage_Array(1 .. 10); -- @TODO max?
	end record;
end relib.message;
