--  Minimal counting-semaphore primitive, built on Ada protected objects
--  (native GNAT/POSIX-thread runtime underneath -- no extra library
--  dependency). Your original obslib-observer.ads referenced a
--  "concurrency" package that wasn't among the uploaded files: this is
--  a plausible stand-in exposing the P()/V() interface implied by the
--  discriminant Semaphore(N) usage. Replace it with your own unit if
--  you already have one with a different profile -- Obslib.Observer
--  only needs Push/Pop from Bounded_Queue below, so you can also just
--  drop this file entirely and inline the protected type there.
package concurrency is

   protected type Semaphore (Max : Positive) is
      entry P;
      procedure V;
      function Count return Natural;
   private
      Value : Natural := 0;
   end Semaphore;

end concurrency;
