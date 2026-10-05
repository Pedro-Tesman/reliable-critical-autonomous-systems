with Ada.Unchecked_Conversion;

package body PTP_Messages is

   function Get_Msg_Type (Data : Storage_Array) return Msg_Type is
      type Byte is mod 256;
      subtype Raw_Type is Byte;
      Raw_Val : Raw_Type;

      -- We extract the first byte directly
      function Convert is new
        Ada.Unchecked_Conversion (Storage_Element, Raw_Type);

      -- Convert the raw byte into Msg_Type enumeration
      function To_Msg_Type is new
        Ada.Unchecked_Conversion (Raw_Type, Msg_Type);
   begin
      if Data'Length = 0 then
         -- Fallback
         return SYNCPLEASE;
      end if;

      Raw_Val := Convert (Data (Data'First));

      case Raw_Val is
         when 16#00# =>
            return SYNC;

         when 16#01# =>
            return DELAY_REQ;

         when 16#08# =>
            return FOLLOW_UP;

         when 16#09# =>
            return DELAY_RESP;

         when 16#0E# =>
            return SYNCPLEASE;

         when others =>
            return SYNCPLEASE; -- Ignore or error
      end case;
   end Get_Msg_Type;

end PTP_Messages;
