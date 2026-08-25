generic
   type D is private;
   pragma Unreferenced (D);
   --  Type of the data delivered by a notification. Instantiate this
   --  with the *pointer/handle* type you want passed around (mirroring
   --  the "D *" used throughout the C++ API this library implements
   --  the Observer x Observed fundamentals for), e.g. a Buffer_Access.

   type C is private;
   pragma Unreferenced (C);
   --  Type of the "condition"/rank an Observer registers under, and
   --  that Observed.Notify uses to select which observers to wake up
   --  (e.g. a Protocol_Number or a Port).
package obslib is
   --  This package has no visible declarations of its own: it only
   --  carries the (D, C) formal pair shared by its children,
   --  Obslib.Observer and Obslib.Observed. Instantiate it once per pair
   --  you need, then instantiate the children from that instance:
   --
   --    package NIC_Obs is new Obslib (D => Buffer_Access, C => Ethernet.Protocol);
   --    package NIC_Observer is new NIC_Obs.Observer;
   --    package NIC_Observed is new NIC_Obs.Observed;
end obslib;
