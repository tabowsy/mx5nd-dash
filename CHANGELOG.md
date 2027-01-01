# Versions

The page shows its version in the menu, for example **Version 1.2**. The iPhone app adds its build number, for example **Version 1.2 · app 33**, and uses the same number as its iOS version. From 1.0 on, every change adds 0.1 (1.0, 1.1, 1.2 …). Older versions were named by date and letter (12-30 a to o). The build number is the GitHub Actions run number, so every new ipa has a higher one.

Newest first.

## 2.8

- Live Activity: about half as many updates again (Oscar's 2.7 log: 164 in 24 min, would be about 80). The gear changes the card only after it holds (N 2.5 s, others 0.5 s); before, a passing N could ride along with a temperature update. Intake and outside temperatures no longer send an update by themselves (intake was 41% of all updates); they are refreshed with the next update or every 60 s. A hot intake alert still goes out at once. A temperature that is missing for a moment keeps its last value for 60 s instead of showing –.

## 2.7

- Street Lock Screen card is one row now (gear, coolant, outside, intake): the tyre pressures and trip km are gone (Oscar), because every 1 psi or 1 km change also cost a CarPlay update. A low tyre still shows, in place of outside/intake.
- N shows on the card only after it holds for 2.5 s, so a shift no longer sends N (it lasted 0.5-2.4 s while shifting). Other gears still go out after 0.5 s.
- Live log has three more columns: intake, outside and why (gear, event, keepalive, or the values that changed).

## 2.6

- Live Activity sends about half as many updates (Oscar's 21-minute log: 322 updates, would now be about 144), so iOS should keep showing them for longer. A new gear must hold for 0.5 s before it goes out (a shift used to send N and passing gears too). A temperature counts only when it moves by 2 or more; smaller drifts go out with the keepalive, now every 60 s. Card turns stale after 150 s.

## 2.5

- Live Activity sends fewer updates so iOS does not start holding them back after a while: gear changes and lap events still go out at once, temperatures and tyres at most every 5 s, an unchanged card every 30 s (was 1 s and 10 s).

## 2.4

- Live Activity: if iOS holds one card update for more than 3 s, the next one goes out anyway, so the card can no longer freeze behind a stuck update.
- Live log: every card update (time, app in front or background, card state, gear, coolant, how long iOS took) goes to Files > On My iPhone > MX-5 > Live log, one file per app launch, the last 10 kept.

## 2.3

- Track: the shift lights fill from 0 rpm like Street (they used to start 2200 rpm below the shift point, so they stayed dark on the road), then flash at the shift point.
- Live Activity: updates go out one after the other, always the newest, so a gear change can no longer be overwritten by an older update; the app also asks iOS for frequent updates.

## 2.2

- Live Activity: labels and numbers centred in every tile on the Lock Screen, in CarPlay and in the Dynamic Island; the tyre tile puts its label above the four pressures.

## 2.1
- No top row on the dashboard: Track/Street is picked in the menu, the track and lap sit in the delta tile, the clock in the Street trip row, warnings cover the shift lights.
- Tiles after the Timedash widget look: rounded, no frames, colour only when it means something (blue warm-up, orange warm, behind or low tyre, red hot, green ahead, purple new best), Hanken Grotesk.
- The car between the tyres is a line drawing of the ND from above.
- Track: G circle between the tyres (from the Dragy's velocity, so the phone's mount does not matter; braking moves the dot up).
- Live Activity in the same tile look; a hot or low value turns its tile red or orange instead of a banner.

## 2.0
- Two modes instead of four looks: Track (lap time first) and Street (car health first), switched at the top left of the dashboard or in Customize. Race, Classic, Minimal and Modern are gone.
- Track: delta to the best lap as the main number (green ahead, amber behind), predicted lap time, split badge for 4 s, lap time held for 5 s after the line (purple for a new best), WAITING before the start, LAST and BEST, throttle and brake bars, shift lights over the last 2200 rpm before the shift point, then all flash.
- Street: RPM, gear and speed big, coolant with a range bar and a warm-up hint below 60 °C (shift lights above 4500 dim blue), intake and outside air, clock, TRIP KM and DRIVE (hold to reset).
- Both: tyres in four boxes around a top view of the car; tyre pressure warnings (Street below 26/22 psi, Track 1/2 psi from the hot target, 32 psi by default, set in Customize); warnings replace the top bar; speed from the Dragy (GPS) or else the car (CAR).
- Live Activity follows the mode. Track: lap clock drawn by iOS, last split, last and best lap, lap time for 30 s after the line. Street: gear and temperatures, tyre pressures and trip on the Lock Screen. Red banner for hot coolant or intake, amber for a low tyre.
- App: counts the trip itself, also in the background. Lap timing still needs the app in front (the page times laps from the Dragy).

## 1.8
- Live Activity: the app icon's car drawing as a very faint background on the Lock Screen and CarPlay cards.

## 1.7
- Live Activity ends when the app is closed (swiped away), and after 2 minutes without CAN data (was 10 minutes).
- Live Activity temperatures without the ° sign, and bigger numbers.

## 1.6
- Race: the shift lights fill from 0 rpm again, so they move at every rpm (Antigravity's version started at 3000).
- Speed on the dashboards comes from the Dragy GPS when Dragy is connected; the car's speed only when it is not.
- Live Activity: sends an update only when the gear or a temperature changes (gear at once), otherwise every 10 s, so iOS does not slow it down. Dynamic Island compact shows coolant instead of rpm.

## 1.5
- CarPlay Live Activity shows only the gear and COOLANT / OUT / INTAKE, with no background of its own (no shift lights, rpm, BEST, LIVE or timer line). Lock Screen card unchanged.

## 1.4
- Antigravity's GT3 x iOS 18 redesign: Race, Classic and Modern looks in the app, and the Lock Screen, Dynamic Island and CarPlay Live Activity cards (rounded cards, SHIFT title at the redline). Minimal unchanged.

## 1.3
- App: the CarPlay widget is removed (Oscar's choice); the Live Activity declares only the small family for CarPlay, exactly as Apple's sample does.
- The version is always shown small in the bottom-left corner of every screen.

## 1.2
- App: the CarPlay widget finds the shared folder under the name the installer actually gave it (Sideloadly can rename it), so it can show the CAN values. When it still cannot, the NO CAN DATA screen shows a small line saying which shared folder it found.

## 1.1
- Page: Antigravity's new Classic look (analog gauges in the style of an old sports-car dash, analog stopwatch for timing) and its Race changes (shift lights start at 3000 rpm and light green, amber, red like the CarPlay card; rpm needle dims without data).

## 1.0
- Version numbers are now plain numbers. Same app as 12-30 o.

## 12-30 o
- App: Lock Screen card and Dynamic Island: COOLANT, OUT, INTAKE and BEST cells now share the width (BEST used to squeeze the others into thin strips).

## 12-30 n
- App: new Race-style design by Antigravity for the Lock Screen card, Dynamic Island, CarPlay card and CarPlay widget: 15-LED shift light (3000 to 7200 rpm, shift at 6700), gear and RPM, speed, COOLANT / OUT / INTAKE / BEST cells, red alert for redline and hot coolant, LIVE / ALERT / NO DATA and the update timer with Hz.

## 12-30 m
- App: the Live Activity sends a gear change right away instead of waiting for the next once-a-second update. iOS still decides when each screen shows it.

## 12-30 l
- App: the Live Activity and CarPlay widget say COOLANT instead of WATER.

## 12-30 k
- App: Live Activity and CarPlay widget show water, outside (OUT) and intake (INTAKE) temperatures instead of oil/IAT. The rate line now only shows the screen updates: seconds since the last update and the update rate in Hz; the CAN rate is gone.

## 12-30 j
- App: a small **MX5ND Dash** widget for the CarPlay Widgets page (and the Home Screen) with water temp, oil or intake temp, best run and how long ago it was updated. iOS refreshes widgets only every few minutes, so it is not live; the Live Activity stays as it was.

## 12-30 i
- App: when iOS closes the dashboard page in the background and it reloads, the CAN box and Dragy stay connected and the page picks them up again by itself, so you no longer have to tap Connect after coming back. The Live Activity keeps running meanwhile.

## 12-30 h
- App: the name on the Home Screen is now **MX5ND Dash**. Recordings are in Files > On My iPhone > MX5ND Dash > Recordings.

## 12-30 g
- App: the Live Activity card shows how fresh it is: a clock that counts the seconds since the last update (drawn by the phone itself, so if it climbs past 0:01 the card is not getting updates every second), the updates per second the app sent, and the CAN packets per second it received. The app now sends an update every second while data comes in, even when the values did not change.

## 12-30 f
- Page: the data table screen has a new **GPS and map** tab: the Dragy values in words (speed, heading, satellites, accuracy, altitude, position, battery) and a map of the chosen track with your trail and where the car is now. The track outline comes from your best run on that track, so it appears after the first finished run.
- App: when it opens, it connects to the CAN box and Dragy used before as soon as they are in range, without a list to choose from.

## 12-30 e
- App: Live Activity on the Lock Screen, Dynamic Island and CarPlay (iOS 26) with gear, speed, rpm, water temp, oil or intake temp and best run. It starts when the CAN box sends data and keeps going with the phone locked.

## 12-30 d
- Page: recording starts only when you tap Start recording. Recordings include the Dragy latitude and longitude. They stay on the phone.
- Page: Start recording sits in the menu, so the buttons line up.
- App: each finished recording is also saved in Files > On My iPhone > mx5nd dash > Recordings.
- App: named "mx5nd dash", new icon, and shows its build number next to the version.
