# Nous A8 — Local Control via LocalTuya

Local on/off control of the Nous Smart Wi-Fi Socket A8 in Home Assistant (Container), without cloud dependency after initial key retrieval.

**Tags:** HA Container · LocalTuya 5.2.3 · Protocol 3.3 · No HACS

---

## Prerequisites

- Home Assistant running as a Docker container
- Nous A8 paired with the **Nous Smart** app
- Tuya IoT Platform account at [iot.tuya.com](https://iot.tuya.com) with the Nous app account linked
- Device's **local IP** — find it in your router/UniFi under Clients (not the `146.x.x.x` cloud IP shown in the Tuya portal)

---

## Steps

### 1. Get Tuya Cloud credentials

In [iot.tuya.com](https://iot.tuya.com), create a Cloud project (IoT Core → Cloud → Create Project). Then link your Nous app account: **Cloud → your project → Devices → Link Tuya App Account** and select "Nous Smart" from the app list.

Note your project's **Access ID** (Client ID) and **Access Secret** (Client Secret) from the project Overview page.

> ⚠️ **Separate accounts:** The Nous Smart app uses its own Tuya account — not the same as a Tuya Smart app account. Make sure to link the correct app account.

---

### 2. Install LocalTuya directly (skip HACS)

> ⚠️ **Skip HACS:** HACS self-deletes its files from `custom_components/` on first startup in some container setups due to network issues during GitHub-based initialization. Install LocalTuya directly instead.

Run on the server:

```bash
cd /tmp
wget -q https://github.com/rospogrigio/localtuya/archive/refs/heads/master.zip -O localtuya.zip
unzip -q localtuya.zip
cp -r localtuya-master/custom_components/localtuya \
  ~/home-automation/home-assistant/config/custom_components/
rm -rf localtuya-master localtuya.zip
```

Restart Home Assistant:

```bash
cd ~/home-automation/home-assistant
docker compose restart homeassistant
```

---

### 3. Add LocalTuya integration in HA

**Settings → Devices & Services → Add Integration → LocalTuya**

Fill in the Cloud API account configuration:

| Field         | Value                          |
|---------------|--------------------------------|
| Region        | `eu` (Central Europe)          |
| Client ID     | Access ID from Tuya project    |
| Client Secret | Access Secret from Tuya project|
| User ID       | UID from Tuya portal           |

LocalTuya uses these credentials once to fetch device local keys — after that, all communication is local.

---

### 4. Get the device local key

LocalTuya fetches the local key from the Tuya cloud but redacts it in diagnostics. Retrieve it via `tinytuya` inside the HA container:

```bash
docker exec homeassistant pip3 install tinytuya -q

docker exec homeassistant python3 -c "
import tinytuya
c = tinytuya.Cloud(
    apiRegion='eu',
    apiKey='YOUR_CLIENT_ID',
    apiSecret='YOUR_CLIENT_SECRET',
    apiDeviceID='YOUR_DEVICE_ID'
)
result = c.getdevices(verbose=False)
for d in result:
    print(d.get('id'), '|', d.get('key'), '|', d.get('name'))
"
```

Note the **local key** printed next to your device's ID.

> 💡 The Device ID can be found in the diagnostics JSON: **Settings → Devices & Services → LocalTuya → Download diagnostics**, under `cloud_devices`.

---

### 5. Add the device manually

**Settings → Devices & Services → LocalTuya → Configure → Add new device**

The "Discovered Devices" list will be **empty** — this is expected. The Tuya cloud registers the device with its cloud IP (`146.x.x.x`), not the local one, so auto-discovery fails. Choose manual entry:

| Field            | Value                                  |
|------------------|----------------------------------------|
| Host             | Local IP from your router (e.g. `192.168.x.x`) |
| Device ID        | From Tuya portal / diagnostics         |
| Local key        | Retrieved in Step 4                    |
| Protocol version | **3.3**                                |

> ⚠️ **Protocol version:** The Nous A8 uses Tuya protocol 3.3. Leaving it at the default causes "Cannot connect to device" errors.

---

### 6. Add the switch entity

After the device connects, LocalTuya asks you to configure entities. Click **Add entity**:

| Field         | Value    |
|---------------|----------|
| Entity type   | Switch   |
| DPS ID        | `1`      |
| Friendly name | Your choice (e.g. "Socket") |

Save. The switch entity will appear in HA and can be used in automations immediately.

---

## All DPS Codes — Nous A8

| DPS | Name           | Type    | Notes                                        |
|-----|----------------|---------|----------------------------------------------|
| 1   | **Switch** ★   | Boolean | `true` = on, `false` = off                   |
| 9   | Countdown      | Integer | Seconds until auto-off (0 = disabled)        |
| 18  | Energy         | Integer | Total energy in Wh (÷ 100 for kWh)          |
| 19  | Current        | Integer | Milliamps — divide by 1000 for Amps          |
| 20  | Voltage        | Integer | Tenths of a Volt — divide by 10 for V        |
| 26  | Fault          | Integer | `0` = no fault                               |
| 38  | Relay status   | String  | `memory` = restore last state on power loss  |

★ Required for basic on/off control.

---

## Quick Reference

| Item              | Value                        |
|-------------------|------------------------------|
| Integration       | LocalTuya 5.2.3              |
| Protocol          | Tuya 3.3                     |
| Tuya region       | eu                           |
| Switch DPS        | 1 (Boolean)                  |
| Device category   | cz (Smart socket)            |
| HA installation   | Container (no Supervisor)    |
