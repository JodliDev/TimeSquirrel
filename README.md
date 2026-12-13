<div align="center">

<img src="server/src/homepage/squirrel-icon.svg" alt="TimeSquirrel logo" width="128" height="128">

# TimeSquirrel

**Plan your time. Track what really happens.**

[![License: AGPL v3](https://img.shields.io/badge/license-AGPL--3.0-blue)](https://www.gnu.org/licenses/agpl-3.0.html)
[![Docker image](https://img.shields.io/badge/docker-jodlidev%2Ftimesquirrel-2496ED?logo=docker&logoColor=white)](https://hub.docker.com/r/jodlidev/timesquirrel)

![Android](https://img.shields.io/badge/Android-3DDC84?logo=android&logoColor=white)
![iOS](https://img.shields.io/badge/iOS-000000?logo=apple&logoColor=white)
![macOS](https://img.shields.io/badge/macOS-000000?logo=apple&logoColor=white)
![Windows](https://img.shields.io/badge/Windows-0078D4?logo=windows&logoColor=white)
![Linux](https://img.shields.io/badge/Linux-FCC624?logo=linux&logoColor=black)
![Web](https://img.shields.io/badge/Web-4285F4?logo=googlechrome&logoColor=white)

</div>

TimeSquirrel shows your daily plan and what you actually did side by side. Block out your week in a calendar, record your time with one tap, and see where your day drifted from the plan.

It is open source, offline first, and its sync server can be self-hosted easily. Its app runs on Android, iOS, macOS, Windows, Linux and in the web browser.

> [!NOTE]
> The origins of this project were an experiment in AI-assisted development. [Read about it](./ai_usage/about_the_project.md).

<details>
  <summary>Screenshots</summary>

<p align="center">
  <img src="fastlane/metadata/android/en-US/images/tenInchScreenshots/01_calendar_recordings.png" alt="Week view of the calendar with the recordings in front of the planned timeblocks" width="600"/>
</p>

<p align="center">
  <img src="fastlane/metadata/android/en-US/images/tenInchScreenshots/02_plan_vs_actual.png" alt="Plan vs. actual statistics of a month: planned and tracked time per project and over time, and where the planned time went" width="600"/>
</p>

<p align="center">
  <img src="fastlane/metadata/android/en-US/images/tenInchScreenshots/03_project_detail.png" alt="Project details with tasks" width="600"/>
</p>

<p align="center">
  <img src="fastlane/metadata/android/en-US/images/tenInchScreenshots/04_timesheets.png" alt="Timesheet of a week with tracked hours, earnings and effective rate" width="600"/>
</p>

<p align="center">
<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/01_home.png" alt="Home screen: today's plan next to the running recording, with the tasks of its project" width="200"/>
<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/02_day_calendar.png" alt="Day view of the calendar on a phone" width="200"/>
<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/03_project_detail.png" alt="Project details with tasks" width="200"/>
</p>

<p align="center">
<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/04_statistics_heatmap.png" alt="Statistics of a month with the tracked time per day and the activity heatmap" width="200"/>
<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/05_timesheets.png" alt="Timesheet with tracked hours and earnings" width="200"/>
<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/06_team_flow.png" alt="Team statistics: who works on what" width="200"/>
</p>
</details>


## Features

<table>
<tr>
<td width="50%" valign="top">

### 📅 Plan your days
Lay out your days in a calendar. Drag and resize blocks. Have blocks recurring or only appear once.

</td>
<td width="50%" valign="top">

### ⏱️ Record with one tap
Show the day as a timeline. The current project is always highlighted. You just need to press play.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### 💶 Record your income
Give each project an hourly rate or a payment per task and track what you earned.

</td>
<td width="50%" valign="top">

### 🪟 Always in sight
A persistent notification or floating window shows the current project and the running time.

</td>
</tr>
<tr>
<td valign="top">

### 📊 Statistics & charts
See your plan adherence and how much time you spent on each project.

</td>
<td valign="top">

### 🧾 Timesheets
Hours, earnings and every single entry per day, week or month – rounded the way you bill. Export them as CSV or PDF.

</td>
</tr>
<tr>
<td valign="top">

### 📋 Tasks that keep up with you
Every project has its own task list – right where you record your time. Plan when a task starts, when it is due and get reminded at the right moment.

</td>
<td valign="top">

### 👥 Better together
Create a team and share projects with others. Plan together, finish tasks together and see how your team spends its time.


</td>
</tr>
<tr>
<td valign="top">

### 🗓️ Sync with your calendar
Two-way sync of timeblocks and tasks with any CalDAV calendar app.

</td>
<td valign="top">

### 👤 Anonymity-first
No forced account, no mandatory email, no tracking.


</td>
</tr>
<tr>
<td valign="top">

### 📴 Offline first
TimeSquirrel functions completely offline.
Syncing is optional and only needed to keep multiple devices in sync.

</td>
<td valign="top">

### 💳 Motivated by usefulness, not paywalls
TimeSquirrel is developed as a passion project. Therefore, almost everything is free.
If you find it useful, please consider buying a subscription.

</td>
</tr>
</table>


## Self-hosting the sync server

The easiest way is the prebuilt Docker image [`jodlidev/timesquirrel`](https://hub.docker.com/r/jodlidev/timesquirrel). Use the docker-compose file provided in the repository:

```sh
wget https://raw.githubusercontent.com/JodliDev/TimeSquirrel/refs/heads/main/server/docker-compose.yml
docker compose up -d
```

The server serves the homepage at `/`, the web app at `/app`, the sync API, and CalDAV at `/caldav`.

## Environment variables

All settings are optional:

| Variable | Description |
|---|---|
| `PORT` | Port to listen on (default `20919`) |
| `DISABLE_REGISTRATIONS` | Disable the creation of new accounts |
| `SMTP_HOST` | Used to send sync connect codes over email. If unset, connect codes are printed to the server log |
| `SMTP_PORT` | SMTP port (default `587`) |
| `SMTP_USER` / `SMTP_PASSWORD` | SMTP credentials |
| `SMTP_FROM` | Sender address (defaults to `SMTP_USER`) |
| `USE_SQLITE_WAL` | Set to `true` to turn on SQLite WAL mode for better concurrent performance |
| `TRUST_PROXY` | Set this when the server runs behind a reverse proxy, so IP throttling uses the IP of the client instead of the proxy. See [Express behind proxies](https://expressjs.com/en/guide/behind-proxies.html). |

## Anonymity & autonomy
The client and the (self-hosted) server are meant to act completely autonomous and anonymous. But there are some exceptions I could not get around:
- Pro status check: The client needs to check if a user has an active Pro subscription. It does so via RevenueCat. However:
  - Calls only go to RevenueCat's servers, not to the TimeSquirrel server.
  - No personal data is sent at any point (the app user ID does include the server's domain name but it is hashed beforehand).
  - Calls are only made when necessary: When the user makes a purchase or using the restore function or a subscription has run out. I practice that means: A monthly subscription leads to monthly calls to RevenueCat, a yearly subscription leads to yearly calls. A lifetime subscription disables calls to RevenueCat (please do not abuse this system :) ).
- Changing the server domain for a subscription. The server domain is baked into the app user ID. This way the client does not need a (trusted) backend to verify app user IDs. But it also means that changing a server domain invalidates the existing subscription. For such a case, TimeSquirrel has a function to change the app user ID / domain name for a subscription. However, this is only possible if the TimeSquirrel server is sent the server domain name for verification. 