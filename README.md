<p align="center">
  <img src="apps/mobile/assets/images/logo.png" alt="Logo Smart Water" width="160">
</p>

# Smart Water

Pemantauan dan kendali air per kamar kos, dengan penutupan valve otomatis saat bocor.
Proyek Praktikum IoT, Tim Timun Mania.

- Kebutuhan produk: [docs/PRD.md](docs/PRD.md)
- Kontrak antarbagian (MQTT, REST, FCM): [docs/CONTRACT.md](docs/CONTRACT.md)
- Aturan untuk *coding agent*: [AGENTS.md](AGENTS.md)

## Tiga kamar

| Kamar | Sumber data | `device_id` | Keterangan |
|---|---|---|---|
| Kamar 1 | ESP32 asli + valve | `1` | Dipakai untuk demo kebocoran sungguhan |
| Kamar 2 | ESP32 asli tanpa valve | `2` | Pemakaian normal. Kodenya sama dengan Kamar 1 |
| Kamar 3 | Simulator di backend | `3` | Diatur dari **Mode demo** di aplikasi |

Notifikasi kebocoran berlaku untuk ketiga kamar.

## Struktur

```
.
├── AGENTS.md             aturan untuk coding agent
├── docs/                 PRD, kontrak, DESIGN.md, catatan keputusan (ADR)
├── packages/contracts/   openapi.json, JSON Schema MQTT, fixtures
├── apps/mobile/          aplikasi Flutter (Android)
├── services/api/         FastAPI + worker MQTT + APScheduler
├── services/simulator/   simulator Kamar 3 (Python)
├── firmware/esp32/       sketch ESP32 + serial monitor dua ESP
└── infra/                docker-compose (Postgres + Mosquitto TLS)
```

Tiap folder punya `README.md` berisi apa yang dikerjakan di sana dan cara memulainya.

## Alur kerja Git

1. Jangan commit langsung ke `main`. Buat cabang per langkah: `r05-valve-command`, `mobile/r10-components`.
2. Buka Pull Request. Satu anggota lain membaca *diff* sebelum *merge*.
3. Perubahan kontrak (`docs/CONTRACT.md`, `packages/contracts`) wajib disetujui semua jalur yang terdampak.
4. Rahasia hanya di `.env` dan `secrets.h`, keduanya sudah di `.gitignore`.

## Jaringan: hotspot laptop

Laptop menjadi hotspot. HP dan kedua ESP32 tersambung ke hotspot itu, bukan ke Wi-Fi lain.
Di Windows, IP laptop di hotspot-nya sendiri **selalu `192.168.137.1`**, jadi APK dan ESP32 tidak perlu diubah walaupun pindah tempat.

```
Internet (Wi-Fi apa saja / USB tethering HP)
        │
     Laptop ── hotspot 192.168.137.1 ── HP, ESP32 Kamar 1, ESP32 Kamar 2
```

- Sumber internet laptop boleh berganti kapan saja. Internet hanya dipakai untuk push FCM dan jam NTP ESP32.
- Hindari hotspot HP sebagai jaringan utama: IP-nya acak setiap dinyalakan, sehingga APK, `secrets.h`, dan sertifikat harus dibuat ulang.

## Menjalankan dari nol sampai aplikasi di HP

Langkah ini untuk Windows dengan PowerShell. Jalankan dari root proyek, kecuali disebut lain. Langkah 1 sampai 8 cukup sekali.

### 1. Siapkan alat

- [Docker Desktop](https://www.docker.com/products/docker-desktop/), lalu nyalakan
- Python 3.12 atau lebih baru
- [Flutter](https://docs.flutter.dev/get-started/install) dan Git for Windows (untuk OpenSSL)
- HP Android dengan USB debugging aktif
- Arduino IDE dengan board `esp32`, library `PubSubClient` dan `ArduinoJson`
- Sisa ruang disk minimal 10 GB

### 2. Nyalakan hotspot laptop

Settings → Network & internet → **Mobile hotspot** → Edit:

- Network name dan password: bebas, catat untuk `secrets.h`
- Network band: **2.4 GHz** (ESP32 tidak bisa 5 GHz)

Nyalakan toggle-nya. Atur juga Settings → System → Power supaya laptop tidak *sleep* saat dicolok.

### 3. Isi `.env`

```powershell
Copy-Item .env.example .env
```

Isi seperti ini. Nilai berikut hanya untuk pengembangan lokal:

```ini
POSTGRES_USER=smartwater
POSTGRES_PASSWORD=smartwater_secret
POSTGRES_DB=smartwater
POSTGRES_PORT=5433
DATABASE_URL=postgresql+psycopg://smartwater:smartwater_secret@localhost:5433/smartwater

MQTT_HOST=localhost
MQTT_PORT=8883
MQTT_USERNAME=backend
MQTT_PASSWORD=backend_dev_pass
MQTT_CA_CERT=infra/mosquitto/certs/ca.crt

API_OWNER_TOKEN=isi-token-bebas
API_PORT=8000
TZ_DISPLAY=Asia/Jakarta

# Opsional. Tanpa file ini, backend tidak benar-benar mengirim push.
FCM_PROJECT_ID=id-project-firebase
FCM_SERVICE_ACCOUNT_PATH=C:/path/ke/proyek/services/api/service-account.json

# Simulator Kamar 3
SIM3_MQTT_PASSWORD=sim3_dev_pass
```

### 4. Buat sertifikat broker

`192.168.137.1` (hotspot laptop) sudah ada di `[alt_names]` pada `infra/setup-certs.ps1`. Jalankan:

```powershell
powershell -ExecutionPolicy Bypass -File infra\setup-certs.ps1
```

Skrip ini membuat **CA baru**. Setelah menjalankannya, isi ulang `MQTT_CA_CERT` di `secrets.h` kedua ESP32 dan upload ulang.

### 5. Siapkan backend

```powershell
docker compose -f infra\docker-compose.yml --env-file .env up -d
cd services\api
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt
alembic upgrade head
python -m app.seed
cd ..\..
```

### 6. Buka firewall

Buka PowerShell dengan **Run as administrator**, lalu jalankan sekali:

```powershell
New-NetFirewallRule -DisplayName "SmartWater API+MQTT" -Direction Inbound -Protocol TCP -LocalPort 8000,8883 -Action Allow -Profile Any
```

`-Profile Any` diperlukan karena jaringan hotspot laptop tidak selalu bertipe Private.

### 7. Siapkan ESP32 (Kamar 1 dan Kamar 2)

Kedua ESP32 memakai kode yang sama (`firmware/esp32/esp32.ino`). Yang beda hanya `secrets.h`.

1. Salin `firmware/esp32/secrets.example.h` menjadi `secrets.h`. Jangan isi file example, karena file itu ikut di-commit.
2. Isi `secrets.h`:

| Kunci | Kamar 1 | Kamar 2 |
|---|---|---|
| `WIFI_SSID`, `WIFI_PASSWORD` | nama dan password hotspot laptop | sama |
| `MQTT_HOST` | `192.168.137.1` | `192.168.137.1` |
| `MQTT_DEVICE_ID`, `MQTT_USERNAME` | `1` | `2` |
| `MQTT_PASSWORD` | sesuai user `1` di `infra/mosquitto/passwd` | sesuai user `2` |
| `MQTT_CA_CERT` | isi `infra/mosquitto/certs/ca.crt` | sama |

3. Pilih board **ESP32 Dev Module** dan port COM yang benar, lalu **Upload**. Jangan tertukar: board Kamar 2 harus memakai `secrets.h` dengan `MQTT_DEVICE_ID "2"`.
4. Di Serial Monitor harus muncul `[MQTT] tersambung ke 192.168.137.1:8883`.

Untuk melihat log kedua ESP32 sekaligus, lihat [firmware/esp32/README.md](firmware/esp32/README.md).

### 8. Build dan pasang aplikasi

```powershell
cd apps\mobile
flutter pub get
flutter build apk --release --android-skip-build-dependency-validation `
  --dart-define=API_BASE_URL=http://192.168.137.1:8000 `
  --dart-define=API_TOKEN=<API_OWNER_TOKEN>
adb install -r build\app\outputs\flutter-apk\app-release.apk
cd ..\..
```

Kalau `adb install` gagal dengan `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, uninstall aplikasi lama dulu.
Untuk mode debug lewat USB: `.\run-backend.ps1 -Ip 192.168.137.1`.

Push FCM opsional. Untuk mengaktifkannya, daftarkan aplikasi Android `id.timunmania.smart_water` di Firebase Console, lalu tambahkan `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID`, dan `FIREBASE_PROJECT_ID` sebagai `--dart-define`. Tanpa itu, notifikasi bocor tetap muncul selama aplikasi terbuka.

### 9. Setiap kali memakai

1. Sambungkan laptop ke internet mana saja, lalu nyalakan **Mobile hotspot**.
2. Nyalakan Docker Desktop, lalu:

   ```powershell
   .\start-dev.ps1
   ```

   Terbuka 3 jendela: API, Worker, dan Simulator Kamar 3. Biarkan semuanya terbuka.
3. Nyalakan kedua ESP32.
4. Sambungkan HP ke hotspot laptop (pilih tetap tersambung walau "tidak ada internet"), lalu buka aplikasi.

Cek cepat dari browser HP: `http://192.168.137.1:8000/health` harus `{"status":"ok"}`.

### 10. Cek hasilnya

| Yang dicek | Hasil yang benar |
|---|---|
| Beranda | Tiga kamar tampil, liter Kamar 1 dan 2 bertambah saat air mengalir |
| Kamar 1 bocor | Valve tertutup, Beranda merah, satu notifikasi masuk |
| Ikon tabung → Mode demo → pilih bocor | Kamar 3 langsung bocor dengan aturan yang dipilih, satu notifikasi masuk |
| Tombol fisik | Valve berganti, tercatat sekali di aktivitas |
| Detail Kamar → Aturan deteksi | Tiap aturan bisa diubah sendiri, minimal 1 detik |

Skenario lengkap ada di [apps/mobile/PENGUJIAN.md](apps/mobile/PENGUJIAN.md).

### Mematikan

Tutup 3 jendela backend, lalu:

```powershell
docker compose -f infra\docker-compose.yml --env-file .env down
```

### Kalau bermasalah

| Gejala | Penyebab yang mungkin |
|---|---|
| Aplikasi "Gagal memuat data" | HP tidak tersambung ke hotspot laptop, backend belum menyala, atau firewall belum dibuka |
| Serial ESP32: `gagal tersambung ke <IP lain>` | Sketch belum di-upload ulang setelah `secrets.h` diubah |
| Serial ESP32: `state=-2` | Broker tidak terjangkau: ESP belum di hotspot laptop, `MQTT_HOST` salah, atau port 8883 diblokir |
| Serial ESP32: `state=4` atau `5` | Username/password MQTT salah, atau `MQTT_USERNAME` tidak sama dengan `device_id` |
| Error TLS di log broker | `MQTT_CA_CERT` berbeda dengan `ca.crt`, atau IP broker belum ada di sertifikat |
| Kamar 3 tidak bocor dari Mode demo | Jendela Simulator tertutup, atau backend belum menyala |
| `flutter build` gagal soal versi Gradle | Tambahkan `--android-skip-build-dependency-validation` |

Detail tiap bagian ada di README masing-masing folder.
