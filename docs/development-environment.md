# Nyaya Mitra — Development Environment & Network Configuration Guide

This guide describes the complete development and deployment workflow for Nyaya Mitra across physical Android devices, Android emulators, Web/Desktop, and Production environments.

---

## 1. Quick Reference: Launch Commands

| Environment | Command | Backend URL Resolved | Notes |
|---|---|---|---|
| **Physical Android Phone** | `.\run-phone.ps1` | `http://<Detected-Wi-Fi-IP>:8000` | Auto-detects PC's active Wi-Fi IPv4 address |
| **Physical Phone (Custom IP)** | `.\run-phone.ps1 -IpOverride 192.168.29.180` | `http://192.168.29.180:8000` | Manual IP override for complex networks/VPNs |
| **Android Emulator** | `.\run-emulator.ps1` | `http://10.0.2.2:8000` | Uses emulator QEMU host loopback alias |
| **Chrome (Web)** | `.\run-web.ps1 -Platform chrome` | `http://127.0.0.1:8000` | Connects directly to local PC loopback |
| **Edge (Web)** | `.\run-web.ps1 -Platform edge` | `http://127.0.0.1:8000` | Connects directly to local PC loopback |
| **Windows Desktop** | `.\run-web.ps1 -Platform windows` | `http://127.0.0.1:8000` | Runs native Windows desktop binary |
| **Production Release Build** | `flutter build apk --dart-define=API_BASE_URL=https://api.nyayamitra.in` | `https://api.nyayamitra.in` | Requires explicit HTTPS domain; rejects local IPs |

---

## 2. Testing on a Physical Android Phone

### Step 1: Start the FastAPI Backend on `0.0.0.0`
Physical devices connect across your local area network (LAN). By default, Uvicorn binds only to `127.0.0.1`, which rejects all incoming packets from external devices. You **must** bind to `0.0.0.0`:

```powershell
cd c:\Users\ashis\Desktop\nyaya-mitra\backend
python -m uvicorn main:app --host 0.0.0.0 --port 8000 --reload
```

> **Why `0.0.0.0`?**  
> `0.0.0.0` instructs the operating system to listen on all available network interfaces, including your local Wi-Fi adapter (`192.168.29.180`).

### Step 2: Connect Phone and PC to the Same Wi-Fi Network
- Verify that your physical Android phone (e.g., `RMX5116`) is connected to the same Wi-Fi router or mobile hotspot as your PC.
- Make sure mobile data (5G/4G) is disabled on the phone or Wi-Fi is actively prioritized so that the phone routes `192.168.x.x` traffic through the Wi-Fi interface.

### Step 3: Enable Android Wireless Debugging
1. On your Android phone, go to **Settings** > **About Device** > **Version** and tap **Build number** 7 times to enable Developer Options.
2. Go to **Settings** > **Additional Settings** > **Developer Options**.
3. Enable **Wireless Debugging**.
4. Tap **Wireless debugging** to view your phone's current IP address and pairing port.

### Step 4: Connect ADB Wirelessly
In your PowerShell terminal:
```powershell
# If pairing for the first time:
adb pair <phone-ip>:<pairing-port> <pairing-code>

# Connect ADB:
adb connect <phone-ip>:<connect-port>

# Verify connection:
adb devices -l
```
You should see your phone listed with `device` status (e.g. `RMX5116`).

### Step 5: Launch Nyaya Mitra with One Command
From the `frontend/` directory, simply run:
```powershell
cd c:\Users\ashis\Desktop\nyaya-mitra\frontend
.\run-phone.ps1
```

The script will automatically:
1. Verify `flutter` and `adb` availability.
2. Query Windows network routes and discover your computer's active Wi-Fi IPv4 address (`192.168.29.180`).
3. Ping the FastAPI backend at `http://192.168.29.180:8000/` to ensure it is healthy and responding.
4. Detect your wirelessly connected Android device.
5. Launch Flutter with `--dart-define=API_BASE_URL=http://192.168.29.180:8000`.

### Step 6: Interactive Hot Reload & Hot Restart
Because `run-phone.ps1` executes Flutter directly in your terminal:
- Press **`r`** for Hot Reload (instant UI updates).
- Press **`R`** for Hot Restart (re-initializes application state).
- Press **`v`** to open Flutter DevTools in your browser.
- Press **`q`** to quit the session.

---

## 3. Switching Networks Without Editing Code

When you move between home, office, or mobile hotspot, DHCP assigns your computer a different IP address (e.g. `192.168.1.45` instead of `192.168.29.180`).

**You do NOT need to edit any Dart source code.**

Simply run:
```powershell
.\run-phone.ps1
```
The script detects the new active IPv4 address and passes it to Flutter at launch.

---

## 4. Troubleshooting Physical Phone Connectivity

If `run-phone.ps1` warns that the backend is unreachable:

| Problem | Root Cause | Solution |
|---|---|---|
| **Connection Refused** | Uvicorn bound to `127.0.0.1` | Restart backend with `--host 0.0.0.0`. |
| **Connection Timeout** | Windows Defender Firewall blocking port 8000 | In Windows Defender Firewall, allow port 8000 inbound TCP for Private networks. |
| **No Route to Host** | Phone and PC on different networks | Connect both devices to the same Wi-Fi SSID. |
| **AP Isolation** | Router Client Isolation enabled | Guest Wi-Fi networks block device-to-device traffic. Connect to the primary Wi-Fi network or use a phone Wi-Fi hotspot. |
| **Wrong Adapter Detected** | Virtual adapters (VMware/VirtualBox/VPN) | Run with explicit IP: `.\run-phone.ps1 -IpOverride <your-wifi-ip>`. |

---

## 5. Android Emulator Development

Android emulators run inside a virtual QEMU network. The virtual router automatically aliases `10.0.2.2` to the host machine's `127.0.0.1`.

To launch on an emulator:
```powershell
cd frontend
.\run-emulator.ps1
```
Or directly:
```powershell
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

> **Note:** `10.0.2.2` is strictly an emulator construct. Never attempt to use `10.0.2.2` on a physical phone.

---

## 6. Web and Desktop Development

When developing in a browser or as a native Windows desktop app, the client runs on the same machine as the backend.

To launch:
```powershell
cd frontend
.\run-web.ps1 -Platform chrome    # Runs in Google Chrome
.\run-web.ps1 -Platform edge      # Runs in Microsoft Edge
.\run-web.ps1 -Platform windows   # Runs as native Windows desktop app
```

---

## 7. Production Deployment Readiness

### The Core Architectural Principle
**Development backends and production backends are completely independent environments.**

- Local development uses HTTP over LAN IPs (`http://192.168.29.180:8000`) or emulator aliases (`http://10.0.2.2:8000`).
- Production builds **must connect to an authoritative, TLS-encrypted domain** over HTTPS (e.g., `https://api.nyayamitra.in`).
- No local computer IP, emulator address, or unencrypted HTTP endpoint is permitted in a release build.

### Production Guardrails in `AppConfig`
In release mode (`kReleaseMode`), `AppConfig.fromEnvironment()` delegates to `AppConfig.production()`, which enforces:
1. **Mandatory Explicit URL**: If `--dart-define=API_BASE_URL` is omitted, the app throws an immediate `StateError` instead of falling back to a development address.
2. **Mandatory HTTPS**: If a plain `http://` URL is supplied, an `ArgumentError` is thrown.
3. **Rejection of LAN/Local Hosts**: If `localhost`, `127.0.0.1`, `10.0.2.2`, or any private RFC-1918 IP (`192.168.*`, `10.*`, `172.16-31.*`) is supplied, an `ArgumentError` is thrown.

### Building for Production
When your production backend is deployed to an HTTPS domain (e.g. `https://api.nyayamitra.in` or Cloud Run / App Engine):

```powershell
# Build Android APK:
flutter build apk --release --dart-define=API_BASE_URL=https://api.nyayamitra.in

# Build Android App Bundle (Play Store):
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.nyayamitra.in

# Build Web:
flutter build web --release --dart-define=API_BASE_URL=https://api.nyayamitra.in
```

No manual file edits or string replacements are required.

