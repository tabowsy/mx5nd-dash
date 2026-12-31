# mx5nd-dash

<img src="docs/icon.png" width="96" alt="App icon">

![Track, Street, landscape and CarPlay](docs/promo.jpg)

iPhone dashboard for a CAN box that speaks the RaceChrono DIY BLE protocol. Open it in the Bluefy browser.

The app contains no CAN decoding. To read the car you need your own RaceChrono vehicle profile (`.rcz`): tap **Import profile** and choose the file. It is read on the phone and stored only in that browser. Recordings start only when you tap **Start recording** and stay on the phone. They include the Dragy position, so do not commit profiles, recordings or signal tables here.

A Dragy GPS meter can be connected at the same time. **Demo** plays a short recorded drive without position or time. Its oil temperature is simulated.

**Timing** uses the Dragy position. Tracks are built in, and you can import a RaceChrono track (`.rcz`) or mark points while driving. Run times stay on the phone.

**Install on an iPhone:** download `MX5Dash-<version>.ipa` from [Releases](https://github.com/tabowsy/mx5nd-dash/releases/latest) and install it with Sideloadly and your own Apple ID (a free Apple ID needs a reinstall every 7 days). Then import your own `.rcz` profile in the app.

## Track and Street

Two modes, switched in the menu. **Track** puts the lap time first: delta to the best lap (green ahead, amber behind, purple for a new best), last and best lap, shift lights that flash at the shift point, and a G circle from the Dragy speed. **Street** shows the car's health: coolant with a warm-up hint, intake and outside air, low-tyre warnings, the trip and the driving time. Both show RPM first and the tyres around a top view of the car. Here playing the demo drive (the lap times are made up):

![Track and Street](docs/looks.jpg)

## iPhone app and Live Activity

The iPhone app (in `ios/`) shows a Live Activity on the Lock Screen, in the Dynamic Island and in CarPlay. It follows the mode: lap clock and splits on Track, temperatures, tyres and trip on Street. The values below are made up.

![Live Activity on the Lock Screen and in CarPlay](docs/live-activity.jpg)
