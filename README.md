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
  <img src="fastlane/metadata/android/en-US/images/tenInchScreenshots/calendar.png" alt="Week view of the calendar with recurring timeblocks" width="600"/>
</p>

<p align="center">
  <img src="fastlane/metadata/android/en-US/images/tenInchScreenshots/statistics.png" alt="Statistics overview with time per project, tracked time per day and activity heatmap" width="600"/>
</p>


<p align="center">
<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/phone_home.png" alt="Home screen: today's plan next to the running recording" width="200"/>
<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/phone_day_calendar.png" alt="Day view of the calendar on a phone" width="200"/>
<img src="fastlane/metadata/android/en-US/images/phoneScreenshots/phone_project_detail.png" alt="Project details with tasks" width="200"/>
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
The home screen shows today as a timeline: plan on the left, tracked time on the right. The current project is always highlighted. Just press play.

</td>
</tr>
<tr>
<td valign="top">

### 📊 Plan vs. actual
See your plan adherence, how much time you spent unplanned, and how far each project deviated from the plan – per project and over time.

</td>
<td valign="top">

### 🪟 Always in sight
You do not have to keep the window or app open. A persistent notification or floating window shows the current
project and the running time.

</td>
</tr>
<tr>
<td valign="top">

### 🗓️ CalDAV sync
Two-way sync of timeblocks and tasks with any CalDAV calendar app, using separate credentials you can revoke at any time.

</td>
<td valign="top">

### 📴 Offline first
TimeSquirrel functions completely offline.
Syncing is optional and only needed to keep multiple devices in sync.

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

