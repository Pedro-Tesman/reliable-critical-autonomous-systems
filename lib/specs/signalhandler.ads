with Ada.Interrupts.Names;
use Ada.Interrupts;

protected signalhandler is procedure Handle;
	pragma Attach_Handler (sigiohandler, Names.SIGIO);
private
end SIGIO_Handler;
