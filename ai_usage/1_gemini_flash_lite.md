# Starting the project with a small AI model

This project starts with an empty structure consisting of a hello world backend using Nest.js and a todo template app using Drift in Flutter (https://github.com/simolus3/drift/tree/develop/examples/app). I did not use a Hello world setup for Flutter because I wanted AI to adhere to the Drift template.
The structure of this log is as follows:
- Level 2 headers always start a new sessions with the AI model.
- Bellow each header is a link to the commit that includes the code changes resulting from the prompt. Also, the title of the header is exactly the same wording as the commit.
- Each section has the following structure:
  1. My plan for the implementation (written in presence tense),
  2. My prompt and (if existing) subsequent conversation
  3. Ending with my summary and changes (written in past tense).


The first task is to set up a minimal server with the required endpoints for account creation and logging in to run the flutter app.
> Future note: I pivoted from this account system later on.


## Add SQLite with better-sqlite3 and Kysely and migrator
https://github.com/JodliDev/TimeSquirrel/commit/bb0a27621aec6823b073cede58ad2941b4dab30a




First step: Add an SQLite database (better-sqlite3 and Kysely for SQL query generation). For migration, I use SqlMorpheus. I expect the most issues with SqlMorpheus since it is a (/my) library that is pretty much unknown. It does however have sufficient documentation, so it should be easy to figure out.

```
The module "server" contains a simple implementation of a Node.js server that uses Nest.js.
Please add a SQLite database using better-sqlite3 for connection and Kysely for query building. 
For migration, use SqlMorpheus.
The initial table definition should contain a table "User" with the primary id field "userId", a "userName" and "password".
  ```

As expected, the AI failed with implementing SqlMorpheus. But instead of failing, it just ignored my prompt and implemented an alternative.
The results are soso. First, it had trouble adding Kysely because it is ESM-only while the project is set to CommonJS (in its defence, I later realised that this caused by my Node.js version being quite old - and that took me a while to figure out as well). I had to intervene because its proposed solution was to use a downgraded version of Kysely.
It took a lot of trial and error by the agent to get the basic code syntax right and the end result is quite appalling (code like ```eval(`import('kysely')`)```).


## Add a login endpoint to server
https://github.com/JodliDev/TimeSquirrel/commit/08fb4c6d67f4f2f0bc31fad7412bfefc7fc0b72a

Next step: Actually add some API endpoints!

```
The folder `server` contains a Nest.js server that uses a sqlite database. Please add an API endpoint `login` for logins in. The endpoint should accept a username and a password. If username or password are not provided or are faulty the endpoint should return an error message. Otherwise it should look up if the user exists in the database `User`, compare the password with the encrypted password in the database (using bcrypt) and return a response in JSON format.
  ```

### Restore `login.spec.ts`

```
You removed `login.spec.ts`. This does not make sense. Was that a mistake?
  ```

This went better. It took a few attempts creating tests that actually worked. Mainly because the imports were faulty. Interestingly, after successfully fixing the tests, it then proceeded to delete the test file. I asked it to put it back. It also added the new API endpoint into the main app.controller. But I am hoping that when the project has an actual structure the AI can adhere to, that it will follow that structure.


## Add a register endpoint to server
https://github.com/JodliDev/TimeSquirrel/commit/4129a5fa3e9e9336f2fb9463628a6442d03580a0

Now, I need an endpoint for registering.

```
The folder `server` contains a Nest.js server that uses a sqlite database. Please add an API endpoint `register` for creating a new user. The endpoint should accept a username and a password. The username should have at least 5 characters and use no special characters and the password should have at least 8 characters. If username or password are not provided or are faulty, the endpoint should return an error message. Otherwise, create a new entry in the `User` table of the database. The password needs to be encrypted (using bcrypt). When everything went well the API endpoint should return a success response. The responses of the endpoint should adhere to the interface `ServerResponse`. If needed, create a new sub interface that extends `ServerResponse`
  ```

I am still unhappy about the structural decision of adding the new endpoint to the LoginController and did some slight renaming restructuring afterwarts. But in its defence, the controller structure I created is also not very optimal.


## Add a Session table and incorporate it with the login API
https://github.com/JodliDev/TimeSquirrel/commit/94941257dfa0e392b0224d85d844d525d1ca83f1

I want to use sessions instead of login on every request.

```
The module `server` contains a Nest.js server that uses a sqlite database. It exposes a `login` endpoint that accepts username and password and returns success true or false.
Please add a new Table `Session` to the database implementation. `Session` should have the following fields: `sessionId`, `userId` (foreign key to the table `User`), `token` (a random string generated by `randomBytes()` from crypto), `expires` (a timestamp 6 months from the generation time) and `description` (a string).
Then, incorporate `Session` to the `login` API endpoint: The endpoint should accept an additional string field: `description`. On success, the endpoint should create a new entry in `Session` (saving the provided `description` and return the `token` in the response.
  ```

That worked exactly as intended and even adhered to my code formatting. No notes!


## Add a confirmSession endpoint to server
https://github.com/JodliDev/TimeSquirrel/commit/b990634b86f916c6396c2e164019d42a27eebdfa

My plan is for the flutter app to call this endpoint at the start to check the login status and get updates.

```
The module `server` contains a Nest.js server that uses a sqlite database. It exposes a `login` endpoint that accepts username and password and returns success true or false.
Please add a new endpoint `confirm_session`. The endpoint should accept a `token` and a `userId` and return an error if one is not provided. If there was no error it should return success true if an entry in the `Session` table with that `token` and `userId` exist, make sure the `expired` timestamp is still in the future. Otherwise, it should return success `false`
  ```

It went well again. Except the code quality was surprisingly bad (circumvent typing by using any and unnecessary if statements). It also named the endpoint `confirm_session` instead of `confirmSession`


## Implement authentication flow in client
https://github.com/JodliDev/TimeSquirrel/commit/18ac288cf4de21e9055d0ad54dd85bc14a5e4c33

```
The module client contains a simple flutter todo app.
Please change it so that the app can only be used when being logged in. Implement a register screen (which should be the only screen besides the login screen that is accessible without a login) that communicates with the register endpoint in the server module (see src/user.controller.ts ).
When a user is not logged in (which is checked via the confirmSession endpoint from src/user.controller.ts ), a login screen should be automatically opened that communicates with the login endpoint from src/user.controller.ts .
```

This was my first prompt into unknown territory. While I had extensive knowledge in TypeScript, I had not used Flutter or Dart before. As far as I can tell, everything looked good. It used SharedPreferences to save the login session locally instead of Drift SQL. But I think that was a good choice since SharedPreferences are better suited for this kind of data (no need for an almost empty table and the data is probably better protected since it is handled by the OS).
> Future notes: I ended up creating a Setting table for these kind of data. This way, all data is saved at the same place.

But I was experiencing a big downside of AI: I tried going through the code thoroughly but I because I did not know most of the concepts, I was not entirely following everything. And since I did not have the experience of "figuring it out by myself", "learning by doing" or "learning from mistakes" most stuff left my brain instantly. At this point, I did not think I would learn Dart from this project.


## Implement timeblock calendar
https://github.com/JodliDev/TimeSquirrel/commit/8552d18691e501a7ea2522d2f118efbf1d60b54f

Now the interesting part starts. I will implement a calendar view where the user can plan their days.

### Prompt
```
The module `client` contains a flutter app. Please add a new screen called `Calendar` that can be navigated to via drawer.

The `Calendar` screen should contain a week view of a calendar for which time block can be added to. Each timeblock has a starting time, an end time and a date. Optionally a time block can also be repeating (daily or weeky).
You need to implement the logic to add new timeblocks (which should be saved into a new table `Timeblocks` in the database using Drift), the logic to change and to delete  existing timeblocks.

Before you start implementing, I want you to find a library that can be used for the calendar view. The library should offer the capacity to drag and drop timeblocks. It also needs to be available for Linux, Windows, Android and iOS.
Before you start imlementing, check with me first if I concur with your library of choice.
```

<details>
  <summary>Confirmation</summary>

I evaluated Flutter calendar packages meeting all your requirements (week view, drag-and-drop support for time blocks / rescheduling, and full compatibility across Linux, Windows, Android, and iOS).
Recommended Library: kalender (^0.27.0)
- Key Features:
	- Built-in drag-and-drop rescheduling and edge-resizing for calendar events.
	- Multi-day / Week view with customizable time slots, snapping, and layout.
	- Pure Flutter/Dart widget architecture with full platform support for Linux, Windows, Android, iOS, macOS, and Web.
	- Permissive MIT License (no commercial licensing constraints).
	- Clean Material 3 design and easy integration with custom event data models and Riverpod state management.

(Alternative: 'syncfusion_flutter_calendar', which also supports drag-and-drop and week views across all platforms, but requires a commercial or free community license).
Do you concur with using kalender for the calendar view implementation?
</details>

```
Please use `TableCalendar` (https://pub.dev/packages/table_calendar) for the calendar view implementation.
```

### Replace `calendar_view` with `kalender`
https://github.com/JodliDev/TimeSquirrel/commit/fd5b8dd44ed6b6f632d748166e2f22fa59340b86

```
In the client `module` which contains a Flutter app, I want you to refactor `client/lib/screens/calendar/calendar_screen.dart`: Remove `TableCalendar` from the projects and instead use `kalender`. Therefore reimplement the week view in `calendar_screen`. Moving or changing the length of a timeblock should work via longpress and then drag and drop. Add an option to toggle between day view (which uses a `PageView` where the user can change between days using swipe gestures), and week view.
You will also need to implement lazy recurrence. 
  ```

This failed. It did not start out too well: The calendar packages it offered as options were `Kalendar` or `syncfusion_flutter_calendar`. At the time. I did not understand why it only mentioned these two, since there are tons of different options that are better known and not paid. And since it gave no reasoning for the limited options, I assumed it made a mistake (I only realised later on, that the reason for the limited option is that recurrence seems to be a rare feature in Flutter calendars). I messed up my research and told it to use `TableCalendar` which does not have most of the features I needed. But instead of flagging this, the model went ahead, rebuilt most features from scratch and only used the library for something I did not want - just to adhere to my prompt.
In my second attempt, when I asked it to redo the calendar, it failed to add resizing. The resulting implementation was quite bad and buggy (e.g., it used an outdated version of `Kalendar`, its recurrence implementation had added complexity by having unused checks and variables, and it did not provide any option to switch dates) so I decided to just do it myself. It did save me some time being able to go from its initial implementation. But fighting it, checking and researching, it probably took as long as me just doing it myself from scratch - and I also learned less from it.


## Remove drift template code
https://github.com/JodliDev/TimeSquirrel/commit/43b848756f127cde6ebb2dd82e72fe21d7bf329e

It is time to get rid of the initial template code. This includes the table definitions, screens and business logic.

```
The module `client` contains a flutter app. Currently, it holds a ToDo portion in the home screen and a calendar screen. Please remove the ToDo portion fully from the app. This includes all ToDo related sub screens, database tables (dont forget to implement proper migration) and entries in the drawer.
When you are done, the home screen should just be a blank screen and the drawer should only have a second entry to the calendar screen (and the login / logout screen and authentication logic should also still exist - with their respective entries in the drawer)
```

At the beginning the AI struggled a lot. It hit the token spending limit twice because it hat a lot of problems properly talking to the database. But in the end, it seemed to have done a good job. It added a test to assure that no todo entries were found in the drawer. I removed these tests since they are nonsensical.


## Add localisation
https://github.com/JodliDev/TimeSquirrel/commit/bc4aab6ae2c44ec805c8093db03bf086825b37ac

So far, everything is using hardcoded strings. So I want to add localisations to the Flutter app. The server would just use translation keys (e.g. for error messages) which the client can then translate.

```
This proiject contains a module `server` which contains a NodeJs server backend and a module `client` which contains a flutter app that sends requests to the backend.

The project has no localisation yet. I want you to find a localisation integration for flutter. The flutter app should always be translated depending on the system setting with English being the default and fallback language (for now there should only be English. I will add other languages in the future).

For the server: At the moment, the error messages from the server (see `server/src/ServerResponse.ts`) include the whole server message. I want you to change the implementation so that the server only responds with the string key in the local flutter translation. In the flutter module, introduce a method that parses (jsonDecode) a response body, checks if `success` in the resulting object is true and returns the object. Otherwise it should throw an exception that includes the translated `message` key. Adapt the existing API methods in flutter accordingly.

Before you start implementing, I want you to tell me first what you plan to use for the localisation integration  
```

<details>
  <summary>Confirmation</summary>

#### Proposed Localization Integration for Flutter

For the Flutter localization integration, I plan to use Flutter's official, recommended localization system: **`flutter_localizations`** alongside **`intl`** and **ARB (Application Resource Bundle)** files.

#### Key Components & Architecture

1. Dependencies & Configuration (`pubspec.yaml` & `l10n.yaml`)
- **`flutter_localizations`** (from Flutter SDK) and **`intl`** (already present in dependencies).
- Enable code generation by adding `generate: true` under the `flutter:` section in `pubspec.yaml`.
- Add an `l10n.yaml` file in the root of the `client` module configuring:
- `arb-dir: lib/l10n`
- `template-arb-file: app_en.arb`
- `output-localization-file: app_localizations.dart`
- `untranslated-messages-file: untranslated_messages.json` (optional)

2. ARB Translation Files (`lib/l10n/`)
- Start with **`app_en.arb`** containing all UI strings and server error message translation keys (e.g., `errorInvalidCredentials`, `errorUsernameMinLength`, etc.).
- When adding new languages in the future (e.g., `app_de.arb`, `app_es.arb`), Flutter's build tool automatically generates typed accessors for all languages.

3. Locale Resolution & Fallback (`MaterialApp.router`)
	- In `MyApp` (`client/lib/main.dart`):
- Configure `localizationsDelegates: AppLocalizations.localizationsDelegates`.
- Configure `supportedLocales: AppLocalizations.supportedLocales`.
- Configure `localeResolutionCallback` (or rely on Flutter's default resolution) to match the device's system setting, falling back to English (`Locale('en')`) if unsupported.

4. Server Error Key Resolution in Flutter
- The server will return error keys instead of full English sentences (e.g., `INVALID_CREDENTIALS`, `USERNAME_PASSWORD_REQUIRED`, etc.).
- A dedicated response parser helper function in the client will:
- Decode the JSON response body.
- Verify that `success == true`.
- If `success == false`, map the error key to the corresponding localized string (via `AppLocalizations`) and throw an exception with the translated message.

---

Please let me know if you would like any adjustments to this approach or if you are ready for me to proceed with the implementation!
</details>


```
Looks good except for (4): Dont use custom keys that you later manually map the with the corresponding localized string. Instead, use `l10n_mapper_generator`  
```


### Replace hardcoded strings with localization
https://github.com/JodliDev/TimeSquirrel/commit/229d81efea814b55bba7aed2aa19883002d95fb6

```
Please also replace all strings in the flutter client with its localized versions
```

The original plan of the model was to implement a switch statement for server message codes. While this would make sense at the current scope of the project, it is a bad long term solution. So I asked it to use a library that automates the switch statement instead. It also forgot to replace the strings in the flutter app.
On a personal note: Because it had to replace a couple of `const` Views - which I thought was a mistake, it forced my to look into it more closely (when I tried to "correct" the code afterwards and got an error in the IDE. So I did learn something!


## Add projects
https://github.com/JodliDev/TimeSquirrel/commit/57c063a9449d6905dc34f08c4abfa2369b904395

We want timeblocks and recordings to be bundled into projects. We will also ensure that the components for adding projects can be reused, since I am expecting for this code to be reused a lot.

```
Please add a new screen, "Projects" to the Flutter app, (located in the `client` module): The screen should hold a list of existing projects and a button to add new projects. A project should have a name and a color and is stored in the table `Project`, which you need to add as well. Each entry in the `Timeblock` table should have a 1:n foreign key constraint on a new column `projectId`.

Additionally the `timeblock_dialog` screen needs to be adapted: Instead of the title TextFormField at the top, it should have a dropdown from which an existing job can be selected. The dropdown should also have the option to add a new project. The color and name of a timeblock should be taken from the selected project.
At the bottom of the timeblock dialog there should be an "additional options" button that shows additional options to override the color and title of the timeblock with a custom entry.

When implementing these changes I want you to make sure that components are reused where appropriate (and can be reused in the future in other parts of the app as well). For example, the dialog for adding a new project should be used in the Projects view as well as in the `timeblock_dialog`.
Also, you will have color selection in the timeblock dialog and in the project dialog. Instead of implementing two seperate color selections, create a reusable component that is used by both. 
```

For some reason, the AI kept removing useful code comments. It also did not really follow my instruction to reuse components when appropriate. And for some reason it removed an if statement that had nothing to do with any changes but was also necessary.
For me personally it is a good thing because it forces me to still engage with the code and learning more about Flutter in the process.


## Add recordings

Next step: Add an option to add time recordings.

### Add recordings to home
	https://github.com/JodliDev/TimeSquirrel/commit/4a0cd45bfee1f8cb07655cf0f54736e42d5c2ffc

```
In the flutter app (in the `client` module), adapt the `home` page:
On the right side of the vertical timeline, add a medium / big sized play button right below the current time indicator line.
To the right of this play button, there should be the DropdownButtonFormFiled for selecting a project which is used in `lib/widgets/timeblock_dialog.dart:312`. To reduce code, I want you to export the DropdowmButtonFormField from `timeblock_dialog` into its own widget which should then be used both in `timeblock_dialog` and in `home_screen`.
Said DropdowmButtonFormField to the right of the play button, should either be empty or, when there is a timeblock entry set for the current time (and day) it should have the project of that timeblock pre selected.
Bellow the DropdowmButtonFormField there should be an empty `description` text field. 
When the play button is pressed, a new entry in the table `Recording` should be created. The table `Recording` needs to be created by you. The new entry in `Recording` should consist of `projectId`, `description`, `date` (the current date) and `startTime` (the current time) and `endTime` (null for now).
When there is an entry in `Recording` for the current date, for which `endTime` is null (and where the `startTime` is smaller then the current time), the play button should be displayed as a pause button. When this pause button is pressed, the current entry in `Recording` (the just mentioned entry for which `endTime` is null) should be updated so that `endTime` is set to the current time and not null anymore.
Lastly, I want you to display all the entries of `Recording` for the current day on the right side of the vertical timeline (at the correct time - exactly as it is done to the left side with the `Timeblock` entries). Please make sure that the play button can never be covered by these entries (i.e. use a `Stack` widget). The entry for the currently active recording (as mentioned earlier) should be highlighted by a thick border and instead of start and end times, it should display its duration (since `startTime`) in a big font that updates every second. 
```

### Improve the recording view on the home screen
	https://github.com/JodliDev/TimeSquirrel/commit/50830d9dfe3e2a460adb9b15f0a8160bd6b904a9

```
Please do the following changes in `lib/screens/home_screen.dart`:
- Move the play button horizontally to the middle of the screen (floating over the timeline).
- Also move the current time of the current time indictator to the middle (replacing the indicator node). It should have the same height and font size as the time indicators on the timeline (but it should still be bolded). Also add a white border to it (it should have the same border and box shadow as the indicator node).
- Increase the size of the play button. It should have the same height as the project picker and the description text box together.
- The description text box should also be on the right of the play button below the project picker.
- Add a top margin to recording controls to that there is a little space between the current time indicator line and the recording controls (the margin should be about ~50px. You decide the actual margin, see the last point in this list about making sure that the duration of an active HomeRecording card is not hidden).
- Add a white partly transparent background to the recording controls to improve its readability. Also round the corners (and maybe add a border?) and make it look nice.
- The project picker and the description text box should be hidden when there is a current recording (and the play button is in pause mode).
- Make sure that `projectId` in `Recordings` is not nullable. That means, when the play button is pressed when no project was provided through the project picker, the project picker should flash red and no action should be taken. You can also remove the default "Recording" label and color in when `projectId` is null in `Recording`. In the database migrations, you can just delete entries from `Recording` that have no project id.
- The displayed duration in an active recording should be displayed on the bottom of the HomeRecordingCard.
- Also make sure that a new (active) HomeRecordingCard has enough height so that the duration is not hidden (and also is not hidden by the recording controls) 
```

This went well with some hefty surprises. On the one hand I was positively surprised that it managed to implement almost all my more complex requirements. I gave it another prompt because I was not entirely happy with how it turned out (mostly because the things I asked it to do turned out to be suboptimal). But at the same time, it failed with the easier stuff and had some quite concerning hiccups:

During the first prompt:
- At some point, while being in the middle of the implementation for the database changes, it suddenly wanted to run `rm -rf client/lib` (the root folder of the client) without reasoning or context. When investigating afterwards, it turns out that the AI was in the folder `client` when running the command. So it actually wanted to delete the files in `client/client/lib` which it had created for some reason. Still, this is scary. And the AI behaviour makes zero sense to me.
- It decided to make the projectId field nullable. Which is a nonsensical design choice. When asked to change it to not nullable, it only changed the UI logic, but the field in the database stayed nullable making the solutions in the UI quite clunky.

During the follow-up prompt:
- Unfortunately my IDE crashed while the AI was still working on my follow-up prompt (though it was basically finished). I decided to redo the prompt. So I shelved all the changes and sent the same prompt starting with `I am making you redo this prompt again:`. It worked for a while, using up a lot of tokens and in the end, it changed nothing. When investigating I realised that it just did one-line-changes in `calendar_screen.dart` (which it should not have to touch at all), ran tests, realised that the changes broke something and then removed its changes again - multiple times. It also removed some changes I had done, for no reason at all. I think the problem was that I did not start a new session, and it thought its original changes were still there (I though telling it to "redo the prompt again" would be enough information). I ended up unshelving the original changing since the looked done anyway.
- I asked it to depend on the height of an active recording entry depending on the margin of the recording controls and figure out the exact numbers itself. That went about as bad as I expected. It just gave the recording controls a margin of 50 and increased the height of active recording entry by way too much.


## Time to take over for a second
At this point I need to take over a bit. I feel that the code is starting to degrade and the output quality of the AI feels a lot worse. I noticed that it started to use three different approaches to talk to the database, there are tons of redundant checks, data is sorted multiple times and there is identical code all over the place.
I also feel it is time to change my approach a bit. I am now introducing an `AGENT.md` where I tell the AI where to find my Flutter binaries (since it allways struggles with that) and also instruct it to generalise and reuse code whenever possible. Let's see if that improves things.
For the project itself, I want to remove the dependency on the server and replace it with a sync approach. Instead of forcing a login, the user can optionally add a server connection to sync all data.


## Add lastChange and syncId columns with triggers
https://github.com/JodliDev/TimeSquirrel/commit/85eca4e144740c97c32ef858f56000d45ac6fbf6

Now I want to focus on data sync between the client and the server. First, we will ensure the client prepares data so other clients can handle it (to deal with sync conflicts).

```
In the flutter app in the `client` module, add the following columns to all tables (`Project`, `Timeblock`, `Recording`). You can find the table definitions in `client/lib/database/tables.dart`.

- `lastChange`: A timestamp that is set to the last time the entry was changed (implement the BEFORE UPDATE via SQL TRIGGER)
- `syncId`:  When an entry gets created, the entry should serialized into JSON and a hash should be calculated from that JSON string (it should not be updated when the entry changes). 
```

It took a long time, burning through a lot of tokens resulting in mediocre code. It introduced a new `prepareForUpdate()` method hook that made sure `id`, `last_change` and `sync_id` can never be overwritten. I guess it misunderstood my instruction to not automatically update `syncId` when entries are changed. It also introduced a whole syncHelper that serializes dynamic values instead of just using the already existing `toString()` method from Dart. So my clean-up was mostly just deleting a lot of unnecessary code.

## Remove the login redirect

The current login redirect is quite annoying when testing. I am also realising that there is no point to force a login and I can make most of the app work offline anyway.

### Remove the login redirect and add a server sync
https://github.com/JodliDev/TimeSquirrel/commit/f6a7577dbc7e7f7f7a842ca3c62bf86c2add8401

```
In the flutter project in the `client` module I want you to change the authentication and redirect:

- Remove the redirect to the login page (the redirect is defined in `client/lib/main.dart` )
- Add a settings screen where a server url can be defined and server sync can be enabled.
- From the setting page, the `login` and `register` screens can be opened (remove these screens from the drawer)
- Add a `SyncState` with three columns: `lastSync` , `url` and `enabled`.
- Add a sync service that, for each entry in SyncState where `enabled` is true:
- Gets all entries from all tables where `lastChange` is later that `lastSync` .
- Uses `toJson()` to serialize each entry and sends a request with a list of these entries for each table to `/api/sync` .
- For a response, it expects a JSON with the structure defined in `server/src/ServerResponse.ts` except, add an optional field `data` (type `any` ) to that structure.
- If the response also contains a `data` field, it should have the type `Map<String, Map<String, dynamic>>` and is a map of entries for each table in the database
- For each entry, check if its `syncId` already exists in the local database. If not, create that entry. If yes, check if the `lastChange` from the local database is smaller than from the sync server. If yes, update the entry, otherwise dismiss the entry.
- When server sync is enabled, the app should start a syncing everytime it is opened. And everytime an entry is added or changed in the database, a sync should be scheduled for the next minute (if not already scheduled). Also add a button in the settings screen that instantly starts the sync
```

### Move database logic to DAO files
https://github.com/JodliDev/TimeSquirrel/commit/0d076c68028e3d9e6eae20678f5122518ca55302

```
Do not directly interact with the database in `client/lib/services/sync_service.dart` but instead use the methods (or add new ones) in the DAO files (e.g., `client/lib/database/project/project_dao.dart`, `client/lib/database/recording/recording_dao.dart` or `client/lib/database/timeblock/timeblock_dao.dart`). Also, create a new DAO file for syncStates in `client/lib/database` adhering to the existing structure.
```

I was not impressed with the outcome. It completely ignored the existing structure and instead of creating a DAO file for the new table, it ran database calls in the service directly. Even for calls to existing tables (ignoring the existing method in the DAO file).
It also added tons of redundant code that would be hard to manage in the future:
- Instead of using `toCompanion()` provided by Drift, it manually defined all fields when saving a database object (for each table!)
- I learned from before and explicitly instructed the AI to use the existing `toJson()` method. Which it adhered to... And then bypassed it by building its custom serializer for `toJson()` to use.
- The level of abstraction was quite bad. It repeated the same code for each table instead of using a mixin.
- The SyncService was a mess. Tons of repeated safety checks that needed additional database calls. And tons of repeated code for each table instead of using loops. Which also would become a lot of work when new tables are added. I reduced the file from 350 lines to 175.

## Change credential handling

I am removing the AuthService and replace it with the SyncService and are changing my approach with server handling. When logging in to a sync server, the login token will be saved with the sync server data and transmitted every sync. I will first finish the behaviour in the client and then add a sync endpoint to the server.

### Replace AuthService with SyncService for server login
https://github.com/JodliDev/TimeSquirrel/commit/05462756ff85f56b1715bc345105fb4f4fc38c2f


```
In the `client/` folder you find a flutter app. In `client/lib/screens/settings_screen.dart` remove the Login and Register button and place the Login button to the right of the server URL text field. The Login button should only be clickable when a server URL is entered. When the Login button is clicked, the login screen should appear.
Rework the login screen:
- Remove the link to the Register screen.
- The `login()` method in `client/lib/screens/login_screen.dart` should not use the auth_provider (the login screen does not need the auth_provider at all anymore) but instead call a new method of the `SyncService` (via the `syncServiceProvider`, see `client/lib/providers/sync_service_provider.dart`) `login()`. The `login()` of `SyncService` should call `/login` of the provided server URL (use the `WebService` that is available in the `SyncService`). If the login was successful, it should expect the fields `userId` (int) and `token` (String) as a response. It should then create the primary syncState (see `savePrimarySyncState()` in `client/lib/database/sync_state/sync_state_dao.dart`) with the serverUrl and the token (`enabled` should be true).
Also, add the nullable columns `userId` and `token` to the table `SyncState`.
```

### Clear credentials if server returns errorNoPermission during sync
https://github.com/JodliDev/TimeSquirrel/commit/dcd0abc0d9e854fb99201d8b96d00f032ebb0f42

```
In `_syncSingleServer()` in the SyncService, if the WebService (line 172 in `client/lib/services/sync_service.dart`) throws the error message `errorNoPermission`, the fields `token` and `userId` in the SyncState should be set to null in the database.
```

### Add visual confirmation to Login button
https://github.com/JodliDev/TimeSquirrel/commit/b9cd9d27546e495eb692ec462bdcf0c0bab15c3c

```
In the settings_screen, the `enabled` checkbox should not be clickable when `userId` or `token` are null. The Login button should have a small checkmark icon next to it when `userId` and `token` are both not null.
```

### Include token and userId in sync request
https://github.com/JodliDev/TimeSquirrel/commit/a55f6e1f97cef4eb1906495684289083eafd52dc

```
In `_syncSingleServer` in `client/lib/services/sync_service.dart` change the structure of the payload. It should be a map with three fields:
- `userId` (from SyncState)
- `token` (from SyncState)
- `updates` (the current payload which is the map of table entries).

Also fix the tests accordingly.
```

The AI did what it was supposed to. Except, it insisted on changing the behaviour of the WebService even though that was out of scope of the prompt. After the second time I realised that the login endpoint had the wrong structure.

## Add sync endpoint to server
https://github.com/JodliDev/TimeSquirrel/commit/18756fdad5336f36a364d3d877db546be77c76a9

Now I am actually syncing data from and to the server.

```
In `/server/`, first add a new table called `SyncEntry`. It should have the following columns: `syncId` (String), `userId` (foreignKey to `User`), `tableName` (String), `lastSync` (timestamp), `lastChange` (timestamp), `payload` (String).
Then, add a new endpoint `api/sync`:
It should expect the following structure in the request body: `{userId: int, token: String, lastSync: number, updates: Map<String, List<SyncPayload>}`. `SyncPayload` is an interface with the following structure: `{syncId: String, lastChange: number}`.
The response of the endpoint must adhere to the structure of `ServerResponse`.
It should first check if `token` and `userId` are valid (via `Session` table). If not, it should return the error message `errorNoPermission`. If yes, it should iterate through all `SyncPayload`s from `updates` and for each do: 
- Check if an entry with the same `syncId` already exists in `SyncEntry`. If yes, check if `lastChange` of the entry from `SyncEntry` is older than `lastChange` from the new `SyncPayload` entry. If yes, update the entry in `SyncEntry`. If the entry does not exist in `SyncEntry`, create a new one. The `payload` should be the JSON of the `SyncPayload` entry.
As a response, the endpoint should provide a list of the `payload` of all `SyncEntry` entries where `lastSync` is newer then the provided `lastSync` from the endpoint.
```

The code quality was not the best again. It added redundant check that were hard to read and unnecessary. But most of the things I had to change was stuff I had not anticipated, forgot or only realised afterwards.

## Add deletions to client sync

### Add Delete table and log deletions of syncable entries
https://github.com/JodliDev/TimeSquirrel/commit/606918a08ef5575b24fa982db7b52d760d31ee03

The bane of each syncing logic: How to deal with deleted data? Log it in its dedicated table.

```
In the flutter app in `/client/ ` add a new table `Deletion` (implementing `AutoIncrementingPrimaryKey`) with the following columns: `table`, `syncIdHash`, `deleteDate`. Add a new method to `SyncableDao` called `deleteEntry()` which should delete an entry but then also insert the `syncIdHash` and current `deleteDate` to `Deletion`. Replace all methods that delete entries from tables that implement `SyncableDao` to use the new `deleteEntry()` method.
```

### Include deletions in sync and delete them afterward
https://github.com/JodliDev/TimeSquirrel/commit/b04afcecfc342a9f22db71d2840cda6ab47f347c

```
In `client/lib/services/sync_service.dart` when syncing to a server, all entries from the `Deletion` table that have a `deleteDate` greater than `lastSync` (see `SyncState`) should be sent in the payload as `deletions` and should then be deleted when the sync was successful.
```

### Move database logic regarding `Deletion` table to deletion_dao.dart
https://github.com/JodliDev/TimeSquirrel/commit/e5a1058d49a19f155006162f044696909a404dce

```
Create a deletion_dao file for the `Deletion` table in `client/lib/database` and move the database logic to it (see `client/lib/services/sync_service.dart` line 172 and line 196).
```

Splitting assignment into multiple prompts seems to work quite well. Although it still did not think to create a new DAO file and implemented database logic in the service directly. But when specifically told, it moved everything as instructed (even some code that I had missed and did not list in my prompt),

## Add deletions to server sync
https://github.com/JodliDev/TimeSquirrel/commit/269eae747a7ae2b3c6614a220a56a50e4e96a9a1

Now I want to replicate the Delete structure on the server.

```
In `/server/` add a new table `Deletion` with the columns `deletionId`, `userId` (foreign key to User), `syncIdHash`, `table`, `deleteDate` and `syncDate`.
Then, add the column `lastSync` to the `Session` table. `lastSync` should be a timestamp which is updated whenever a successful sync is finished in `server/src/sync.service.ts`.
Also, adapt the `sync()` method in `server/src/sync.service.ts`:
- Add a `deletions` (type `DeletionEntry[]`) field to `SyncRequest`. `DeletionEntry` is an interface with the structure `{syncIdHash: string, table: string, deleteDate: number}`.
- In `sync()` before the updatedEntries are loaded, load the deletions from `Deletion` where `syncDate` is greater than lastSync provided by the method.
- Then, iterate over the `deletions` in the `SyncRequest`. For each entry, if an entry with the same `table` and `syncHashId` exists in the `SyncEntry` table, delete it. Check if an entry with the same `table` and `syncHashId` already exists for this user in `Deletions`. If no, then create it.
- Then iterate over the deletions loaded before from `Deletion`. For each entry, check if there are entries in Session where `lastSync` is older than `syncDate` from `Deletion`. If no, then delete the entry from `Deletion`.
- The returned payload in `sync()` should contain the updatedEntries (use the key `updates`) and the loaded deletions (use the key `deletions`) in a Map.
- In `sync()`, move the iteration of the updates and the iteration of the deletions into its own private method to make `sync()` more readable.
  ```

For some reason the AI tinkered with the migration library SqlMorpheus by adding SQL escaping and adding a preMigration SQL query for creating the new Deletion table. None of these changes were necessary and probably broke a bunch of stuff.

## Ensure that timeblocks do not span over multiple days
https://github.com/JodliDev/TimeSquirrel/commit/90ca1f440479891236f763ee46a39a563b6d33ad

Everything becomes a lot easier when I can just expect that each timeblock only starts and ends on the same day.

```
In the flutter app in `/client/` ensure that start and end of timeblocks cannot span over midnight.
```

## Add day exceptions for recurring timeblocks

Next, I need to add a way to add exceptions for recurring timeblocks. I expect that to be  a very important feature.
> Future note: I was hoping that my implementation would translate well to CalDAV, but I had not really checked for it. I almost got it right. `overridenDeletion` will have to be removed in the future to make it easier on CalDAV.

### Implement day overrides for timeblocks
https://github.com/JodliDev/TimeSquirrel/commit/b08f4d4fbb17d234bb26a0e44064d9c57f18fa9c

```
In the flutter app in `/client` add two new columns to the `Timeblock` table: `overrideFor` which is a nullable foreign key to another `Timeblock` entry and `overrideDeletion` which is a boolean and false per default.
Then, in the timeblock_dialog (`client/lib/widgets/timeblock_dialog.dart`) if an `initialBlock` is provided and its `recurrence` is not `recurrenceNone`, the dialog should first ask if all occurrences should be edited or only the one for this specific day. If the day is selected, the following should happen:
- In the dialog it should be clearly stated that it will add an exception for this day
- The `recurrence` option should not be available in this mode.
- When saving, it should create a new entry in `Timeblock` with `recurrence` being set to `recurrenceNone` and `overrideFor` being set to the id of the provided `initialBlock`.
- When deleted, it should create a new entry in `Timeblock` with `recurrence` being set to `recurrenceNone` and `overrideFor` being set to the id of the provided `initialBlock` and `overrideDeletion` being set to true.
```

### Display overrides correctly in calendar
https://github.com/JodliDev/TimeSquirrel/commit/c02264d9891642867847bcd2d6214e3be9aed2b5

```
In `client/lib/screens/calendar/timeblock_calendar_event.dart` and `client/lib/screens/home_screen.dart` ensure that recurring timeblock events for which another timeblock entry who's `overrideFor` value is the same as the `syncIdHash` value of the recurring timeblock, are not repeated on the date of the overriding timeblock. If the `overrideDeletion` value is true on the overriding timeblock, no timeblock should be displayed instead of the recurring timeblock.
```

This prompt was an interesting experiment because it does not need many changes but needs to be well-thought-out. So I decided to implement the solution myself first, stash my changes and then see how different it would be compared to the AI.
And I have to say, I was not impressed. So I went with my implementation instead. Generally, it had the same approach but the implementation was quite sloppy: It duplicated code but at the same time, created an abstracted method that will only ever be used once. It also had a ton of unnecessary checks that are done in the database already.
While the AI implementation was implemented marginally faster, the code quality was a lot worse. So in the long run, I would have been faster to just implement it myself without AI.


# Switch to a bigger AI model
At this point I was curious about my experience with a bigger AI model. So I continued this experiment with the go to software development model at the time: Claude Opus 5.5.

[Continue reading](./2_claude_opus.md)