# Trading Journal for Mac

A double-click app. It runs the journal on your Mac and opens it in your browser at
http://127.0.0.1:8017. Nothing is sent anywhere: your trades stay in one file on your Mac.

## Install

1. **Install Python** (once). Download the macOS installer from
   [python.org](https://www.python.org/downloads/macos/) and run it. Any version from 3.11 up works.
   If you skip this, the app tells you and offers the download link.
2. **Download** `Trading-Journal-mac.zip` and double-click it to unzip it.
3. **Drag `Trading Journal` into your Applications folder.** It will not start from Downloads.
4. **Open it the first time.** The app is not signed with a paid Apple developer account, so
   macOS blocks the first open:
   - Double-click Trading Journal. macOS says it cannot verify the app: click **Done**.
   - Open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway** next to
     "Trading Journal was blocked". Confirm with your password.
   - (On macOS 14 and older you can instead right-click the app, choose **Open**, then **Open**.)

The first start installs what the journal needs, which takes a few minutes; a notification says so.
After that it opens in a couple of seconds.

## Use

- **Open it:** double-click Trading Journal. The journal opens in your browser.
- **While it is running**, double-click it again for a small menu: **Open Journal**,
  **Show Data Folder** or **Stop Journal**. It keeps running in the background until you stop it
  or log out, so you can close the browser tab at any time.
- **Bookmark** http://127.0.0.1:8017 if you like; it works whenever the app is running.

## Your data and API keys

Everything lives in `~/Library/Application Support/Trading Journal AI` (the **Show Data Folder**
button opens it):

| File | What it is |
|---|---|
| `trading_journal.db` | Your journal. Back this file up. |
| `uploads/` | Screenshots you attach in the Diary |
| `settings.env` | Optional API keys: Claude for the AI features, Alpaca for charts and Exit Lab |
| `logs/journal.log` | What to look at if something goes wrong |

To add API keys, open `settings.env` in TextEdit, fill in the lines you want, save, then stop
and reopen the journal.

**Updating:** replace the app in Applications with the new one. Your data folder is not touched.
**Uninstalling:** delete the app, and the data folder too if you no longer want your journal.

## Building the app yourself

Needs Node.js. On a Mac or Linux, from the repository folder:

```bash
bash macos/build_app.sh
```

This writes `dist/Trading Journal.app` and `dist/Trading-Journal-mac.zip`.

How it fits together: the app bundle holds the backend and a production build of the frontend. On
open, `Contents/MacOS/TradingJournal` (a copy of `macos/launcher.sh`) sets up a Python environment
in the data folder on first run, then starts the backend, which also serves the frontend on the
same port.
