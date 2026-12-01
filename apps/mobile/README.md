<p align="center">
  <img src="assets/images/logo.png" alt="Logo Smart Water" width="120">
</p>

# apps/mobile

Aplikasi Android Flutter untuk pemilik kos.

**Pemilik:** Mobile. **Langkah:** R-09 s.d. R-12.

## Struktur

```
lib/
├── core/         tema dari docs/DESIGN.md, router, dio client, format angka id_ID, push
├── components/   1 file per komponen Figma
├── features/     home, usage, rooms, room_detail, alerts, demo
└── data/         model, repository, API
assets/
├── fonts/        Plus Jakarta Sans
└── images/       logo.png (logo aplikasi)
```

Stack: Riverpod, go_router, dio, fl_chart, firebase_messaging.

Ikon aplikasi Android ada di `android/app/src/main/res/mipmap-*` (ikon biasa + ikon adaptif Android 8+ di `mipmap-anydpi-v26`), dibuat dari `assets/images/logo.png`.

## Menjalankan

URL dan token tidak boleh ditulis di kode (CONTRACT.md bagian 3). Backend ada di hotspot laptop, `192.168.137.1` (lihat README root).

Mode debug lewat USB (IP dan token diisi otomatis dari `.env`):

```powershell
.\run-backend.ps1 -Ip 192.168.137.1
```

APK release:

```powershell
flutter build apk --release --android-skip-build-dependency-validation `
  --dart-define=API_BASE_URL=http://192.168.137.1:8000 `
  --dart-define=API_TOKEN=<API_OWNER_TOKEN>
adb install -r build\app\outputs\flutter-apk\app-release.apk
```

`--android-skip-build-dependency-validation` dipakai karena Flutter terbaru meminta Gradle 9.3.1, sedangkan proyek masih Gradle 9.1.0.

Sumber visual: Figma *Smart Water UI* (https://www.figma.com/design/BRThPzyDj0I2w2hIrjcnDX).

## Komponen (R-10)

Semua widget komponen Figma ada di `lib/components/`, satu file per komponen, diekspor lewat `components.dart`. Layar hanya boleh menyusun widget dari sana.

Galeri komponen untuk dibandingkan dengan Figma page *Components* ada di rute `/galeri` (build debug). Tombolnya tidak lagi tampil di Beranda.

## Mode demo

Ikon tabung di Beranda membuka Mode demo. Mode demo hanya mengatur **Kamar 3** (simulator). Pilihan langsung dijalankan saat diketuk: Normal, Bocor (aliran stabil, air mengalir terus, jam sepi), Offline, dan Alat tidak merespons. Kamar 1 dan Kamar 2 selalu memakai data asli dari ESP32.

## Data, valve, dan push (R-11, R-12)

| `--dart-define` | Default | Fungsi |
|---|---|---|
| `USE_MOCK` | `false` | `true` hanya untuk mengembangkan layar tanpa backend |
| `MOCK_SCENARIO` | `standard` | `all-normal`, `offline`, `empty`, `no-ack` |
| `API_BASE_URL`, `API_TOKEN` | kosong | Alamat dan token backend. Diisi otomatis oleh `run-backend.ps1` |
| `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID`, `FIREBASE_PROJECT_ID` | kosong | Push FCM. Kosong = push mati, aplikasi tetap jalan |

Nilai Firebase diambil dari Firebase Console → Project settings → aplikasi Android. Tidak perlu `google-services.json`.

Notifikasi kebocoran juga dipantau langsung oleh aplikasi (AlertWatcher, tiap 5 detik) selama aplikasi terbuka, jadi tetap muncul walau push FCM mati. Satu kebocoran hanya memunculkan satu notifikasi.
