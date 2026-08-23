with System.Storage_Elements;

package relib.ethernet is
	type Address is new System.Storage_Elements.Storage_Array(0..5);
	type Protocol is new Integer;
	type Frame is new System.Storage_Elements.Storage_Array(0..63);

	type FrameBuffer is record
		Data     : Frame;
		In_Use   : Boolean := False;
		Size     : Natural := 0;
		Owner    : Natural := 0;
	end record;

	type FrameBuffer_Pool is array (Positive range <>) of aliased FrameBuffer;

	type FrameBuffer_Access is access all FrameBuffer;
end relib.ethernet;
