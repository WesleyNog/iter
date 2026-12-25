# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

`iter` — Flutter app for delivery drivers to log and track routes ("rotas") for Mercado Livre, Amazon and Shopee. Domain, UI copy and comments are in Brazilian Portuguese; keep new user-facing strings in pt-BR. Currency is BRL, addresses are neighborhoods of Fortaleza, Caucaia, Maracanaú and Itaitinga (`bairrosDaRegiao` in `lib/Utils/bairros.dart`).

Flutter 3.41.4 / Dart SDK `^3.11.1`.

## Commands

```bash
flutter pub get                       # after any pubspec.yaml change
flutter run                           # run on the attached device/emulator
flutter run -d <device-id>            # flutter devices to list
flutter analyze                       # lint (flutter_lints via analysis_options.yaml)
flutter test                          # all tests
flutter test test/widget_test.dart    # a single file
flutter test --plain-name "<name>"    # a single test by name
```

`test/widget_test.dart` is still the untouched Flutter counter template and fails — it is not a regression you introduced.

## Layout

```
lib/
  main.dart              MaterialApp + AuthGate; only '/addIter' is a named route
  firebase_options.dart  FlutterFire-generated (project iter-mn); Android + iOS only
  screens/               full pages (login, home, addIter, listIterScreen,
                         graficsScreen, vehiclesScreen, addVehicle, …)
  widget/                reusable UI helpers exposed as top-level functions
  services/              Firebase + external API access
  controller/            per-collection Firestore read/write (UserController)
  model/                 plain data classes with toMap/fromMap
  Utils/                 pure helpers (note the capital U — imports are 'package:iter/Utils/...')
```

File names are camelCase (`addIter.dart`, `newRouteModal.dart`), not Dart's usual snake_case. Follow the existing convention rather than mixing styles.

Widgets in `lib/widget/` are top-level functions when they *show* something (`showNotification`, `showCupertinoDatePicker`, `showBairrosMultiSelect`, `showFipePicker`) and `StatelessWidget`/`StatefulWidget` subclasses when they are a *piece of a screen* (`RouteCard`, `VehicleRow`, `PartsEditor`). `showBairrosMultiSelect` takes the caller's `setState` so the sheet can refresh the parent screen.

State is plain `setState` in `StatefulWidget`s — there is no state-management package.

## Firebase / auth

`AuthGate` in `main.dart` is the app's `home`: it listens to `authStateChanges()` and swaps between `LoginScreen` and `HomeScreen`, so the session persists across launches. Neither screen navigates after sign-in/sign-out — the gate does it. Keep it that way: it lives on the first route, so anything that removes the first route (`pushNamedAndRemoveUntil('/home', (r) => false)`) would drop the gate and break sign-out. `AddIter` returns with `popUntil((route) => route.isFirst)` for that reason.

The gate passes its `User` to `HomeScreen` as a required constructor argument, so that screen can never be built without one. Read profile fields from `widget.user` there instead of reaching for `FirebaseAuth.instance.currentUser`.

Auth data (`displayName`, `email`, `photoURL`) comes from that `User`; everything else about the profile (`nickName`, `cpf`, `birthDate`) lives in Firestore and is read through `UserController.watch(uid)`, which yields `null` while the document does not exist. Build such streams once in `initState`/a field initializer — creating one inside `build` resubscribes on every rebuild. There is no state-management package: screens consume the stream with `StreamBuilder` and fall back to the auth data while it loads.

`FirestoreService.instance` (`lib/services/firebase.dart`) is the single accessor for Firestore; go through it instead of `FirebaseFirestore.instance`.

`GoogleSignInService` (`lib/services/authService.dart`) is an all-static class using the google_sign_in 7.x flow (`initialize` → `authenticate` → Firebase credential from the idToken). On first sign-in it creates the `user/{uid}` document from the `Users` model. `signInWithGoogle()` returns `null` when the user cancels; anything else throws.

`initialize()` is called with no arguments on purpose: the OAuth client comes from `android/app/google-services.json` (via the `default_web_client_id` string resource the google-services Gradle plugin generates) and from `ios/Runner/GoogleService-Info.plist`. Do not hardcode a `serverClientId` — re-download those files from the Firebase console instead. They only contain an OAuth client once a SHA-1 fingerprint is registered for the Android app.

`firebase_options.dart` only configures Android and iOS — macOS, Windows, Linux and web throw `UnsupportedError`, even though those platform folders exist.

The app id is `com.mna.iter` on every platform. On iOS, `ios/Runner/Info.plist` declares a `CFBundleURLTypes` scheme that must stay identical to `REVERSED_CLIENT_ID` in `GoogleService-Info.plist`; re-registering the iOS app in Firebase changes that value and the plist has to be updated by hand.

## Nickname uniqueness

Nicknames are unique, and that is enforced by the *shape* of the data, not by application code: `nicknames/{nickname}` holds `{uid}` with the nickname as the **document ID**. Security rules allow `create` and `delete` there but never `update`, and Firestore only lets `create` succeed when the document does not exist — so two clients cannot claim the same handle, with no read-then-write race.

This is why a `where('nickName', '==', x)` query on `user` is not an option: security rules cannot run queries (only `get()`/`exists()` on a known path), so uniqueness would be unenforceable, and checking availability would require read access to other people's profile documents.

`NicknameController.change()` does the swap in one `WriteBatch` (create new claim + delete old + update `user/{uid}.nickName`) so a rejected claim leaves nothing behind. Nicknames are normalized (lowercase, accents stripped, `^[a-z0-9._-]{3,20}$`) and the same regex is duplicated in `firestore.rules` — change both together. `user/{uid}.nickName` is a deliberate denormalized copy for display.

Sign-in reserves a generated nickname in the same batch that creates the user document, retrying with a new random suffix when the claim is denied.

Nicknames are app-generated and there is deliberately no UI to change one — `NicknameController.change()` exists for when that arrives, and stamps `user/{uid}.nickNameChangedAt` so a future cooldown or paid gate has data to read (absent = never changed). If that change ever becomes paid or rate-limited, enforcement has to move out of the client: rules today let the owner delete and re-create their own claim, which is enough while nothing gates it, but a client can never be trusted to charge itself.

## Route list ordering

`NewRouteModal.dateRoute` is a `dd/MM/yyyy` **string**, so a Firestore `orderBy('dateRoute')` sorts it as text and puts `02/01/2026` before `31/12/2025`. `RouteController.watchAll()` therefore reads `iter/{uid}/routes` unordered and sorts in memory: `sortByDate` ranks by **distance from today** (nearest first, in either direction), preferring the future on a tie, `createdAt` as final tiebreak, unparseable dates last. It takes an optional `reference` date so tests do not depend on the clock. No Firestore index can express this ordering — it changes every day. That means the whole collection is downloaded; adding pagination later requires writing a sortable ISO field on save and backfilling existing documents. See `docs/specs/lista-iter.md`.

## Create and edit share one form

`AddIter` is both the create and the edit screen: pass an existing `route` and it prefills the controllers in `initState` and saves with the **same id**, so `RouteController.save()`'s `set` replaces the document instead of adding one. `createdAt` is carried over from the original. The list opens it with `Navigator.push(MaterialPageRoute(...))` rather than the `/addIter` named route, because that route's `settings.arguments` carries a single untyped `Object?` and editing needs both the user and the route.

## Route times

`NewRouteModal.startAt` is a required `DateTime` (ISO in Firestore) and `endAt` an optional one — a route is scheduled knowing when it starts, but the end is only known once it is over. `RouteTime.resolveEnd()` rolls the end to the next day when it is not after the start, so a 22:00→02:00 route has a real 4h duration instead of a negative one; never rebuild an end time without it. `fromMap` reconstructs both from the older `dateRoute` + `hoursInitial`/`hoursFinal` fields when `startAt` is absent, so pre-existing documents keep loading.

## Model serialization

`NewRouteModal` stores its `Company` and `StatusRoute` enums as bare strings (`company.toString().split('.').last`) and rebuilds them by matching `'Company.${map['company']}'`. Renaming an enum value breaks stored documents; change both directions together.

## Weather

`lib/services/openWeather.dart` calls OpenWeather's **free** `/data/2.5/weather` and maps `weather[0].main` — which sits at the **root** of that response — onto the `WeatherType` enum. `lib/Utils/weather.dart` turns it into an asset path (`getWeatherIcon`) or into the widget (`weatherImage`).

`getWeather` returns `WeatherType?` and `null` means *could not find out* (no key, no network, unexpected body). Never collapse that back into `WeatherType.clear`: doing so is what hid a broken call for months, because "it failed" and "the sky is clear" both drew the same sun. `weatherImage(null)` draws a neutral icon instead.

One Call 3.0 — the only endpoint that would give the weather of a **past** date, for routes logged days later — answers 401 with the current key: it needs the paid "One Call by Call" plan. `/2.5/weather` (now) and `/2.5/forecast` (5 days) are what the key can reach.

The key comes from `.env` (gitignored, holds `OPEN-WEATHER`, declared as an asset) via `dotenv.load()` in `main()`, wrapped in try/catch: a clone without the file still boots, the weather just reads "unknown". Coordinates are still hardcoded to Fortaleza in `addIter.dart`.

`weather[0].main` does not distinguish day from night — `weather[0].icon` does,
with a `d`/`n` suffix OpenWeather computes from that point's sunrise and sunset.
Reading the suffix costs nothing and depends on no timezone, season or latitude;
a cut-off hour hardcoded here would be wrong twice a year and wrong always for
anyone outside Fortaleza. `clearNight` and `cloudsNight` are the **only** two
types derived from it, because they are the only two with a drawing: rain at
night stays `rain`, and a type without an asset throws inside `Image.asset` in
the route list. A missing or non-string `icon` never becomes night — the daytime
type is the one that invents nothing. The two exist because Amazon routes run
past 19:00 and the only honest option for a clear night sky used to be
"Nublado", which is the opposite of what the sky was.

That suffix describes the **moment of the request**, and the fetch runs when the
form opens — before the driver has picked the route's date and time. So
`getWeather` returns a `CurrentWeather` carrying `sys.sunrise`/`sys.sunset` as
minutes of the local day, and `CurrentWeather.at(startAt)` re-decides day or
night for the route's own hour; `addIter` calls it again whenever the date or
the start time changes. Without that, a route run 08:00–14:00 and registered at
21:00 got a moon next to the very times that disproved it — and the app already
had a second, disagreeing definition of night in `Shift.noite` (18h–23h). When
the response carries no sun times, `at` returns the daytime type: the suffix
describes an hour that is not this route's, and promoting by it is the bug
itself.

Adding a `WeatherType` value is safe for documents already written —
`fromString` falls back to `clear` for anything it does not know — but it does
**not** reinterpret them: a night route recorded as `clouds` before these values
existed stays `clouds`, the same frozen past the provision rule protects.

That is precisely why the charts group by **sky, not by hour**. `_weatherLabelOf`
runs the stored type through `daytimeOf` before labelling, so "Nublado" and
"Noite nublada" are one bar in `failuresPerWeather` and `failureRatePerWeather`.
Keeping them apart would split one population into two smaller steps purely by
registration date — and with `maxBars: 4` in the chart and only the leader shown
in the rate card, the worst weather could vanish from the screen because it had
been divided in half. The moon still shows on the route card, where the hour is
information; in the ranking it is noise.

`nightVariantOf` and `daytimeOf` share **one** map, the reverse derived rather
than written twice: a pair that existed on only one side would promote a sky on
the way in and never undo it on the way out.

`NewRouteModal.weather` is written **only when creating** a route. Editing keeps whatever is stored (`_fillFromRoute` restores it) — the API only knows the sky of *now*, so refetching would stamp today's weather onto a route from last week.

## Vehicles and cost per KM

`iter/{uid}/vehicles/{id}` holds the driver's vehicles and the parameters that
turn **kilometres driven into money**. The whole feature exists to reproduce the
`Gastos` block of the owner's spreadsheet, and every field either feeds that
calculation or identifies the vehicle in the list — there is deliberately no
plate, colour or FIPE price. See `docs/specs/cadastro-veiculo.md`.

One formula for every line, in `lib/Utils/vehicleCost.dart`: **price ÷ how many
km it lasts**. Fuel is not a special case — its "price" is the litre and its
"life" is the km/l. `MaintenancePart.quantity` exists because a car burns four
tyres per change: without it, "R$ 500 a tyre" would provision a quarter of what
it should. A rate that cannot be computed is `null`, never `0` and never
`infinity`, and `unpricedParts()` names the parts left out so a screen can say
which — a part dropped in silence is cost the driver thinks he provisioned.

### The provision is frozen, on purpose

`NewRouteModal.provision` is written when a route is saved as `concluido` or
`pago`, and stores **values in reais** — never the rate, never a pointer to the
vehicle. Rates get edited; frozen values do not. `RouteProvision.profitFrom()`
derives the profit rather than storing it.

Fixing this is one of the stated reasons the app exists: the spreadsheet's cost
columns are formulas pointing at the month's parameter block, so raising the
tyre price rewrites the profit of days that already happened. **Never make any
money aggregate recompute the past from a current rate.**

`resolveProvision()` owns the rule, and the case that matters is *same KM and
same vehicle → keep what is stored*, even when the vehicle's rates changed since.
Correcting a neighbourhood on a June route must not restamp it with today's
fuel price. KM is compared with a one-metre epsilon, not `==`.

Which vehicle is in use lives in `user/{uid}.activeVehicleId` — one atomic write
to switch, where an `isActive` flag per document would need a transaction and
could still end up with zero or two. `VehicleController.activeFrom()` is the
**single** resolution used by the AppBar, the list and the provisioning; two
implementations would let the screen draw one car while the maths used another.
It falls back to the first vehicle when the stored id is orphaned.

### FIPE and the car image

`lib/services/fipe.dart` (no key, 500 req/day) lists brands, models and years so
the driver picks the car instead of typing it. Two shapes to respect: `codigo` is
a **String** in `/marcas` but an **int** in `/modelos`, and `/modelos` comes
wrapped in `{"modelos": […]}` while the others are bare arrays. Bodies are read
with `utf8.decode(bodyBytes)` — `response.body` assumes latin-1 and turns
"Citroën" into "CitroÃ«n". Like `getWeather`, these return `null` for *could not
find out*; an empty list means only what it says.

The image is a **URL** built by `lib/Utils/carImage.dart` and never stored as
bytes — imagin.studio's licence forbids downloading, caching and modifying, and
the demo `customer=img` watermarks. Two filters, because neither is enough:
`imaginHasImage()` drops "I don't have that vehicle", and the user's
"É esse o seu carro?" drops "I have one, but it's the wrong car" — asking for
`honda/cg` answers `found=true` with a Honda Pilot. Motorcycles always return
`null`. Never store `imageUrl` before the user confirms — and never drop an
unanswered suggestion in silence either: saving with one pending asks again
(the render showed in the form and not in the thumbnail, which read as an API
bug). Picking another model clears the confirmed render, which described the
previous model; the owner's photo stays.

`image_picker` is the only dependency this feature added. Photos go to
Firestore as base64 (`maxWidth: 800, imageQuality: 70`, refused above 700 KB),
not to Storage, which would need the Blaze plan. Decode with
`decodePhoto()` from `widget/vehicleThumb.dart`: bare `base64Decode` **throws**,
and it throws before any `errorBuilder` runs, so one corrupt document would take
down the whole list. iOS needs `NSCameraUsageDescription` and
`NSPhotoLibraryUsageDescription` in `Info.plist` or it kills the app on open.

### Tabela FIPE: a lookup, never an input

`FipeScreen` (account menu) shows the FIPE price of a car or motorcycle by
brand, model and year, on the same free API. See `docs/specs/consulta-fipe.md`.
Nothing is stored, and the value never enters cost, provision or profit: it is
the API's own text, shown with its reference month. In `FipeService.price`,
`null` is "could not find out" and `FipePriceResult(null)` is the API's 404,
"no price for this year". FIPE spells zero km as year `32000`
(`fipeYearLabel`); the vehicle form still stores that number, a known defect.
The picker runs there with `allowManual: false`, because a typed vehicle has no
code to price. One banner is pinned below the scroll, requested once per
opening; `fipeBannerUnit()` has its own unit on Android and the feed's
on iOS. **Lookup by plate was refused by the owner for its cost** (only
paid services do it); the research is at the end of the spec.

### The form: the Tipo comes from the year, and units never carry over

`AddVehicle` uses the fuel-up form's pieces (blue head with the cost per km,
white cards, `FormSectionLabel`); see `docs/specs/redesenho-cadastro-veiculo.md`.
Three rules live there, all in `_setFuel`:

- **The FIPE year code ends in the fuel** (`fuelFromFipeYear`: `-1` gasolina,
  `-2` álcool, `-3` diesel, `-4` elétrico, `-5` flex, `-6` híbrido →
  gasolina). The code beats the model name: "Dolphin Mini GL" is `-4` with no
  "Elétrico" in it. It is applied **only when a year is picked**, never on
  reopening a saved vehicle, and an unknown suffix leaves the Tipo alone. The
  "Pela tabela FIPE" hint is derived on screen and never stored.
- **Crossing between liquid and electric clears price and consumption.**
  R$ 7,00 a litre is not the price of a kWh, and 10 km/l is not km/kWh; the
  old dropdown carried them over silently, which miscosts every later route.
  Between two liquids nothing clears.
- **A new electric vehicle has no Óleo** (`Vehicle.defaultParts(type, fuel:)`).
  Crossing the boundary in a **new** vehicle swaps the parts only while
  `Vehicle.hasDefaultParts` is true — anything the driver typed survives, and a
  saved vehicle's parts never change on their own.

`PartsEditor` rebuilds its rows in `didUpdateWidget` when the parent hands it a
**different list instance** (Carro ↔ Moto, the electric swap). Before, it built
them once in `initState`: the cost followed the new parts while the list kept
the old ones, and the next edit sent the old ones back. The check is identity,
never value — a saved part that does not round-trip through the text fields
exactly (a trailing space, three decimals) would otherwise rebuild the rows on
every parent rebuild. Removed rows' controllers are disposed with the editor,
not on removal: the sheet of a removed part is still animating out with its
fields mounted.

## Expenses are a statement, never a deduction

`iter/{uid}/supply` (fuel-ups) and `iter/{uid}/maintenance` record **money that
actually left the pocket**. The Summary tab shows them in an expense card below
the company cards. A period without any route still shows that card when
there was spending, under a line saying there was no route: fuelling does not
depend on routes, and a month off still had a fuel-up.

**Never subtract them from route profit.** That profit already charges fuel and
parts as a *provision* (`km × R$/km`); subtracting the real spend counts both
twice. The card carries a line saying so, because seeing "Lucro R$ 175,60" above
"Gastos R$ 430,50" invites the arithmetic — and the arithmetic is wrong.

Comparing the two some day — "I provisioned R$ 628 of fuel and spent R$ 590" —
is the real value this data unlocks. Adding them is not.

Both feed the vehicle back, and both only ever **ask**: a fuel-up knows the real
price per litre, a *replacement* knows the real price of a part. `Utils/
expenseRules.dart` owns those rules. A **repair** never offers — fixing a tyre
for R$ 80 is not the price of a new tyre, which is what the Reparo/Substituição
toggle exists to distinguish. Updating `Vehicle` changes the cost per km of
every future route, so it is always the owner's call.

Both are corrected by sliding a line of the period's expense detail
(`ExpensesScreen`): Editar reopens `AddSupply`/`AddMaintenance` with the same
`id`, Excluir asks first. **Editing a fuel-up never reports a price again** —
`gastop/{id}/precos` is create-only by the rules, so the original report stays
and a second one would count the same fuel-up twice in the median; the edit goes
through `updater`, never through the create path's `saver`. The edit also keeps
the stored `lat/lng` (today's GPS is the driver's house, not the pump), the
stored date when the day is unchanged, and the entry's own vehicle, never the
active one. See `docs/specs/editar-gastos.md`.

## Relatório do MEI: gross revenue for the DASN, real expenses for the IR

`MeiReportScreen` (account menu) sums one calendar year for two different tax
returns, and keeps them in two sections: the **DASN** asks only for gross
revenue and has no expense field, while real expenses count in the owner's
personal **Imposto de Renda**. The rules and every sentence live in
`Utils/meiReport.dart`, shared by the screen and the PDF, so the document never
says less than the screen did. See `docs/specs/relatorio-mei.md`.

- **The provision never enters.** It is an estimate per km with no receipt. An
  expense is a fuel-up, a recharge or a maintenance.
- **"Faturamento menos gastos com nota" is the one subtraction of real spend
  from revenue in the app**, and it does not break the rule above: it starts
  from *revenue*, not from a profit that already charged the provision. It is
  never called "lucro", and the line says why it differs from the Summary's.
- **Revenue is the Summary's ruler** (`realized` + `noRouteTrips`, by route
  date), in integer cents: R$ 81.000,00 must not cross the ceiling by `double`
  noise (625 routes of R$ 129,60 do).
- **`hasInvoice` on `supply` and `maintenance`** is the receipt mark; absent
  reads `false` and it is born off. Tapping a row of `ExpensesScreen` toggles
  it with a one-field `update` that never reports a price again.
- **A read that failed kills the whole report** (`meiSourceOf`): routes
  without expenses would look like a complete year. `readAll` (not `watchAll`)
  counts the documents it could not parse, because a route dropped in silence
  is revenue under-declared. From cache only, the numbers show with a warning
  and the PDF button is off: the PDF leaves the app and becomes a document.
- **The ceilings from 2027 on depend on the federal budget** (LC 238/2026,
  art. 3), so `meiLimitCaveat` says so. Remove a year from it once confirmed.
- **The PDF's default font stops at U+00FF and the package does not throw**: it
  draws an empty box and prints a warning. Text from outside goes through
  `pdfText`; fixed text does not, and the test fails by reading that print.
- **`image` is pinned below 4.11 in `pubspec.yaml`**, for `pdf` only: 4.11.0
  does not compile with the `archive` that `pdf` 3.12 accepts.
- `sharePdf` writes to one folder emptied before each use. `XFile.fromData`
  would leave a new folder with someone's revenue on every share.

The app computes no tax and no exempt share: the percentage is the
accountant's call.

## Measured km/l

`Utils/fuelEconomy.dart` turns the odometer recorded at each fuel-up into the
**third** number that used to be typed once and never revisited — litre price
and part price were the other two. Distance between the first and last odometer
reading, over the litres of every fill **except the first**: that one filled the
tank that drove the distance *before* the window, and counting it makes the car
look thirstier than it is.

The failure that matters is the one that flatters. Litres are optional, so a
fill without them puts fuel in the tank that never reaches the denominator — a
higher km/l, a smaller fuel provision, and **overstated profit on every route**.
So a fill without litres *inside the window* invalidates the window:
`EconomyResult` carries a `gap` naming what is missing instead of a pretty
wrong number, and the same guard rejects an odometer that does not advance
(`128.800` typed as `12.880` would otherwise divide by a negative).

One result **per fuel**: ethanol runs ~30% fewer km per litre, so a single
average would describe neither tank of a flex car.

The number is *shown* from 2 fills but only *offered to the cadastro* from 3
(`_minimumFills`), because the estimate assumes the tank sat at the same level
at both ends — an error bounded by one tankful, which shrinks as the
denominator grows (~15% at 3 fills, ~2% at 20). Changing the provision of every
future route on one reading is not worth it.

Vehicle card shows the **lifetime** number, the summary's expense card the
**period** one — "how much does my car do" and "how did this month go" are
different questions. `periodEconomy()` returns `null` unless every fill in the
period belongs to one vehicle, a missing `vehicleId` included.

## Recarga: kWh in the litres field

An electric vehicle records **recharges** through the same `AddSupply`. The
mode comes from the fuel and the fuel comes from the vehicle: there is no
"recharge" switch to get out of step with the car. See
`docs/specs/recarga-eletrica.md`.

- **`Supply.liters` holds kWh** when the fuel is `SupplyFuel.eletrico`, and
  `pricePerLiter` is then the price of the kWh. There is no new field: every
  rule that divides money by a quantity (the summary, the measured economy,
  the offer) already works on "quantity", and a second field would make each
  one choose. `SupplyFuel.unit` (`L`/`kWh`) is the only place the unit is
  decided, and every text asks it.
- **"Em casa" is a typed station** named `homeStationName` with an empty id.
  That is the "Outro / não listado" path, which never reports. When the form
  reopens, a station with no id named "Em casa" comes back as the toggle.
- **A free recharge stores `value: 0`** and then demands the kWh. A R$ 0
  fuel-up exists only as that, because the form demands a value otherwise, so
  the statement shows "Grátis" (`expenseValueLabel`).
- **A recharge never reports a price.** `canReport` refuses `eletrico` before
  anything else. Without that, a recharge at a listed gas station wrote
  `prices.eletrico` into that station's `gastop` and an immutable report into
  `precos`: invisible, because the strip shows only `pumpFuels`, but dirt in
  everybody's collection.
- **The kWh price offered to the vehicle is the 30-day weighted average**
  (`averageEnergyPrice`): money ÷ kWh over that vehicle's recharges with kWh,
  free ones included (their kWh drove real kilometres), from 3 recharges up,
  window `DateTime(y, m, d - 30)`. It is never the last recharge's price: at
  home the kWh costs about R$ 1 and at a fast charger more than R$ 2, so one
  fast charge would double the provision of every following route.
  `shouldOfferPriceUpdate` refuses `eletrico` so the single price can never
  reach the vehicle by the old path. `_savedSupplies` puts the version just
  saved into the list it reads, since on an edit the read could return the
  previous one. Liquid fuel is unchanged: the pump charges about the same
  anywhere.
- **km/kWh is the km/l rule** (`measuredEconomy`, one result per fuel), and
  the offer says how many recharges it rests on, because a recharge forgotten
  at home flatters the number without the app noticing.
- **Litres never add to kWh.** The expense card counts `supplies` (pump only)
  and `recharges` apart, with a total and an average price for each. Money is
  money, so the "Abastecimento" line stays one sum. Like a fuel-up, a
  recharge is never deducted from profit.

## Postos da região: the list is not around whoever registers

The fuel-up form holds only a `StationField`; the list lives in
`StationsScreen` ("Postos da região"). It exists because the driver often
registers **later, at home**, where a list around the GPS is a list around their
house. "Outra localização" recenters it through Nominatim
(`services/geocoding.dart`), **only on submit**: Nominatim's usage policy
forbids autocomplete, and a widget test counts zero calls while typing. Nothing
is preselected for the same reason — at home the nearest station is the wrong
one. From "Outra localização", `Supply.lat/lng` are `null`: the GPS there is
their house, and the station carries its own coordinates.

The logo is `flagOf()` in `Utils/stationFlag.dart`, derived and never stored. A
known `brand` wins; an **unknown** `brand` (SP, OM) is `semBandeira` even when
the name says "Shell"; only without `brand` does the name count, as a whole
word, so "Posto Brasil" is not BR. Assets only — a test checks every
`StationFlag.asset` exists on disk, because a renamed asset throws inside
`Image.asset`, in the middle of the list. The bairro is `addr:suburb` from the
same Overpass response (half the stations have it); no extra query.

The card's text is the station's **name, never the brand next to its own
logo** (`stationTitle`): real name → `address` (`addr:street` + number) →
"Posto sem nome". A `name` that only repeats the flag (`Shell`, "Posto BR") is
no name — 42 stations in the metro area are tagged that way. Without a logo the
old `label` stays, since "| SP" is then the only place the flag appears.

The price strip has three states that must not collapse: `—` (nobody
reported), a placeholder (loading), and a failure line — the `getWeather` rule
again. Each price's age is `gastop/{id}.pricedAt.{fuel}`, **never** the
document's `updatedAt`, which moves when *any* fuel is reported. Overpass down
with a working GPS is `failure: null, stations: null` in `StationsSnapshot`,
not a location failure — the old mapping told drivers to fix a GPS that was
fine.

`Supply.date` is the picked **day** (`expenseDateFor` in `Utils/dated.dart`):
today stores now, another day stores noon. The price report carries that date,
not the registration time. A same-day report is a `WriteBatch` (queues offline,
at the pump); another day is a **transaction** that only replaces
`prices`/`pricedAt` when newer (`shouldReplacePrice`) — otherwise Monday's
price registered on Wednesday would erase Tuesday's. Offline, that transaction
fails and the report is lost; the fuel-up is saved anyway. See
`docs/specs/postos-da-regiao.md`.

## Mapa de postos: here the GPS is the right centre

`StationsMapScreen` ("Postos perto de você", the pump icon left of the car in
the AppBar) shows the driver's position and every station within 10 km. It is
the opposite of `StationsScreen`: there the GPS is the wrong centre, because
the fuel-up is registered later, at home; here the question is "where is a
station around me", asked in the street. See `docs/specs/mapa-de-postos.md`.

It is `flutter_map` with OSM tiles, not Google Maps. The markers come from OSM,
and Google's base map would draw its own stations, without prices, next to
ours. `flutter_map` is pure Dart, so the iOS build gains no SDK, and there is
no API key tied to a SHA-1 for Play's re-signing to break. The OSM tile policy
demands three things, all wired in `Utils/stationsMap.dart`: a
`userAgentPackageName` (the library default is blocked), **visible**
attribution, and a local cache. The attribution is `_Attribution`, drawn by the
screen: `SimpleAttributionWidget` is a `Row` that never wraps and overflows
with a large system font, and `RichAttributionWidget` hides the credit behind
an icon, which the policy forbids. The cache is flutter_map's built-in one,
capped at 100 MB instead of its 1 GB default. Never prefetch or bulk-download
tiles.

**A smaller radius does not make Overpass faster.** Measured on 2026-10-22, 3
km and 10 km both took ~30 s: that is the server's queue. So the stations come
from a **file**. `StationsCache` queries the whole region once
(`regionQueried`: the RMF core plus 0.1° on each side, 415 stations, 125 KB),
keeps it for 7 days in the app's cache directory, and cuts 10 km around the
current GPS through `parseStations`. The margin is what guarantees that every
circle centred in the core fits in the file. Outside the core it falls back to
an `around` query and stores nothing.

Only a body that `overpassComplete` accepts is stored. On a server timeout
Overpass still answers HTTP 200, with the elements it gathered so far and a
"runtime error" `remark`; stored, that would hide stations for a week. A stale
file is used only when the refresh fails, and the screen prints its date
(`staleListNote`, the same sentence on the map and on the list).

**"Postos da região" reads the same file**, cut at `listRadiusMeters` (3 km)
instead of the map's 10 km, for both "Minha localização" and "Outra
localização". It used to call Overpass directly with a 20 s timeout, which
gave up before the ~30 s answers arrived — the search "failing a lot" that
testers reported. Outside the core, the direct query waits 40 s and still
skips `overpassComplete`, the one debt left there.

The map draws before Overpass answers, framing the whole 10 km circle; when the
stations arrive the camera flies to the driver — centred, framing the three
nearest stations (`nearbyFrame`, which mirrors each one through the driver so
`CameraFit` centres on them), capped at street zoom 16. Never after the driver
has touched the map, never with zero stations, once per opening. It runs from
`onMapReady` through a **microtask**: flutter_map calls `onMapReady` in a
post-frame callback registered *before* the one that applies
`initialCameraFit`, so at that instant the camera is still its default (Kyiv,
zoom 13) and the flight started from there. Stations are dots below zoom 14 and
logos from 14 up: two prebuilt marker lists that `_ZoomedMarkers` picks
between, because it rebuilds on every frame of a drag. "Como chegar" tries
`geo:` first (the Android chooser, Waze included) and then the Google Maps URL
(`services/directions.dart`); `geo` is declared in the manifest's `<queries>`.

## Postos favoritos: a copy of the station, not a pointer

`iter/{uid}/favoriteStations/{stationId}` holds the driver's usual stations,
starred in three places with the same `FavoriteStar`: the map's panel, every
card of "Postos da região" (which gained a third source, **Favoritos**), and
"Postos favoritos" from the Home's account menu. See
`docs/specs/postos-favoritos.md`.

- **The document id is the OSM id**, so starring twice is the same document
  by shape, and unstarring is a `delete`.
- **It stores a copy of the station** (`FuelStation.toMap()` + `favoritedAt`),
  not just the id. Favoritos has to work at home, without useful GPS and
  without Overpass — the very case `postos-da-regiao.md` was about. The copy
  is frozen: a station renamed in OSM keeps its old name until re-starred.
- **Its rule must be deployed before the app.** The subcollections of
  `iter/{uid}` are matched one by one, with no wildcard, so without the rule
  every star is `permission-denied`. Not even the admin reads them: where
  someone fuels up is not moderation. Account deletion already covers it
  (`recursiveDelete` of `iter/{uid}`).
- **Picking a favorite returns `nearMe: false`**: like "Outra localização",
  the GPS may be the driver's house, and the station carries its own
  coordinates.
- **Before the listener answers, the star is disabled**, not empty — an
  empty star invites a tap over a favorite that simply had not arrived. A
  write the server refuses is undone by the listener itself; `saveFavorite`
  only shows the notice.
- **Unstarring inside a favorites list keeps the card**, dimmed, until the
  driver leaves that list, so a mis-tap is undone by tapping again.
- `FavoriteStationController.watch` turns an immediate Firestore failure into
  a **stream error**, so "could not find out" has one path — and the supply
  form's test that opens the real picker without Firebase stays green.
- The text filter is `filterByStation`, one rule for the Overpass list and
  the favorites (which have no distance without GPS, so they are a
  `FavoriteEntry`, not a `NearbyStation`).

## Histórico de preços: two sources, one scale

"Ver histórico de preços" on the station card opens `PriceHistoryScreen`: two
line charts of the same station and fuel over the last 12 months. See
`docs/specs/historico-de-precos.md`. The row exists only where the card has a
price strip (map panel, "Postos favoritos", both lists of "Postos da região"),
never in the form's `StationField`, and it consumes its own tap — in the
fuel-up list, tapping the card *picks* the station, and consulting is not
picking. `openPriceHistory` is the one entry point for all three places.

- **"Todos" is `gastop/{id}/precos`; "você" is `iter/{uid}/supply`**, never
  the driver's own reports in `precos`. The fuel-up is the record: editing one
  never reports again, so only `supply` carries the correction, and a
  past-day report made offline is lost while the fuel-up stays. The price is
  `value / liters`, derived; a fuel-up without litres has no price and is
  **counted on the screen**, never dropped in silence.
- **Read-only, and no `uid` leaves the query.** `PriceReport` has no `uid`
  field on purpose: the screen cannot show, log or keep who reported.
- **One scale for both charts** (`sharedScale`, integer cents, R$ 0,10 steps).
  With separate scales, ten cents looks like a jump in one chart and a flat
  line in the other, and comparing them is the whole point. The test that
  proves it needs a fuel-up *outside* the reports' range — inside it, separate
  scales give the same limits and the test stays green.
- **A 30% cut, then the median per day.** Each price is compared with the
  median of the whole window, both sources together (one reference, so the
  same price never stays in one chart and leaves the other), and only with 3
  or more prices. A "4" typed for "40" litres is a 10× spike that a day with
  one price cannot dilute, and with a shared scale it flattens both lines.
  What was cut is counted on screen too.
- **Offline, an empty cache is "could not find out"**, not "nobody
  reported": `get()` answers from cache without error. A cache with data
  draws with "Sem conexão: pode faltar registro recente." A cache with only
  *other* fuels is still a failure for this one. "Nenhum preço registrado"
  needs **both** reads answered.
- The window is `DateTime(now.year - 1, now.month, now.day)`, never a
  `Duration`, and `at` stays an ISO string: the range query uses the
  automatic index, which the `uid` override on `precos` leaves alone.

## Sem Rota: money and kilometres, but not a route

Sometimes Mercado Livre or Amazon offer a route, the driver accepts, drives to
the CD — and the route is gone. They pay anyway, each by its own rule.
`StatusRoute.semRota` records that, and `norouterule/{company}` holds the
percentage (`{percent: 40}` for ML, `100` for Amazon; the id is `Company.name`).
See `docs/specs/sem-rota.md`.

**`NewRouteModal.value` stores the net**, percentage already applied, plus a
frozen `NoRoutePayment {grossValue, percent, appliedAt}`. Both halves earn their
place: the net is what makes `summarize`, `companySummary`, `valuePerCompany` and
the profit work without any of them knowing the rule exists — and the gross is
what lets the form reopen without applying the percentage **again**, turning
R$ 250 into R$ 100 and then R$ 40, once per edit, silently. `paid` is derived, and
`route.value == payment.paid` is exact-equality: both sides go through
`NoRoutePayment.paidValue`, which works in integer cents because
`gross * (percent/100)` and `(x*100).round()/100` each round wrong in cases the
screen hides behind `toStringAsFixed(2)`.

`resolveNoRoutePayment` is `resolveProvision`'s sibling and freezes for the same
reason — **same company keeps the stored percentage**, even after the console
changes it. Only switching company reloads: the ML percentage does not describe
an Amazon trip.

### Two rulers, and `realized` is not one of them

`realized()` is still `concluido + pago` and **was not touched**. That is how the
trip stays out of the route count, the bairro rankings, the packages, the friends'
ranking and the career numbers — without a line of new code in `monthStats`,
`profileStats` or the analysis carousels. What needs the money uses
`noRouteTrips()`; `receivedPayment()` includes it because it was already paid.

The trip **is** kilometres, though: `NewRouteModal.hasRun` (`concluido + pago +
semRota`) gates the provision, so the fuel burned driving to the CD is charged
like any other. That getter exists because the condition used to be written three
times — and `addIter._withProvision`'s copy runs *first*, so fixing only
`vehicleCost.dart` provisioned nothing, with the unit test green.
`routeStats.ranRoutes()` is that same getter as a list filter, for the charts
whose subject is kilometres: the KM-per-company page uses it, and the
KM-per-stop page deliberately does not — the trip has kilometres and no stops,
so it would inflate the ratio from the numerator alone.

**No average may divide money from one population by the count of another.** With
the trip in `total` and out of `count`, `total / count` inflates — the side that
flatters. Hence `PeriodSummary.routeTotal` (route money) beside `total`
(everything), and `receivedTotal` (paid + trips) beside `received` (paid only).
`CompanySummary.isEmpty` checks both counts for the same reason: a month of only
CD trips has money and KM, and `routes == 0` alone made the whole Summary tab say
"Nenhuma rota entre 01/08 e 31/08".

`norouterule` is `get` + `list: false` + **`write: if false`**. It is the first
collection in the app that is *business configuration* rather than user data:
`gastop` is writable because whoever passes the station reports the price, and
the worst case is one wrong price the median dilutes. Here a writable `percent`
lets any authenticated account zero everybody's pay. The owner edits it in the
console — and **the deployed rule creates no data**: until
`norouterule/mercadolivre` and `/amazon` exist there, every company behaves like
Shopee, with `npm test` and `flutter test` both green. It is the one step no test
catches.

Missing rule is refused, never defaulted. 100% overstates the earning, which is
the side that misleads, and 0% zeroes the value — which drops the provision with
it, because `provisionFor` bails on `value <= 0`, and the fuel of a real trip
would vanish. Reading failure is a **different** sentence from missing rule: the
first read of this collection on a device never comes from cache, so offline is
the common case, and collapsing the two would tell a driver with no signal to go
register a rule that is already there.

## Friends: consent lives in the rules, not in the client

`profiles/{uid}` is the public projection — name, `@nickname`, photo — because
`user/{uid}` holds CPF, e-mail and phone and can never open. It is written from
the **`User` of FirebaseAuth**, never copied from `user/{uid}`, whose `name` and
`photoUrl` have been frozen since the first login. The hook is
`HomeScreen.initState`, not the sign-in: `signInWithGoogle()` never runs for a
restored session, which is precisely why that document froze.

Use `allow get`, never `allow read`, on anything world-readable. **`read` is
`get` + `list`**, and a condition that does not inspect `resource` lets any
authenticated client download the whole collection. `nicknames` shipped that way
and handed out the full `@nickname → uid` map until it was closed.

Friendship is two edges, `friends/{a}/list/{b}` and its mirror, and the rule
that creates one demands the other **in the same commit** via `existsAfter()` —
cross-document atomicity without Cloud Functions. `exists()`/`get()` see the
state *before* the batch, which is what lets the accept read an invite marker
the same batch deletes. Accepting clears all **four** marker paths, because a
mutual invite writes markers on both sides. The edge body is only `at`, pinned
to `request.time` so a guest cannot sort themselves to the top of your list.

`profiles/{uid}/stats/{all|yyyy-MM}` is recomputed from the routes, never
incremented — `increment` drifts the first time a route is edited. See
`docs/specs/amigos.md`.

The rules have tests: `cd firestore-tests && npm test` runs every case in
`rules.test.mjs` against the Firestore emulator (no count here — the one that
used to be here went stale without anything complaining). It is a Node project on purpose, and deliberately
**outside `test/`** — `flutter test` globs that directory for `*_test.dart` and
would walk `node_modules` on every run. The emulator needs **Java 21+** while
the Android build needs 17, so `run.sh` points `JAVA_HOME` at the JDK bundled
with Android Studio for that command only. Never change the system java.

The console's rules simulator no longer exists (Google removed it), and it
could not test batches anyway — which is where `existsAfter` lives. Change a
rule, run `npm test`, then deploy with
`firebase deploy --only firestore:rules --project iter-mn`. The `--project` is
not optional: the repo has no `.firebaserc`, and without it the CLI answers
"No currently active project".

## The project is on Blaze

Since 2026-08-07, for Storage. Cloud Functions and Storage are therefore
available, and several "impossible without a server" notes in older specs are
now merely "costs money per use". Two things that did not change: rules are
still the cheapest defence and the only one that holds when a server exists,
and the Android `release` build still signs with the debug key. Before the
first Function, set a billing budget and alert — the runaway risk is a trigger
that writes the document that fires it, not the feed.

## The Feed: the global collection is the most validated one

`posts` is world-listable, so it is the collection with the strictest `create`
rule in the project — not the loosest. `hasAll` + `hasOnly` + a 500-char cap +
`createdAt == request.time`, because a post dated 9999 pins itself to the top
of everyone's mural forever and `update` is restricted to the tombstone.

**Deleting a post is marking it.** Firestore does not cascade into
subcollections: a real delete would leave the likes behind, free the id for a
new post to inherit that thread, and make the owner's moderation `get()` error
— which is the same as denying. Deleting would be the gesture that makes an
offence permanent. `allow delete: if false`.

The tombstone `update` is pinned to the **exact shape** `PostController.erase`
writes (`deleted == true && text == '' && imagePath == null`), not to a set of
keys. `diff().affectedKeys().hasOnly([...])` says *which* keys changed and never
*what they changed to*, so on its own the update was a back door around every
`create` guard: a 10-character post became 1 MiB of permanent, undeletable text
in a world-listable collection, and `imagePath` escaped the `^posts/{my uid}/`
prefix that only `create` enforced, repointing at someone else's Storage object.
And because `exists()` is true for a tombstone, `likes` and `comments` check
`get(...).data.get('deleted', false) == false` instead — otherwise the gesture of
the person who was offended, deleting their own post, left the thread alive,
still accepting text, still readable by anyone holding the id, and invisible to
the owner, who moderates blind. `.get('deleted', false)` and not `.deleted`: a
missing key **errors**, and error means deny, which would silently break the
posts published before the field was required.

The photo lives in Storage and the document stores the **path**, never the
`getDownloadURL()` result: that URL carries a token, is served without auth,
bypasses `storage.rules` entirely, and can only be revoked by hand in the
console.

The author is **not** denormalized into the post. Only `uid` — name, photo and
nickname come from `profiles/{uid}`, prefetched once per page into a Map. Any
author field inside the post would be unverifiable by the rules, which is
impersonation for free on a global wall.

`profiles/{uid}/stats/*` is friends-only (`exists()` on the owner's list),
because a public wall hands out uids to anyone who scrolls. `fetchCareer`
returning `null` means **"not allowed to see"**, never zero.

## Blocking, reporting, commenting: the order was the design

Comments shipped **after** blocking and reporting, and that ordering is the
whole argument: a like is a button and cannot offend anyone; a comment is free
text from one person appearing under another person's post. Whoever publishes
owns what they wrote — whoever gets commented on did not choose it.

`blocks/{uid}/list/{otherUid}` is owner-read-only. **That hides the list, not the
fact** — `permission-denied` is distinguishable from "no signal" (an offline
write stays pending in the SDK; a denied one comes back immediately), and a
prober eliminates the other conditions first, since profiles are readable and
their own block list is readable. Blocking stops contact; it does not conceal
that it happened. Do not write a comment claiming otherwise — the first version
of these rules did, and a false security claim is the sentence that stops the
next person from looking.

What *is* achievable without a server is making the probe **noisy**, and that is
why `!bloqueioEntre(...)` lives only on the `incoming` match. The invite is one
atomic `WriteBatch` over both documents, so denying `incoming` denies the whole
invite; repeating the check on `outgoing` — a document in the prober's *own*
subtree — protected nothing and handed out a silent, repeatable, traceless
oracle ("denied, therefore she blocked me"), which combined with the `uid`s that
`list` on `posts` hands out is a map of who blocked you across the whole base.
The probe that remains has to write into the victim's inbox, which lights up her
badge. A stray `outgoing` marker never becomes a friendship: the edge still
needs the victim's `incoming`, which only she can create.

Blocking removes the two friendship edges and all four invite markers in the
same commit (`FriendController.severTies`, shared with `remove()`): a live
marker keeps authorizing the edge, so the friendship would come back on the
next accept. Unblocking does **not** restore the friendship.

Filtering the wall is client-side and cannot be anything else — `posts` is a
global listable collection and rules do not filter queries. What the rule
guarantees is the other direction: a blocked person cannot comment on your
post, which is what stops the harassment everyone *else* would still see.

`reports/p_{postId}__{uid}` (or `c_{postId}_{commentId}__{uid}`) is the report,
and **the document is the channel**: there is no server, so the queue is read in
the admin panel (`site/admin.html`, see below) — the console remains the
emergency route, but its writes bypass the rules, which is exactly what the
panel exists to avoid. `get` and `list` are
`false` for everyone, reporter included — a readable report collection is the
list of who denounced whom. The id gives one report per person per target by
*shape*, the reason is a closed list (never free text — that field would be the
first place someone writes another person's phone number), and the absence of
`commentId` is what says the target is the post, so `toCreateMap()` omits the
key instead of writing `null`.

Three things that look like detail and are not. The `p_`/`c_` prefixes exist
because post ids and comment ids are both **chosen by the client**: without
them, publishing a comment whose id equals a post id made one report silently
overwrite the other, in a collection whose `delete: if false` promises nothing
is ever lost. `_` is only a safe separator because `create` on `posts` and on
`comments` now requires `^[A-Za-z0-9-]{1,64}$` — that rule also stops an author
from picking a 1490-byte id, which would push every report id past Firestore's
1500-byte document-id limit and make their own content **unreportable forever**.
And the target check is `get(...).data.uid != request.auth.uid`, not `exists`:
`exists` only forbade reporting what does not exist, it never forbade
*fabricating* what does — publish a comment, report yourself, delete the
comment, repeat, and every lap left an undeletable document in the one
moderation channel the feature has.

Reporting hides the post locally and does not persist that: blocking is what
solves it for good, and storing "posts this user hid" would be another
collection and another read per feed open.

## Admin panel: the moderator goes through the rules, not over them

`site/admin.html` + `site/admin.js` (plain JS, Firebase web SDK via CDN, no
build) is the moderation queue, served at `/admin` on the existing Hosting.
Access is decided by `function isAdmin()` in `firestore.rules` — a **fixed
uid**, not a custom claim, because a claim needs a service-account key and a
uid is not a secret (`list` on `posts` hands them out). The **same uid literal
is duplicated in `storage.rules`** (admin delete under `posts/{uid}/…`) —
change both together. The rules tests extract the literal from
`firestore.rules` itself, so swapping the uid never desynchronizes them.

What the admin gets: `get, list` on `reports`; the **same pinned tombstone**
on other people's posts (not arbitrary update — the shape conditions apply to
him too); `delete` on any comment; and `moderation/{alvo}` (admin-only), where
the id is the **target** (`p_{postId}` / `c_{postId}_{commentId}`), so one
decision settles every report of that target. Reports stay immutable; the
pending queue is `reports` grouped by target minus `moderation`, joined
client-side. What he deliberately does not get: reading `user/{uid}` (CPF),
real post deletes, writing `norouterule` — the "o raio do admin PARA aqui"
test pins that down; if it fails, someone turned `isAdmin()` into a superuser.

The panel never checks "is admin" in JS: it just reads, and
`permission-denied` renders as "esta conta não tem acesso" — a different
sentence from "fila vazia" and from "sem rede", the `getWeather` rule again.
Reported text goes into the DOM via `textContent` only, never innerHTML —
reported content is by definition the app's most hostile text. When App Check
arrives, the panel's Web App (`1:87511151381:web:…`) needs a reCAPTCHA
provider registered or the panel stops working. See
`docs/specs/painel-admin.md`.

## Automatic moderation: the machine triages, the owner judges

`functions/moderacao.js` runs on every post and comment creation
(`onDocumentCreated`, **never `onWrite`** — the tombstone it writes would
re-fire an `onWrite`, which is the self-paying trigger loop). The classifier
is Gemini (`gemini.js`, `gemini-2.5-flash-lite` via **Vertex AI**, service
account, no key on disk; image goes inline in the same call — no OCR); the
decision table is `veredito.js`, a pure module like `texto.js`.

**The tombstone destroys** (`text: ''`, no way back through the rules), so
the design is two tiers: GRAVES (`sexual-menores`, `ameaca`) at confidence
≥ 0.8 are removed — but only after the original is copied to
`quarentena/{alvo}` (Firestore doc + photo moved to `quarentena/…` in
Storage, which is what revokes the any-authenticated read). Everything else
(AMBIGUAS: `racismo`, `golpe`, `sexual-explicito`) only files an automatic
report `reports/{alvo}__maquina` into the panel's queue. **Racism is
deliberately tier 2** — weakest classifier precision in pt-BR; promote it
with the panel's data, not by guess. The quarantine serves both errors:
machine wrong → restorable; machine right → evidence, which is preserved and
reported (SaferNet), never destroyed.

Order inside a removal is the spec: quarantine doc → photo move → tombstone
→ report. Everything reads from `event.data` (the created snapshot), never a
re-read, so retries (`retry: true`) rewrite the same bytes — the emulator
suite runs `moderar()` twice to prove it. **API failure never removes**: the
function throws, the platform retries, and the worst case is the post stays
up with the human report channel intact. Vertex refusing the input
(`PROHIBITED_CONTENT`) is a *signal*, not a failure — it is Google's
highest-precision filter firing, and it removes; generic `SAFETY` blocks
only file a report. Safety settings are `BLOCK_NONE` on the configurable
categories because a filter that faints before what it came to judge judges
nothing.

In the emulator the classifier is a deterministic fake (marker-driven:
`[[grave:ameaca]]` etc.), selected by `FUNCTIONS_EMULATOR`/
`FIRESTORE_EMULATOR_HOST` — unlike FCM, the real call costs money and needs
credentials the emulator lacks. One emulator scenario (M6) kills the
function **on purpose** (fail-open is throwing); `run-emulador.sh` therefore
asserts exactly **one** `Your function was killed`, not zero. The admin uid
literal now lives in **three** places: `isAdmin()` in `firestore.rules` and
two matches in `storage.rules` (posts delete, quarentena read) — change all
three. `quarentena` is admin-read-only, client-write-never, Admin SDK only.
See `docs/specs/moderacao-automatica.md`.

Comment threads use `snapshots()` while the wall uses `get()` — a listener on
the wall re-delivers documents on every like by anyone, to everyone with the app
open; a listener on a thread re-delivers one post's comments to the person
staring at them. `parseComments` re-sorts in Dart even with `orderBy` in the
query, because `serverTimestamp()` arrives **null** in the local snapshot and
null sorts first: without it a just-written comment jumps to the top of the
thread and drops back a second later. `count()` gives the card's comment
badge and cannot discount blocked authors — the sheet reports the number it
actually drew when it closes.

## Filters: empty and complete are the same answer

The company rail on the route list is multi-select and has **no "all" segment**,
because an empty set and a full one both mean *show everything*. That rule lives
**once**, in `_passes` of `Utils/routeFilter.dart`, and serves both the company
rail and the status chips — written twice, one copy falls behind on the first
adjustment. Tapping a lit segment emits *that* segment: the widget never toggles
itself, because two places toggling on their own is how one tap ends up marking
on one half of the screen and unmarking on the other.

`RouteOrder.pertoDeHoje` is the default and **returns the list untouched**.
Ordering by distance from today belongs to `RouteController.watchAll` and to
nowhere else — see `docs/specs/lista-iter.md`. A second implementation would be
two lists disagreeing about what "today" is.

**A saved money range and freshly computed bounds are not the same era.** The
filter stores reais, the bounds come from the current list, and between one
opening and the next the list changed — the very screen that opens the sheet
deletes routes by swiping and edits values in the form. A 300–500 range over a
list whose ceiling dropped to 250 makes `RangeSlider` **throw**
(`assert(values.start >= min)`). The range is *discarded*, never squeezed: a
filter that rewrites itself misleads more than one that switches off, and it
leaves the badge with it. `valueBounds` compares the **raw** values, before
rounding — written after it, a single R$ 123 route produced a perfectly valid,
perfectly useless 120–130 band.

**`home.dart` is `body: screens[current]`, not an `IndexedStack`.** Switching
tabs unmounts the screen and disposes its `State`, so nothing a screen holds in
`setState` survives — the filter, the expanded card, the last snapshot. Holding
the *widget* in a `late final` field preserves the widget and never the state.
The first version of `docs/specs/filtros.md` claimed the opposite and was on its
way to becoming a code comment; the fix was reading `home.dart`, which is the
only thing that ever settles it.

Week arithmetic goes through the `DateTime` constructor, never `Duration`:
`DateTime(y, m, d - (weekday - 1))` for Monday, `d + 6` for Sunday. `add(const
Duration(days: 7))` adds 168 hours, which in a DST zone lands on the wrong hour
of the right day and moves a period's edge by a day. Brazil dropped DST in 2019
and Fortaleza never had it, so both spell the same result today — the
constructor is chosen because it stays right elsewhere and costs nothing.

## A paleta de um card é o conjunto inteiro

`ChartPalette` carries the gradient, the bar colors and the progress fill
together, and `ChartCard`/`BarRankChart`/`FailureRateCard` all take one. Swapping
only the gradient is what breaks: the bar colors were chosen **against the blue**,
and the salmon `#FF8A80` on orange is the same color twice.

`ChartPalette.alerta` — the insucesso carousel, which closes the charts screen —
is blue's complement at the same Material steps the blue uses (900/700/400), so
the antagonism comes from construction rather than trial and error. Its four bar
colors passed the data-viz validator on chroma, protan/deutan separation, the
normal-vision floor and contrast against the surface. The one check they "fail"
is the lightness band, which is calibrated for a neutral near-black surface — on
a bright saturated orange the bar has to leave that band to contrast at all.

Measured on the same validator and left alone on purpose: the **blue** palette
fails the normal-vision floor — its first two steps (`#69F0AE` green and
`#84FFFF` cyan) sit at ΔE 11.2, under the 15 threshold, so the top two bars are
hard to tell apart even with full color vision, and `#FF8A80` has 2.02:1 against
the blue. Both are discharged by the direct labels every bar carries. Repainting
the blue card is a visible change nobody asked for; fix it deliberately, not as a
side effect.

Bar color follows **rank position**, not the company — Shopee is green when it
leads and cyan when it is second. That is the opposite of what data-viz practice
asks for, and it is deliberate only in the sense that the bairro charts have
more entities than any fixed palette could name. If the company charts ever get
entity colors, `companyColor` already exists for it, and the bairro charts must
keep the positional palette.

## O gráfico anima a grandeza, nunca o número

`ChartMotion` (`widget/chartCard.dart`) is the single duration and curve for the
charts screen — 650ms `easeOutCubic` for the drawing, 300ms for the screen's
fade-in. Bar height, progress width, share slice and the fl_chart line animate;
**numbers and labels swap with no transition**, because text in transition is
unreadable text, and the number is exactly what the reader is trying to read
while the drawing moves.

`TweenAnimationBuilder` with `begin: 0` covers both cases with one widget: on
first mount the bar grows from the floor, and afterwards `begin` is ignored — it
departs from wherever the bar *is* toward the new value, which is what makes
switching period read as the same chart changing instead of another chart
appearing. The content always goes in as the builder's `child`, never mounted
inside it, or every frame rebuilds the whole chart.

Two things deliberately have no entry animation, for one reason: **you only grow
from a zero that exists**. The proportion bar starting at zero would show all
slices *equal* in the first frame — a split that was never true; the line rising
from zero would draw revenue that never happened (and `AnimatedWidgetBaseState`
does not fire on first mount anyway). See `docs/specs/graficos.md`.

## One sliding indicator, three rails

`SlidingIndicator` (`widget/slidingIndicator.dart`) is the only thing in the app
that marks "this one is selected" by moving: the bottom `GlassNavBar`, the
`GlassTabs` at the top of Amigos and the single-choice `SegmentedSelector` (the
Ranking criterion) all use it. The criterion rail used to give every segment
its own pill animating in 150 ms, so a tap faded the old one out *while* fading
the new one in — two half-lit segments for an instant, the "pisca dois" the
owner reported, made worse by a label that jumped to full opacity before its
pill existed. One indicator per rail makes that impossible. The motion is
"liquid" on all three (leading edge first, trailing edge 120 ms later) with no
switch to turn it off: a second way of moving is a divergence waiting to
happen. Labels and icons follow it through `SlidingIndicator.contentCurve` —
lighting with the leading edge, dimming only once the trailing edge leaves —
or a white label sits on the white pill for an instant and the flicker comes
back by another route. `SegmentedSelector.multi` (the company filter) keeps a
pill per segment, because lighting several is its whole point.

The period selector of Gráficos and Resumo is `PeriodNavigator`: `GlassTabs`
for Mês · Semana · Personalizado over the Ranking's `‹ OUTUBRO 2026 ›` bar.
Five preset chips did not fit equal slices ("Semana Anterior"), so they
scrolled and hid Personalizado off-screen — and "anterior" was never an option,
just the same range one step back. `PeriodSelection` (`Utils/periodSelection.dart`)
owns the rules: › stops at the current period, ‹ has no limit, switching
between Mês and Semana lands on the period holding the **last day on screen,
clamped to today** (so Este Mês → Semana is this week, and August → Semana is
August's last week), and Personalizado keeps the dates. Month and week math is
`monthAt`/`weekAt` in `periodPreset.dart`, one implementation for both selectors.
The list's filter sheet still uses `PeriodPresetFilter` chips on purpose:
every section there is a chip, and "Todo o período" only exists there. The
company rail is glass too (`SegmentedTone.glass`) but keeps a **white** pill
per company — it is multi-select, and the Amazon logo is blue.

The Ranking is a `RankingBoard`, one card: blue head (month, criterion, hint)
over the rows. Rows are `AnimatedPositioned` keyed by uid, so changing
criterion or month *moves the same people* instead of swapping the list, and
numbers change on the first frame — the chart rule, animate the magnitude and
never the number. Rows are opaque white and the user's own row is the last
child of the `Stack`, so rows crossing mid-reorder cover each other cleanly
instead of mixing their text. Row height comes from `RankTile.heightFor`, a `TextPainter`
measurement with the device's `textScaler`; a fixed number clips the row under
the system's large font. While a month loads the board dims what is on screen,
because those rows are the **previous** month's — they used to sit at full
opacity under the new month's title. See `docs/specs/redesenho-amigos.md`.

## Forms: a blue head, a white card, and a purple theme

The fuel-up form (`AddSupply`) is the first form redesigned, and its pieces
live in `widget/formParts.dart`, so the maintenance form and the electric
recharge reuse them instead of copying the gradient. See
`docs/specs/redesenho-abastecimento.md`.

- `FormHeadCard` holds what is **typed and checked against the pump**
  (vehicle, fuel, value, litres, price per litre). `FormDetailCard` of
  `FormDetailRow`s holds the **context** (date, station, odometer).
  `FormPrimaryButton` is the button. The blue is `ChartPalette.azul`, the
  palette rule again, never a new blue.
- **The app theme stays deepPurple.** The blue belongs to the pieces.
  Changing the seed would recolour every screen not yet redesigned.
- **No glass here.** Glass needs the Home background and the nav bar behind
  it, and a pushed form has neither.
- An error inside the blue goes through `errorBuilder`, white on white 18%.
  Material's red on that blue is close to 1:1 contrast.
- **A suffix is drawn at the end of the field, not after the text.** Litres
  use `IntrinsicWidth` so the "L" follows the number, and the whole column
  takes the tap. The value cannot sit in a `FittedBox`, which takes away
  the bounded width a text field needs, so its font size comes from
  measuring the text with the system `textScaler`. The price is a `Text`,
  and there `FittedBox(scaleDown)` works.
- The vehicle row only offers "Trocar" with two or more vehicles. It also
  offers "Escolher" when an edited fuel-up's vehicle was deleted, because
  the old dropdown allowed that. Its second line has **no line limit**: the
  fuel comes last ("… Mec · Flex"), which is the part an ellipsis cuts, and
  for a vehicle that is not flex that line is the only place it appears.
- **Pieces move, they are not copied.** `FormHeadMoneyField`,
  `FormHeadError`, `FormHeadText`, `FormVehicleRow`/`pickFormVehicle` and
  `FormDetailRow.inputDecoration` live in `formParts.dart`;
  `expenseDayLabel` and `storedOnDay` in `Utils/dated.dart`. The fuel-up,
  the maintenance and the vehicle forms all use them. What a screen does
  when the vehicle changes stays in the screen (`onPicked`).
- **`FormPrimaryButton` has a minimum height of 54, never a fixed one.**
  At 2× system font "REGISTRAR ABASTECIMENTO" takes two lines, and a fixed
  54 px cut the second. The button grows; shrinking the text would undo
  the font size the driver asked for, exactly on the button.

`AddMaintenance` is the second form on these pieces; see
`docs/specs/redesenho-manutencao.md`. Two rules came with it:

- **It has a Data row, with the fuel-up's rules**: today stores now,
  another day stores noon (`expenseDateFor`), never the future, and an
  edit that keeps the day keeps the stored date, hour included. Before, it
  stored the moment of the tap, so a tyre change registered at home a week
  later landed in the wrong period of the expense card.
- **The KM do painel is stored and read by nothing.** There is no reminder,
  so no text may promise one; the number waits for the spec that builds it.

The line under Reparo | Substituição says what saving may do ("pode
atualizar o preço da peça …"), only when **this** vehicle has the item's
part (`matchingPart`), never from the item alone: an electric car without
Óleo promises nothing on "Óleo do motor". "Pode", not "vai" — with the same
price as the cadastro the question never comes. The part is named in quotes
because "o preço do Bateria" is not Portuguese.

`VehiclesScreen` ("Meus veículos") is the first list on these pieces; see
`docs/specs/redesenho-meus-veiculos.md`. The vehicle in use is a
`VehicleHeadCard` (blue head), the others are `VehicleRow`s in a
`FormDetailCard`, and the old `VehicleCard` is gone.

- **A cost never appears without its missing parts.** `VehicleCostSummary`
  (the "Custo por km | Rota de 50 km" pair plus "Fora da conta, faltam
  dados") is **one** piece used by the vehicle form and the list's head,
  and `VehicleRow` repeats the warning in short form. Before, the list
  showed a Fit with an unpriced tyre at R$ 0,7793/km instead of R$ 0,8193,
  with no word — and the list is where the vehicle is chosen.
- **Every vehicle slides, the head included**: that is how the vehicle in
  use is deleted. The "Editar" pill is only the visible shortcut for the
  most common reason to open the screen. Switching stays one tap, without
  confirmation — it is undone by another tap and the past is frozen.
- **The screen is injectable** (`vehicles`, `activeVehicleId`,
  `suppliesLoader`, `activator`, `deleter`, `formOpener`), each falling
  back to Firestore. Its tests were written against the old layout and
  passed unchanged on the new one, which is what they were for. The toast
  is a `RichText`: find it with `find.text(msg, findRichText: true)`.
- `FormHeadPill` (was `_HeadPill` in the vehicle form) and
  `FormDetailCard.indent` (default 64, `VehicleRow.textInset` = 70 for the
  larger thumbnail) moved into `formParts.dart` for this screen.

`AddIter` ("Nova rota" / "Editar rota") closed the series: the last screen
still drawn by hand from the first days of the project. See
`docs/specs/redesenho-nova-rota.md`. The head holds the company tiles, a
status strip that opens a sheet (each status with its `statusMeaning`) and
the value; "Quando" holds date, time and weather; "Para os gráficos" holds
what only feeds the charts. The button names what saving does (AGENDAR
ROTA … REGISTRAR IDA SEM ROTA), and SALVAR ALTERAÇÕES when editing.

- **The body is a `SingleChildScrollView` + `Column`, never a `ListView`.**
  A `ListView` builds lazily and a `Form` validates only mounted fields, so
  a required field scrolled out of view would stop being required.
- **Sem Rota hides, it never clears.** Packages, stops, bairros and
  failures leave the tree (the save does not write them for a trip), so
  their validators do not run, and the controllers keep what was typed:
  going back to Concluído brings it all back. A field on screen that the
  save discards would be the screen promising what the save does not do.
- **Re-picking Sem Rota re-reads the rule.** The sheet has no early return
  for the same status, because that is how a driver retries a failed read
  of `norouterule` (the old dropdown did the same, by accident).
- **The weather line has four states, and none of them is a sun it did not
  see**: "Consultando…", the sky, "Não deu para saber" (null from
  `getWeather`) and "Sem informar" (the driver chose nothing). An edit
  never fetches, so a route stored without weather reads "Não registrado".
  The fetch is injectable (`weatherLoader`), like `ruleLoader` and `saver`.
- **KM reopens exactly as stored**, without `.0` (48210, 48273,5) and never
  rounded, so saving untouched cannot change it. Zero reopens empty: the
  save stores `0.0` for a blank field. Only the "63 km rodados" hint
  rounds, because the difference of two decimals carries float noise.
- **Failures are one counter.** `isInsucessoSelected` is a getter
  (`insucessoQnt > 0`); there is no switch to get out of step with the
  number. A stored route with `isInsucesso: true` and no quantity reopens
  with 1, as it did with the switch on.
- Bairros read in full (`bairrosLine` in `Utils/routeStyle.dart`). The old
  20-letter cut made "Distrito Industrial I" and "III" the same text.
- `Utils/calendar.dart` (the weekday icon) is gone; the SEG…DOM images are
  still in `assets/images`, used by nothing.
- **The two sheets of the metrics card follow the redesigned sheets**
  (white, drag handle, question title, the form's blue, `FormPrimaryButton`):
  `showBairrosMultiSelect` ("Por onde passa a rota?", shared with the
  reader's review) and `showInsucessoBairroSelect`. Both apply each tap
  **immediately**, so the button is "PRONTO" and only closes — the old
  "Confirmar" promised a confirmation that never existed. The bairros sheet
  has a fixed height (filtering must not shrink it under the finger) and
  rises with the keyboard, which used to cover its button. The distribution
  uses `FormStepButton`, the same −/+ as the Insucessos row, and its
  progress is grey, not amber: leaving failures without a bairro is allowed.

The tests' `_pump` mounts a `SizedBox` before the screen. Pumping a second
`MaterialApp` over the first **reuses the `State`**, so `initState` — which
fills the form from the route — never runs again: the test that proves the
Sem Rota discount does not compound across edits passed with the very bug
it exists for. Any test that "reopens what was saved" needs that unmount.

## Leitor de pacotes: the QR counts, the OCR reads, nothing about the recipient stays

Swiping an **Agendada Mercado Livre** route — and only that,
`RouteSlidable.canReadPackages`, tested over all 15 status × company pairs —
opens `PackageReader`: the camera reads each label, a bar counts R/C/A, and
saving moves the route to Em rota with packages, stops, `adress` and
`pacotesPorBairro`. See `docs/specs/leitor-de-pacotes.md`.

**The QR is only the identity.** Its whole content is
`{"id":"<shipment>","t":"lm"}` — no address, no type. `shipmentIdFromQr` is
what dedupes, since the camera sees one label for dozens of frames. Bairro,
letter and stop come from the printed text, parsed by `readLabel`
(`Utils/packageLabel.dart`), a pure function over `OcrLine` (text + box) whose
tests use the real label photos as fixtures.

**OCR is a native channel, not a pub package.** `iter/ocr`
(`services/textReader.dart`) is answered by Apple Vision in
`ios/Runner/TextReader.swift` and by ML Kit (Gradle, bundled Latin model) in
`MainActivity.kt`. `google_mlkit_text_recognition` was installed first and broke
`flutter build ios --simulator`: ML Kit's iOS frameworks ship only `x86_64` and
device `arm64`, no Apple-Silicon simulator slice, and the workaround (every
simulator build as Intel under Rosetta) would tax the whole app. Do not bring it
back. Swift files in `Runner` are registered by hand in the four places of
`project.pbxproj`, like `SceneDelegate.swift`. The contract is pixels with the
origin top-left — the space of `mobile_scanner`'s `Barcode.corners`, because on
both platforms the plugin computes the corners on the very upright image it
returns with `returnImage: true` (read in its source, confirmed on the device).

**The letter needs a second look.** At arm's length the QR is ~100 px in a
1080×1920 frame and the R/C/A stripe ~12 px, white on black — Vision does not
even return it. `_lookAtStripe` then calls `readRegion` on `letterWindow`
(below the QR) with a sequence of preparations, stopping at the first unique
letter: the tight stripe (`stripeReach`, 0.4 of the QR height — 0.3 cuts the
letter) binarized with Otsu, which is the only one that read an A; the wider
window inverted, which read R and C on the device; then both in Vision's
`.fast` mode, which reads a lone "C" that `.accurate` drops even drawn clean.
`letterIn` returns `null` on two different letters — a letter is never guessed,
because an A counted as R is the closed agency nobody removes. The first read
after opening the screen pays ~2.5 s of model warm-up; afterwards a read takes
150–450 ms, second look included.

**Bairro: only list names, a tolerant anchor.** The block starts at the line
that begins like "Endereço:" (≤ 2 letters off — the cedilla is the first thing
worn thermal print loses), joins the left-aligned lines below down to CEP /
"Cidade de destino" / Complemento (matched as whole phrases: a bare "Cidade"
would end the address of whoever lives in Cidade 2000), and takes the text
after the last comma. Vision often splits that line or reads the comma as a
period, so when that text does not match, each block line is tried whole. A
fuzzy match must be the **only** candidate within tolerance, not merely the
nearest: several pairs of the list are 1–2 letters apart (Praia do Futuro I/II,
Conjunto Ceará I/II, Jereissati I/II, Bela Vista/Boa Vista, Damas/Dunas,
Pici/Picuí, Itaperi/Vila Peri). That only protects when both neighbours are
listed: "Distrito Industrial" without its numeral becomes "Distrito Industrial
I", because III is 3 letters away and the list has no II. A
stop is CEP + house number — same building, any apartment, as the Mercado
Livre app counts; missing either makes the package its own stop, so the error
goes to *more* stops, which the review shows.

**The recipient's data never leaves the device.** The label carries a third
party's name, street, CEP and complement. Only the bairros and the totals are
saved (see the five fields below) — **not the letter**, nor the R/C/A counts,
which exist on screen for the driver to type into the Mercado Livre app; CEP,
number and shipment id live in the session's memory. The frame goes
to a temp file (`iter_etiqueta_*`) deleted in `finally` and purged when the
screen opens and closes. No OCR text in any log — `debugPrint` prints in release
too. The debug-only `labelDiagnostics` reports positions, counts and yes/no; it
is what found both device problems (letter too small, comma lost) without
logging anybody's address.

**`pacotesPorBairro` is easy to erase silently.** Only the reader writes it and
the form never shows it, so the two paths that rewrite the whole route must
carry it: `NewRouteModal.withProvision` (the save that *concludes* the route,
when it becomes chart data) and `AddIter`'s `set`, which reconciles it with the
screen's bairros and Pacotes. Dropping it from `withProvision` fails four tests.
`failureRatePerBairro` uses it through `_attributeByBairro` — the same
exact-plus-leftover rule as the failures, because the index divides one by the
other.

**Saving is an `update` of five fields**, built by
`RouteController.packageFields` for both save and undo, so the undo cannot miss
a field the save wrote. Unlike Pagar it does **not** await the server: at the
CD, offline, an `update` only completes when the network returns.

**Running it on the iPhone.** Debug only attaches over a **data cable** — the
wireless mDNS discovery failed twice — with Developer Mode on. A `flutter run`
in the background takes `kill -USR1 <pid>` for hot reload and `-USR2` for hot
restart; changes to the native channel need a new run. Cable + debug + camera
overheats the iPhone within a session (iOS paused charging mid-checkpoint), so
long field tests run a `--release` build installed once and used unplugged —
but the per-read log (`Leitura: … ms … 1D=QR …`) exists only under
`kDebugMode`, so timings still need short cabled sessions.

### Leitor 2: the CEP and the code on top

See `docs/specs/leitor-de-pacotes-2.md`. The bairro now also comes from the
**CEP**, through an offline table, and the barcode above the QR counts a package
when the QR does not read. Neither needs a network, and neither saves anything
the first reader did not.

- **The code on top is the QR's `id`, 10 to 12 digits** (`_linearShipmentId`;
  the QR's own `id` rule stays 6–20). It counts only with every corner inside
  the aim frame and never when a QR is in the frame, and its corners never
  reach the letter: the black "67 FSP02" boxes sit right under it. That the
  1D equals the QR's id was **observed on the iPhone, not enforced** — the
  debug log prints `1D=QR`, and it must read "sim" on R, C and A labels on
  both phones before anyone relies on it.
- **Without the "Endereço:" anchor, the CEP is read only inside the aim
  frame**, and only when it is the one distinct labelled CEP there; otherwise
  the next label in the pile gives its CEP to this package. With the anchor it
  is `_cepBelow`, the first labelled CEP below it, and the frame does not
  filter that path. The CEP gives the **city by range** (`cityOfCep` in
  `Utils/cepTable.dart`).
- **Matching is restricted to the city.** With a city: exact in that city
  (list, then Correios aliases), then exact in another city — which is
  `cidadeNaoBate`, never a match — then a fuzzy match that must be the only
  candidate in that city's list. Without a city: exact, then unique-near over
  all names, no aliases; when a later frame brings a CEP, the session
  re-matches the name inside that city, so the result is what the whole label
  would have given.
- **The decision is recomputed from both sides' evidence on every frame**
  (`decideBairro`, driven by `PackageSession`); only a manual choice and a
  conflict stay stuck. Each side keeps its first read; a second, different
  value from the same side is a conflict. **The CEP alone never beats the name
  read on the label**: name X with a CEP saying Y goes to "A conferir", never
  to Y.
- **The street confirms only inside the recipient's address block**, with two
  distinct street words of 4+ letters that are not template, street-type or
  title words (`_neverConfirms`). Over the whole frame, the recipient's
  surname confirmed streets.
- **The table's names match exactly, never approximately.**
  `correiosOverrides` (today only "São João do Tauape" → Tauape) applies on
  the table path only; the label path uses the lists and aliases.
- `cepTable.dart`, `bairros.dart` and `text.dart` import **no Flutter**:
  `tool/cepTable.dart` imports them under plain `dart`, and
  `cepTableTool_test.dart` parses their directives and fails on anything else.
- **The table is ODbL** (CEP Aberto), and three places carry that: the asset's
  header, a line in the review shown when any package used the table, and a
  copy at `site/dados/ceps_rmf.tsv` on Hosting, with a test that both files
  are byte-identical. No `LicenseRegistry`. The command that regenerates it is
  in the spec's Commands, and its output must match both copies byte for
  byte — that equality is what replaces the privacy grep on those two files,
  which carry real (public) street names.
- The asset is declared in `pubspec.yaml` as a **file**, never its folder; a
  test checks it.
- `loadCepTableAsset` returning `null` means **could not find out** (load or
  decode failed) — the `getWeather` rule — and the reader goes on by the name
  on the label. A malformed line never throws: it counts in `malformedLines`,
  which the asset test pins at 0.
- **Never remount the `MobileScanner`.** It is built once (`late final`) and
  passed as a child: in debug, a new `MobileScanner.initState` stops the
  platform camera while the controller still thinks it runs, and the preview
  goes black.
- **The aim frame's notifier has only paint listeners** (the clipper's
  `reclip`, the border's `repaint`). It is written in `performLayout`; a
  `ValueListenableBuilder` on it would schedule a build during layout.
  `_onDetect` reads `.value` without listening.
- **With the camera denied, `resumed` restarts it only once, and only after
  "Abrir ajustes"**: the Android permission dialog itself causes `inactive` →
  `resumed`, so restarting on every one loops the dialog. With permission,
  every `resumed` restarts it (outside the review).
- A counter at **zero does not light** (`counterEmphasis`): "A 0" in solid red
  asked for attention to something that does not exist.

## Widget tests cannot tell you whether text fits

Two traps, both hit for real in this project:

**Wrapping is not overflow.** `tester.takeException()` catches `RenderFlex
overflowed`, but a label that wraps to two lines raises nothing — the test stays
green and the broken layout ships. A `SegmentedButton` reading "Substituição"
passed three width tests and still wrapped on the user's iPhone.

**The default test font is square.** Measured: 14.25 px per character at
`fontSize: 14`, every glyph one em wide. "Substituição" is 171 px in a widget
test and roughly 85 px on a device. Asserting "does it fit?" therefore fails
layouts that work, and designing to satisfy it means designing for a font that
does not exist.

So test the *cause*, not the symptom: that a control gets the full width, that
two fields share a row, that a `DropdownButtonFormField` has `isExpanded: true`.
Those hold regardless of font. Whether the text looks right is the device's
call — see `test/widget/addMaintenance_test.dart` for the pattern.

## iOS device builds

Installing on a physical iPhone can fail with `No code signature found` on a
Pods framework (`grpcpp.framework` is usually the first one iOS checks). It is
almost never a Podfile or signing-config problem — `DEVELOPMENT_TEAM` is set and
`CODE_SIGN_STYLE` is Automatic in the project.

CocoaPods deliberately leaves pod frameworks unsigned (`CODE_SIGNING_ALLOWED =
NO`, 75 times in `Pods.xcodeproj`); the Runner's `[CP] Embed Pods Frameworks`
phase signs them on the way in. A corrupted DerivedData makes that phase copy
frameworks from mismatched builds, and the `.app` ends up **partly** signed —
that mix is the tell. A build genuinely made without signing leaves *all* of
them unsigned, `App.framework` included.

The fix is the cache, and it is safe — nothing but build artifacts:

```bash
rm -rf ~/Library/Developer/Xcode/DerivedData/Runner-*
flutter clean && flutter pub get
flutter build ios --debug          # ~11 min; re-signs all 37 frameworks
```

Verify before blaming anything else:

```bash
for f in build/ios/iphoneos/Runner.app/Frameworks/*.framework; do
  codesign -dv "$f" 2>&1 | grep -q "not signed" && echo "unsigned: $f"
done
```

A related symptom of the same corruption is
`unable to rename temporary '…/round_robin.o.tmp'` while building gRPC-Core.

### Xcode 27

Two changes arrived with Xcode 27.1, and neither is a project bug:

- **Pods below iOS 15.0 are an error**, no longer a warning ("Target
  Integrity: … deployment target … is set to 12.0"). Several podspecs still
  declare 9.0–13.0, so the `post_install` in `ios/Podfile` raises every pod
  below 15.0 to 15.0 and leaves those above alone. The app itself already
  targets 15.0.
- **There is no `Simulator.app`**: it became `Contents/Applications/DeviceHub.app`.
  Flutter 3.41 looks only at the old path, so `flutter emulators` lists nothing
  and VS Code offers no "Start iOS Simulator". `flutter devices` only shows a
  simulator that is already booted: boot one with `xcrun simctl boot <UDID>`
  (`xcrun simctl list devices` for the ids) or from DeviceHub, then run.

## Portrait only

The app is locked to portrait natively: `ios/Runner/Info.plist` lists only
`UIInterfaceOrientationPortrait` for iPhone, and the activity in
`AndroidManifest.xml` has `screenOrientation="portrait"`. Not
`SystemChrome.setPreferredOrientations` in Dart — the native declaration also
covers the launch, so the app never opens sideways for a frame, and a Dart call
on top would be a second place to disagree. The iPad key keeps all four,
because iOS multitasking requires it. Android Lint warns about a locked
orientation (the warning is about tablets and ChromeOS); the release build
passes with it.

## Android release signing

`android/app/build.gradle.kts` signs `release` with the Play **upload key**
described in `android/key.properties` (gitignored, holds the passwords and an
absolute `storeFile` path — Gradle does not expand `~`). The keystore lives
outside the repo, in `~/keystores/`. Without `key.properties` the release falls
back to the debug key with a warning, so a fresh clone still builds; the Play
Console rejects that bundle on upload, which is where the mistake should surface.

Play re-signs the app with its own **app signing key**, whose SHA-1 is not the
upload key's. Google Sign-In matches the installed app's SHA-1 against the
Firebase Android app, so both SHA-1s (Play Console → App integrity, and the
upload key's) must be registered there and `google-services.json` re-downloaded
— otherwise the build from the store cannot log in, and login is Google-only.

## Telling everyone to update: the `todos` topic

Every device that registers for push also subscribes to the `todos` topic
(`PushMessaging.topicoTodos`) — device-level, never undone on sign-out,
because it speaks for the app, not the account. A console message to that
topic with custom data `tipo` = `atualizar` opens the iter page on the Play
Store when tapped (`pedeAtualizacao` → `services/appStore.dart`), and the
in-app toast offers "Atualizar" instead of "Ver". It is deliberately **not** a
`NotificationKind`: those are tabs the Home switches to, and this one leaves
the app. It only works on installs that already have this code — a
notification can never teach an older version a new destination. Nothing
happens on iOS: the app is not on the App Store. See
`docs/specs/notificacoes.md`.

## Deleting an account: the Auth trigger cleans, the app only deletes the user

`GoogleSignInService.deleteAccount()` reauthenticates with Google (always — it
doubles as the second confirmation) and calls `user.delete()`. **Everything
else** is `excluirConta` in `functions/conta.js`, a 1st-gen
`auth.user().onDelete` (2nd gen has no user-deletion trigger). The client
could not do it: `fcmTokens` is unreadable even by its owner, `precos` is
immutable, and finding someone's comments on other people's posts needs a
collection-group query. Because the trigger is the Auth deletion, deleting a
user in the Firebase console — how a request from the web page is served —
cleans up the same way. See `docs/specs/exclusao-de-conta.md`.

The app never learns whether cleanup finished, so the function has
`failurePolicy: true` and **every step must stay safe to repeat**. The
emulator suite runs it twice to prove that.

Three things are easy to break:

- **Friendship edges before invite markers.** `aceite` fires on the deletion of
  `friendRequests/{a}/outgoing/{b}` and reads `friends/{a}/list/{b}`. With the
  edge still there, the ex-friend gets "fulano aceitou seu convite" from a
  deleted account. The order lives in `desfazerVinculos` (all edges awaited
  before any marker). The emulator's "no false aceite" check is **not** proof of
  it: the trigger reads asynchronously, and with the order reversed the edges
  would usually be gone by then anyway.
- **`firestore.indexes.json` holds collection-group overrides** on `uid` for
  `comments`, `likes` and `precos`. The emulator does not enforce indexes, so
  the suite passes without them, and production dies with
  `FAILED_PRECONDITION` — then retries for seven days. A field override
  replaces the automatic indexes on that field, which is why each entry repeats
  the three collection-scope ones.
- **Deploy order:** indexes (wait for "Enabled"), then the function, then the app
  with the button. With the button live and no function, `user.delete()`
  succeeds and every document stays behind with nobody holding the uid.

What stays is decided by who can read it: posts become the same tombstone as
`PostController.erase` (other people's comments under them are theirs), price
reports stay but **lose `uid`** because `precos` is world-listable and the feed
hands out uids, and reports stay as they are because only the console reads
them.

The emulator has no FCM: a fake token seeded before any notification is sent to
real FCM, comes back `invalid-argument`, and `push.js` deletes it as dead. Seed
tokens **after** the last notification of a scenario, or a "was deleted" check
passes without the code under test doing anything.

`site/` is Firebase Hosting (`/privacidade`, `/excluir-conta`), the two URLs the
Play listing requires.

## Ads: demo units unless production says otherwise

The feed shows AdMob banners (`docs/specs/anuncios-no-feed.md`). The ad unit
comes from `feedBannerUnit()` in `lib/Utils/adUnits.dart`, and the **real**
unit needs both a release build **and** `--dart-define=ANUNCIOS_REAIS=true`.
Everything else — debug, profile, and the release uploaded to the closed test —
requests Google's demo units, which belong to no account. The closed-test
testers are the owner's acquaintances; real ads in their hands is the invalid
traffic that gets AdMob accounts suspended. Only the production build passes
the flag.

Requests are always `AdRequest(nonPersonalizedAds: true)`: that is what lets the
app skip a consent form under LGPD. Personalized ads need UMP consent first and
a privacy policy change with it.

`FeedBanners` caches one `BannerAd` per **anchor post id**, never per list index
(an `AdWidget` cannot reuse an `Ad`), keeps them while the tab lives, and never
re-requests an anchor that got no fill — the slot collapses instead. The slot
requests after the frame, never from `build`, with its measured inner width, and
asks for an inline adaptive banner capped at `kFeedBannerMaxHeight`, the same
height the frame reserves, so the list never jumps down.

The App IDs in `AndroidManifest.xml` and `Info.plist` are the real ones; without
them the SDK kills the app at launch. `ios/Flutter/*.xcconfig` carries
`CLANG_ALLOW_NON_MODULAR_INCLUDES_IN_FRAMEWORK_MODULES` because
google_mobile_ads 9.1.0 does not compile without it. XML comments cannot contain
`--`, which is why the manifest comment spells the flag without it.

`site/app-ads.txt` is served from `iter-mn.web.app`; the Play listing has to name
that site for AdMob's crawler to find it.

"Postos da região" also carries a banner: one after every fifth station, never
after the last (`stationAdAfter` in `Utils/stationAds.dart`), same
`FeedBannerSlot`/`FeedAdSlot` as the feed. Its anchor is the **ordinal**
(`stations-ad-0`), not the preceding station's id — the text filter rebuilds
the list on every keystroke, and a station anchor would request a new banner
per letter. On Android it has its own unit (`postos-banner`); on iOS
`stationsBannerUnit()` still points at the feed's.

**Create every ad unit with "Lances de parceiros" (Partner bidding) unchecked.**
A unit created with it only serves third-party mediation, the box locks on
creation, and the first Android unit was made that way: the probable cause of
the HTTP 403 that production got for a month (code 3, zero requests in the
AdMob reports), while demo units worked. See the 16/12 entry in the spec.

A slot that draws its reserved frame and then vanishes is a request that came
back empty — by design. The demo and real builds differ only in the unit id,
so when demo shows and real does not, read the error code before touching
code: `debugPrint` prints in release, `adb logcat -s flutter Ads`.

## Telemetry: screens and actions, never data

Firebase Analytics counts which screens are opened and which actions succeed,
for the owner to read in the console. See `docs/specs/telemetria.md`.

- **Every page opens through `appRoute(AppScreen.x, …)`** (`services/
  appRoute.dart`). A route without a name would vanish from the reports with no
  warning, so a test rejects `MaterialPageRoute(` anywhere else. `/addIter` is
  the one named route, mapped by hand.
- **`ScreenTracker` is not the package's observer.** The first route holds the
  login, the four Home tabs and the three of Amigos; whoever is there calls
  `showBase`, and going back to the Home counts the tab, never `/`. Sheets and
  dialogs are not screens.
- **`UsageEvent` takes only enums**, and a test reads the source to keep it so.
  A constructor with a `String` or a number is the door for a value, a bairro
  or a name, which `site/privacidade.html` promises never leave. There is no
  `setUserId` either.
- **Event, parameter and screen names are contracts**, written out in
  `usageEvent_test.dart`: renaming one splits its history in the console.
- **Log after the write succeeds**, before the `mounted` check. Never `await`
  it; `Telemetry` swallows every failure.
- **Collection is off in the manifest and in `Info.plist`**; `Telemetry.start`
  turns it on after reading the "Dados de uso" switch (account menu). A choice
  that cannot be read means no collection. Only release builds collect, or
  `--dart-define=TELEMETRIA_DEBUG=true` for DebugView.
- **No advertising ID**: a manifest key on Android,
  `$FirebaseAnalyticsWithoutAdIdSupport` in the `Podfile`.
- `Telemetry.instance` is mute until `start`, so screen tests need nothing;
  `test/support/fakeUsageSink.dart` is for checking what a screen counts.

## Known incomplete work

Two files are intentionally empty placeholders: `lib/route.dart` and
`lib/services/saveIter.dart`.

- `test/widget_test.dart` pumps `MyApp`, which now needs an initialized Firebase, so it throws before it even reaches its (already wrong) counter assertions. Every other test passes.
- The package reader parses one label layout — address left of the QR, "Endereço:"
  anchor, stripe below the QR. A second layout, seen on C labels (QR on the left,
  no "Endereço:" line, CEP to the right of the QR), reads the QR and sometimes
  the letter but not the address; it needs a photo of that label before the
  parser can learn it. The anchor-less CEP path (leitor 2) does not care where
  the CEP sits, so it *should* read that layout's CEP when it is the only one in
  the aim frame — no fixture, test or photo proves it yet.
- Four city lists: Fortaleza 138 names (Ancuri back in it, plus the bairros the
  old list missed — José Bonifácio, Monte Castelo…), Caucaia 67, Maracanaú 40,
  Itaitinga 19. Duplicates are still mixed in (José Walter / Prefeito José
  Walter), and Castelão exists only as the alias "Boa Vista-Castelão" → Boa
  Vista. A name in more than one city carries the city after a hyphen
  (`Centro - Caucaia`) so the charts do not merge them. Fortaleza never takes
  the suffix, and nothing already stored is renamed, so the name that arrives
  later takes it: Maracanaú's "Boa Esperança" stays bare and Itaitinga's is
  "Boa Esperança - Itaitinga" (`bairros_test.dart` lists the exception).
  With a CEP read, its city decides which "Centro" it is; **without one, the
  reader still records Fortaleza's**. The reader can only return names
  `bairrosDaRegiao` holds. Routes saved before with just "Caucaia" or
  "Maracanaú" keep that name, which is not in the picker and cannot be
  unticked when editing.
- The OCR channel has run on Android (the S21, in October). The code on top
  and the CEP table ran there for the first time on 2026-12-14 — 7 reads, "1D=QR
  sim" on R labels only — which proves they work, not how well. Task 25 of
  `leitor-de-pacotes-2.md` (≥30 labels per phone at the CD, iPhone and S21) is
  the measurement. Revoking the camera permission in Settings kills the
  process on Android too, so `flutter run` loses the device; `flutter attach`
  picks it back up.
- At the system's maximum font (Android scale 2.0) most screens overflow. The
  one the log names is the status pill in `routeCard.dart:207`; Flutter prints
  only the first overflow in full, so the others are unattributed.
- The Amigos tab has all three sub-screens working (friends/invites/search,
  ranking, feed with posts, likes, comments, blocking and reporting). What is
  left there is **App Check plus a billing budget and alert** — the one item
  `docs/specs/amigos.md` marks as "do it before the app leaves your phone",
  because a globally writable collection on Blaze without App Check is a
  ten-line script making you pay. Also missing: automatic moderation (the
  report queue is read in the admin panel at `/admin`, but nothing notifies
  the owner when a report arrives) and the Function that would delete the
  likes/comments subcollections of a tombstoned post — that one is quota
  economy, not correctness.

`AddIter._saveRoute()` **is** wired and its guard is correct
(`if (!validate()) { notify; return; }`); the save button really writes to
Firestore. An earlier version of this file claimed otherwise — do not budget for
fixing a save path that works.
