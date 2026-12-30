# mx5nd-dash

iPhone dashboard for a CAN box that speaks the RaceChrono DIY BLE protocol. Open it in the Bluefy browser.

The app contains no CAN decoding. To read the car you need your own RaceChrono vehicle profile (`.rcz`): tap **Import profile** and choose the file. It is read on the phone and stored only in that browser. Recordings start only when you tap **Start recording** and stay on the phone. They include the Dragy position, so do not commit profiles, recordings or signal tables here.

A Dragy GPS meter can be connected at the same time. **Demo** plays a short recorded drive without position or time. Its oil temperature is simulated.

**Timing** uses the Dragy position. Tracks are built in, and you can import a RaceChrono track (`.rcz`) or mark points while driving. Run times stay on the phone.
