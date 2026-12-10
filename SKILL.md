---
name: android-google-apps
description: Diagnose and fix broken Google Mobile Services (GMS) / GBox conflicts and install Google Play apps on non-rooted Chinese Android phones (StepOS, HarmonyOS, HyperOS, ColorOS, OriginOS, etc.) via ADB. Use when a user says GBox or Google Play is not working, wants to install Google apps (ChatGPT, Telegram, X, YouTube, Gmail, etc.) on a USB-connected Android phone without root, or hits GMS crashes like INTERACT_ACROSS_USERS.
---

# Android Google Apps & GBox Auto-Fixer (No-Root, ADB)

Automatically diagnose why Google services or GBox fail on a non-rooted Chinese Android phone connected via USB (ADB), resolve GMS/GBox conflicts, bypass OEM background freeze restrictions, and install requested apps through GBox's Google Play Store.

## Core Principles

1. **Never assume `ping` reflects Google connectivity**: Many proxies/routers block ICMP while allowing HTTPS. Always test with `curl -s -o /dev/null -m 8 -w "%{http_code}" https://www.google.com/generate_204` (expect `204`).
2. **Never blindly `adb install` GMS APKs on non-rooted Chinese ROMs**: User-installed GMS in `/data/app/` lacks privileged permissions (`android.permission.INTERACT_ACROSS_USERS`), crashes immediately on launch, and **hijacks/breaks GBox's built-in microG container**.
3. **Backup before uninstalling**: Always `adb pull` conflicting `/data/app` GMS APKs to a local backup directory before running `pm uninstall`.
4. **Never ask for or type user passwords**: Navigate up to the Google Sign-In screen, then pause and ask the user to enter their Google email/password directly on the phone.
5. **Handle Chinese IME, spaces, lockscreen & UI popups**: Wake the screen (`input keyevent KEYCODE_WAKEUP`) if off; replace spaces with `%s` in `adb shell input text`; Chinese IMEs may convert lowercase English words (e.g., `twitter` -> Chinese characters), so prefer short/capitalized queries, verify text in `/sdcard/u.xml`, and dismiss GBox's "添加到桌面" shortcut popups.

---

## Workflow

### Step 1: Run Diagnostics

First, locate the connected USB device (`adb devices -l`; if status is `unauthorized`, ask the user to tap "Allow USB debugging" on the phone) and run the bundled diagnostic script from this skill's directory:

```bash
bash scripts/diagnose_gms.sh [SERIAL]
```

If multiple devices are attached (e.g., a USB phone + wireless ADB device), always pass `-s <SERIAL>` explicitly.

Inspect the output for these 5 facts:
1. **Device & ROM**: Android version, brand, ABI (`arm64-v8a`), screen state.
2. **Network**: HTTPS `204` to `www.google.com/generate_204` and `play.googleapis.com/generate_204`.
3. **GMS Location & State**:
   - Are `com.google.android.gms`, `com.google.android.gsf`, `com.android.vending` installed?
   - Where is `codePath`? (`/system/priv-app` or `/product/priv-app` = native privileged GMS; `/data/app/` = user-installed broken GMS).
   - Are they disabled (`pm list packages -d`)?
4. **GBox Presence**: Is `com.gbox.android` installed?
5. **Crash / Freeze Logs**: Look for `INTERACT_ACROSS_USERS` (fatal GMS permission denial) or OEM background interception (`Process was restricted in background`, `StepOSFreeze`, etc.).

---

### Step 2: Choose the Right Fix Path

#### Path A: Broken User-Installed GMS (`/data/app/`) + GBox Installed (Most Common on Non-GMS Chinese ROMs)

**Symptom**: `com.google.android.gms` has `codePath=/data/app/...` (not in `/system/priv-app`) and crashes with `SecurityException: ... requests FLAG_SINGLE_USER, but app does not hold android.permission.INTERACT_ACROSS_USERS`, causing both native Play Store and GBox to fail.

**Fix**:
1. **Backup** the 3 conflicting APKs to a local folder:
   ```bash
   S=<SERIAL>
   B=/tmp/gms_backup_$(date +%Y%m%d_%H%M%S)
   mkdir -p "$B"
   for p in com.google.android.gms com.google.android.gsf com.android.vending; do
     path=$(adb -s "$S" shell pm path "$p" | head -1 | sed 's/package://;s/\r//')
     [ -n "$path" ] && adb -s "$S" pull "$path" "$B/$p.apk"
   done
   ```
2. **Uninstall** the 3 conflicting user-installed packages so GBox can use its own built-in `microG` sandbox:
   ```bash
   for p in com.android.vending com.google.android.gms com.google.android.gsf; do
     adb -s "$S" shell pm uninstall "$p"
   done
   ```
3. **Whitelist GBox** against background freeze/doze:
   ```bash
   adb -s "$S" shell dumpsys deviceidle whitelist +com.gbox.android
   adb -s "$S" shell cmd appops set com.gbox.android RUN_IN_BACKGROUND allow
   adb -s "$S" shell cmd appops set com.gbox.android RUN_ANY_IN_BACKGROUND allow
   adb -s "$S" shell am set-standby-bucket com.gbox.android active
   ```
4. Proceed to **Step 3 (Launch GBox & Sign In)**.

#### Path B: Native System GMS (`/system/priv-app` or `/product/priv-app`), Currently Disabled

**Symptom**: GMS is preinstalled in `/system/priv-app` or `/product/priv-app` but listed in `pm list packages -d`. Note that `adb shell pm enable` often fails with `SecurityException: Shell cannot change component state`.

**Fix**:
1. Open Settings and search for **"Google"** using `uiautomator` to find the OEM toggle (e.g., `通用 > Google 服务 > Google 基础服务` on StepOS, or `账号与同步 > 谷歌基础服务` on HyperOS/ColorOS).
2. Tap the toggle to enable it, and verify `pm list packages -d | grep -iE "google|vending"` is empty.
3. Whitelist `com.google.android.gms`, `com.google.android.gsf`, and `com.android.vending` via `deviceidle whitelist +<pkg>` and `appops set <pkg> RUN_ANY_IN_BACKGROUND allow`.
4. If OEM battery management still blocks background wakeups (`Process was restricted in background`), open `APPLICATION_DETAILS_SETTINGS` for each package -> `耗电和后台` -> switch to `手动管理` -> enable `允许自启动`, `允许关联启动`, `允许后台运行`.
5. If GMS is stuck (`refused to die`), `adb -s "$S" reboot` and wait for `sys.boot_completed=1`.

#### Path C: Neither Native GMS Nor GBox Installed

**Fix**:
- Check if the user has a GBox APK locally or guide them to download the official GBox APK (from `gboxlab.com`), then install it via `adb -s "$S" install -r gbox.apk`, whitelist GBox background, and proceed to Step 3.
- **Note**: On HarmonyOS NEXT (pure HarmonyOS, non-Android), GBox cannot run; recommend "卓易通" or "出境易" instead.

---

### Step 3: Launch GBox Play Store & Guide User Sign-In

1. Force-stop and relaunch GBox:
   ```bash
   adb -s "$S" shell am force-stop com.gbox.android
   adb -s "$S" shell monkey -p com.gbox.android -c android.intent.category.LAUNCHER 1
   ```
2. Dump UI with `adb -s "$S" shell uiautomator dump /sdcard/u.xml`, find `Google Play 商店`, and tap its icon center.
3. If Play Store shows `登录`:
   - Tap `登录`.
   - When the `microG 服务` confirmation dialog appears, tap `登录` again.
   - Wait 8–10 seconds for `登录 - Google 账号` to load.
4. **Pause and hand off to the user**: Tell the user that the Google Sign-In page is ready on their phone and ask them to type their email/password and reply when done.

---

### Step 4: Automate App Installation in GBox Play Store

Once the user confirms sign-in:

1. **Check native apps first**: Run `adb -s "$S" shell pm list packages` for requested apps (e.g., `com.android.chrome` is often already installed natively on the phone—no need to duplicate inside GBox).
2. **Ensure Play Store is on the Apps tab**:
   - Close any open account overlay (`content-desc="关闭"`).
   - If on the Books (`搜索图书`) or Games tab, tap `应用` in the bottom navigation bar.
3. **Search & Install loop** (for each requested app):
   - Tap the search bar, tap `清除` if text exists.
   - Type the app name via `adb -s "$S" shell input text "<Query>"`.
   - **Chinese IME gotcha**: If the phone's Chinese IME converts lowercase English words (e.g., `twitter` -> `太突然`), use capitalized or short unambiguous terms (e.g., `X`, `ChatGPT`, `Telegram`) or verify the text in `/sdcard/u.xml` before tapping the first search suggestion.
   - Tap the first search suggestion row.
   - Verify the developer name (e.g., `OpenAI` for ChatGPT, `Telegram FZ-LLC` for Telegram, `X Corp.` for X) and tap `安装`.
   - If GBox pops up `已尝试添加到桌面` (`取消` / `去设置`), tap `取消` to continue installing the next app (mention to the user afterward that they can grant "创建桌面快捷方式" permission if they want home screen icons).
4. **Verify**: Return to GBox home and check `已安装应用` via `uiautomator dump` to confirm installed apps.

---

## Troubleshooting Quick Reference

| Symptom | Cause | Fix |
| :--- | :--- | :--- |
| `ping google.com` fails (100% loss) | ICMP blocked by proxy/router | Test HTTPS `curl .../generate_204` instead |
| `pm enable` throws `SecurityException` | Shell lacks permission on OEM ROM | Toggle `Google 基础服务` in Settings UI |
| GMS crashes with `INTERACT_ACROSS_USERS` | GMS installed in `/data/app` instead of `/system/priv-app` | Backup & uninstall `/data/app` GMS/GSF/Vending; use GBox |
| `Process was restricted in background` | OEM freeze manager blocks GMS/GBox | `deviceidle whitelist` + `appops` + OEM `手动管理` |
| `input text "twitter"` types Chinese | Active Chinese IME intercepts input | Clear bar, use `X` or capitalized query, verify in `u.xml` |
| `已尝试添加到桌面` popup interrupts taps | GBox finished installing an app | Tap `取消` and resume |
