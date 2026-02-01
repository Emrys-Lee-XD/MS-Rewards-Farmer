# MS Rewards Farmer Scheduler

A **minimal, optional wrapper script** for the MS-Rewards-Farmer project.
It provides basic scheduling, retry, and logging around the existing script without modifying its internal behavior.

## Features

* **🕒 Scheduled Daily Execution**
  Runs once per day within a configurable time window (**02:30–04:30 AM by default**).

* **🛡️ Basic Failure Recovery**
  Retries execution if the main script exits unexpectedly (up to 3 consecutive failures).

* **🔔 Optional Notifications**
  Supports notifications via [Apprise](https://github.com/caronc/apprise) (Discord, Telegram, Slack, etc.), disabled by default.

* **📜 Logging**
  Stores per-day execution logs in a local `logs/` directory for troubleshooting.

## Prerequisites

* **PowerShell Core (pwsh)**
* **Python 3**
* **Bash** (used to activate the Python virtual environment on macOS/Linux)
* **Apprise** (optional, for notifications)

## Installation

1. Place `randomrun.ps1` inside your **MS-Rewards-Farmer** directory.
2. Ensure a Python virtual environment named `venv` exists in the same directory.

   ```text
   MS-Rewards-Farmer/
   ├── main.py
   ├── randomrun.ps1
   ├── venv/
   └── ...
   ```

## Notes

* This script is **optional** and **not required** for normal operation of MS-Rewards-Farmer.
* It does **not** modify the farming logic, browser behavior, or request patterns.
* Use at your own discretion and responsibility.
