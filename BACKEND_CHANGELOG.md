# Backend Changelog - KaritasCare

## 11 Desember 2026

## Ringkasan

Audit menemukan penyebab utama data tidak tersimpan saat aplikasi dijalankan sebagai Flutter Web:
konfigurasi `firebase_options.dart` tidak memiliki platform Web, sehingga `Firebase.initializeApp()` gagal dan aplikasi masuk ke demo/fallback yang tidak menulis ke Firebase.

Perbaikan menambahkan Web app pada project Firebase `karitascare` yang sudah ada, menghasilkan konfigurasi FlutterFire Web, memperkuat error handling registrasi, dan mencegah pesan registrasi sukses palsu.

## Masalah ditemukan

1. `firebase_options.dart` melempar `UnsupportedError` untuk `kIsWeb`.
2. `main.dart` menelan seluruh kegagalan inisialisasi Firebase melalui `catch (_)`.
3. `PatientAuthService.registerPatient()` menjalankan mode demo saat `Firebase.apps.isEmpty`, termasuk pada Flutter Web.
4. Registrasi menampilkan navigasi sukses meskipun Firebase tidak pernah diinisialisasi.
5. Apabila akun Auth tercipta tetapi penulisan `users/{uid}` ke Firestore gagal, akun Auth tidak dibersihkan dan aplikasi tetap dapat menampilkan hasil yang salah.
6. Login hanya memeriksa hasil Auth dan dapat membuat sesi meskipun dokumen profil Firestore tidak ditemukan.

## Solusi diterapkan

1. Mendaftarkan Web app baru pada project Firebase yang sudah ada:
   - Project ID: `karitascare`
   - Web app ID: `1:1051599786265:web:dd47789e5ee9e08bc83588`
   - API key dan `authDomain` Web dihasilkan oleh FlutterFire CLI.
2. Menambahkan platform `web` pada `DefaultFirebaseOptions`.
3. Menambahkan penyimpanan pesan kegagalan inisialisasi Firebase pada `AppConfig`.
4. Menghentikan fallback demo pada Flutter Web. Inisialisasi atau registrasi yang gagal sekarang menghasilkan `StateError` yang ditampilkan pada UI.
5. Menambahkan rollback: apabila akun Firebase Auth berhasil dibuat tetapi dokumen profil Firestore gagal ditulis, akun Auth dan session dihapus lalu error ditampilkan.
6. Menolak login apabila akun tidak memiliki dokumen profil pada `users/{uid}`.
7. Menambahkan konfigurasi emulator Auth, Firestore, Storage, dan Functions untuk mode development yang memilih emulator.
8. Men-deploy Firestore rules dan indexes ke project live Spark.

## File yang dibuat atau diubah

| File | Perubahan |
| --- | --- |
| `lib/firebase_options.dart` | Ditambahkan konfigurasi Web dan Web app ID untuk project `karitascare`. |
| `lib/main.dart` | Menangani error inisialisasi secara eksplisit dan menghubungkan emulator development. |
| `lib/core/config/app_config.dart` | Menyimpan pesan kegagalan inisialisasi Firebase untuk ditampilkan aplikasi. |
| `lib/features/auth/data/patient_auth_service.dart` | Menghilangkan fallback demo pada Web, menolak profil yang tidak ditemukan, dan rollback Auth saat Firestore gagal. |
| `test/widget_test.dart` | Menambahkan regresi konfigurasi Firebase Web. |
| `firebase.json` | Diperbarui FlutterFire CLI dengan konfigurasi platform Web. |
| `android/app/google-services.json` | Disegarkan oleh FlutterFire CLI untuk konfigurasi Android yang konsisten. |
| `docs/BE-Tasklist.md` | Status Web integration, hasil audit, dan pekerjaan lanjutan diperbarui. |
| `docs/PRD.md` | Platform diperluas mencakup Flutter Web. |
| `BACKEND_CHANGELOG.md` | Dokumentasi audit dan perubahan backend ini. |

## Perubahan konfigurasi Firebase

- Project Firebase tetap: `karitascare`.
- Tidak dibuat project Firebase baru.
- Aplikasi Android dan iOS yang sudah ada tetap dipakai.
- Aplikasi Web baru ditambahkan ke project yang sama.
- Provider Email/Password dan Phone/OTP diverifikasi aktif pada project live.
- Firestore `(default)` diverifikasi aktif.
- Lima Firestore composite indexes telah dideploy.
- Firestore Security Rules telah dideploy dan lolos validasi kompilasi.
- Firebase Storage belum disiapkan melalui Console; deploy Storage rules belum dapat dilakukan.
- Cloud Functions tidak dideploy karena project tetap pada Spark dan tidak menggunakan Blaze.

## Audit Security Rules

Firestore rules saat ini:
- Membatasi pembacaan profil ke pemilik dan admin.
- Membatasi update profil pasien pada field yang diizinkan.
- Membatasi petugas pada `availability_status` dan `fcm_token`.
- Membatasi booking berdasarkan pemilik, petugas ditugaskan, kurir, farmasi, dan admin.
- Membatasi akses alamat pasien pada pemilik dan admin.
- Tidak menggunakan `allow read, write: if true`.

Storage rules saat ini:
- Membatasi resep dan bukti bayar pada pemilik serta pihak terkait.
- Membatasi hasil lab dan lampiran klinis pada role yang berwenang.
- Membatasi ukuran lampiran maksimum 10 MB.
- Belum dideploy sampai Firebase Storage mendapat setup awal produk.

## Hasil pengujian

### Berhasil
- `flutter analyze`: no issues found.
- Suite Flutter: 35/35 test lulus setelah regresi konfigurasi Web dan pemisahan environment ditambahkan.
- `flutter build web`: berhasil membangun bundle `build/web`.
- HTTP verification bundle Web: `index.html`, `main.dart.js`, dan asset manifest mengembalikan HTTP 200.
- Probe langsung live Auth: akun temp berhasil dibuat dengan Web API key.
- Probe langsung Auth -> Firestore: dokumen `users/{uid}` berhasil ditulis dan dibaca kembali.
- Probe cleanup: akun Auth dan dokumen probe terverifikasi dibersihkan.
- Firestore rules compile dan deploy: berhasil.
- Firestore indexes deploy: berhasil.
- Seed live sebelumnya: 7 akun Auth, 7 user docs, dan 35 shift docs.

### Gagal atau terblokir
- Deploy gabungan Storage gagal karena Firebase Storage belum mendapat setup awal pada Console.
- Storage bucket/upload/download live belum dapat diuji.
- Cloud Functions belum dideploy karena Blaze/Billing tidak aktif dan batasan proyek melarang Blaze.
- FCM live device belum diuji.
- Phone/OTP provider aktif, tetapi verifikasi SMS nyata membutuhkan uji device dan konfigurasi reCAPTCHA/area SMS sesuai Firebase Console.

## Dampak terhadap Frontend

- Flutter Web sekarang menjalankan Firebase project `karitascare`, bukan mode demo.
- Registrasi email Web membuat akun Auth dan dokumen `users/{uid}`.
- Form hanya menampilkan sukses setelah profil Firestore berhasil ditulis.
- Pengguna yang berhasil Auth tetapi profilnya hilang tidak diarahkan seolah registrasi selesai.
- Android/iOS mempertahankan konfigurasi project yang sama.

## Audit tambahan dan penguatan setelah review file utama

- Konfigurasi emulator dan live dipisahkan melalui `USE_FIREBASE_EMULATOR` pada `AppConfig`.
- Host emulator memakai `127.0.0.1` untuk Web dan `localhost` untuk platform native.
- OTP, verifikasi OTP, dan reset password pada Web tidak lagi memakai fallback demo bila Firebase belum tersedia.
- `seed-live.ps1` mempertahankan API key Web dan kini mewajibkan parameter `-AllowLiveWrite` agar penulisan live tidak terjadi tanpa persetujuan eksplisit.
- `npm run seed:live` tidak memasang flag persetujuan secara otomatis, sehingga script akan berhenti sebelum menulis data.
- Test diperluas untuk memverifikasi pemisahan environment emulator/live.

## Pekerjaan lanjutan

1. Setup Firebase Storage dari Console Firebase pada project `karitascare` tanpa mengaktifkan Blaze.
2. Deploy Storage rules setelah Storage setup selesai.
3. Uji upload resep dan bukti QRIS pada browser.
4. Uji registrasi dan login melalui browser dengan akun uji nyata.
5. Uji hasil list/read Firestore pada halaman profil dan alamat.
6. Jalankan pengujian update/delete alamat dan booking pada emulator/live sesuai rules.
7. Jika fitur Cloud Functions diperlukan live, koordinasikan alternatif Spark atau persetujuan Blaze dengan pemilik produk. Pada tugas ini Blaze tidak diaktifkan.

## Panduan verifikasi tim

1. Jalankan `flutter run -d chrome` atau `flutter run -d web-server`.
2. Buka layar Daftar dan buat akun email baru.
3. Periksa Firebase Console > Authentication: akun harus muncul.
4. Periksa Firestore > `users/{uid}`: dokumen harus memiliki `role: "patient"`, `is_active: true`, `email`, dan `full_name`.
5. Logout dan login dengan email/password yang sama.
6. Periksa halaman profil/alamat; data harus berasal dari snapshot Firestore.

## 11 Desember 2026 - Audit Permission-Denied Firestore

### Penyebab pasti yang ditemukan

`[cloud_firestore/permission-denied]` berulang pada awal aplikasi bukan disebabkan oleh rules yang membatasi operasi sah secara umum. Penyebab utamanya adalah listener Firestore yang dibuat terlalu awal:

- `AdminController` membuat listener untuk `bookings`, `service_packages`, `system_settings`, `promos`, dan `staff_shifts` saat aplikasi pertama kali membuat controller, bahkan sebelum pengguna login atau memiliki role `admin`.
- `PharmacistController` membuat listener `watchOrders()` saat controller dibuat. Jika autentikasi belum ada atau role bukan `pharmacist/courier`, query tetap dibentuk dan ditolak rules.
- `FirestorePharmacistRepository.watchOrders()` sebelumnya hanya memakai query `category_id == farmasi` untuk semua pengguna. Query ini tidak memiliki filter `courier_uid` untuk kurir dan dapat ditolak pada data yang tidak menjadi tugasnya.

### Collection yang terdampak

- `bookings`
- `service_packages`
- `system_settings/global_config`
- `promos`
- `staff_shifts`
- `users/{uid}` pada pemetaan role sebelum listener admin/farmasi dimulai

Collection yang digunakan pasien normal tetap menggunakan aturan owner/peran:

- `users/{uid}`
- `users/{uid}/addresses`
- `bookings`
- `payments`
- `medical_records`
- `promos`
- `service_categories`
- `service_packages`
- `system_settings`

### Fungsi Flutter yang memicu error

- `AdminController` constructor pada `main.dart` -> `AdminRepository` Firestore streams.
- `PharmacistController` constructor pada `main.dart` -> `watchOrders()`.
- `FirestorePharmacistRepository.watchOrders()` dengan query farmasi yang tidak membedakan role.
- `PatientPortal.build()` memulai listener `bookings`, `addresses`, dan `promos` setelah sesi aktif.

### Perubahan pada Security Rules

Tidak ada pelonggaran broad dan tidak ada perubahan permanent untuk rules pada audit ini. Isi rules tetap:

- Authentikasi diperlukan untuk data catalog.
- Pemilik UID diperlukan untuk profil dan alamat.
- Admin diperlukan untuk master data dan shift.
- Petugas farmasi hanya dapat mengelola pesanan farmasi.
- Kurir hanya membaca pesanan dengan `courier_uid == uid`.
- Pasien hanya membaca atau mengubah data miliknya.
- Tidak ada `allow read, write: if true`.

Perubahan utama dilakukan pada service/controller agar tidak mengirim query sebelum sesi dan role sah tersedia.

### Perubahan kode

| File | Perubahan |
| --- | --- |
| `lib/features/admin/data/admin_repository.dart` | Menunggu `authStateChanges`, memverifikasi role `admin/is_active`, lalu baru memulai lima listener admin. |
| `lib/features/pharmacist/data/pharmacist_repository.dart` | Menunggu auth dan role `pharmacist/courier` sebelum memulai listener pesanan. |
| `lib/features/pharmacist/data/firestore_pharmacist_repository.dart` | Farmasi memakai query `category_id=farmasi`; kurir memakai query `courier_uid=currentUid`. |
| `functions/src/firestoreRulesTest.ts` | Menambahkan regresi emulator untuk anonymous, patient, admin, courier, dan owner UID. |
| `functions/package.json` | Menambahkan perintah `npm run test:rules`. |

### Hasil pengujian

- `flutter analyze`: no issues.
- `flutter test`: 35/35 lulus.
- Cloud Functions lint/build: lulus.
- Rules dry-run compile: lulus dan tidak menyentuh live.
- Emulator Rules test:
  - Anonymous ditolak membaca `service_categories`.
  - Patient dapat membaca category dan profil miliknya.
  - Patient ditolak membaca profil dan booking milik pengguna lain.
  - Patient dapat membuat alamat di UID-nya sendiri.
  - Admin dapat membaca booking admin.
  - Courier dapat membaca booking dengan `courier_uid` miliknya.
  - Courier ditolak membaca booking tanpa penugasan kepadanya.

### Status deployment

- Tidak ada deployment Firestore live dilakukan.
- Tidak ada perubahan data Firestore live.
- Tidak ada seed data dijalankan.
- Blaze tidak diaktifkan.
- File `firestore.rules` tetap kompatibel dengan Spark dan belum perlu pelonggaran broad.

## Audit Read-Only Database dan Rencana Pengujian (11 Desember 2026)

### Ruang Lingkup

Audit dilakukan terhadap:

- `lib/features/**/data/**`
- `lib/features/auth/data/patient_auth_service.dart`
- `functions/src/**`
- `firestore.rules`
- `firestore.indexes.json`
- `docs/PRD.md`
- `docs/ERD.md`
- `docs/BE-Tasklist.md`
- Test unit/widget yang tersedia

Tidak ada perubahan kode, rules, konfigurasi live, atau data Firestore pada audit ini.

### Koleksi yang Ditemukan

1. `users`
2. `users/{uid}/addresses`
3. `staff_shifts`
4. `service_categories`
5. `service_packages`
6. `promos`
7. `system_settings`
8. `bookings`
9. `bookings/{bookingId}/pharmacy_items`
10. `payments`
11. `medical_records`

### Operasi yang Dipetakan

- User: create/read/update pada registrasi, login, profil, dan FCM.
- Addresses: create/read/update/delete/set primary.
- Staff shifts: create/read/update/toggle.
- Catalog/settings/promos: read dan CRUD admin.
- Bookings: create/read/update/aggregate/export.
- Pharmacy items: create/read/delete/replace batch.
- Payments: create/read/update COD/QRIS/manual verification.
- Medical records: create/read, dengan update/delete admin-only.
- Cloud Functions: promo transaction, staff/courier matching, account creation, reset counters, FCM.

### Status Pengujian

- Unit helper pasien: lulus.
- Widget/demo/alur UI: lulus.
- Emulator rules: lulus untuk test anon, owner, patient, admin, dan courier.
- Emulator integration staff/courier/account: lulus.
- Emulator CRUD Firestore end-to-end: belum ada untuk seluruh collection.
- Live CRUD database: belum dilakukan pada audit ini.
- Pembayaran sungguhan: tidak dilakukan.

### Temuan Utama Pembayaran

- Booking dan payment dibuat terpisah, bukan satu transaksi/batch atomik.
- Klaim promo dilakukan sebelum booking, dan tidak dapat dibatalkan jika booking gagal.
- Tidak ada payment gateway atau sandbox yang teridentifikasi.
- Pembayaran QRIS saat ini adalah bukti/manual, bukan verifikasi gateway.
- Tidak ada idempotency key untuk booking/payment.
- Rules belum membatasi status payment pasien dan belum server-validate nominal.
- Request pembayaran berulang dapat menghasilkan payment dokument ganda atau status yang tidak sinkron.

### Rekomendasi Pengujian Sebelum Perubahan

Tidak disarankan mengubah rules atau code pada tahap ini. Urutan yang direkomendasikan:

1. Auth role matrix.
2. Read/write user/profile/address.
3. Booking create/read status.
4. Payment COD/QRIS create/read.
5. Payment proof and admin/staff paid status.
6. Pharmacy items and pricing.
7. Medical records.
8. Index validation.
9. Cross-role denial tests.
10. Live smoke test hanya setelah emulator matrix lulus.

### Pembatasan Audit

- Tidak ada seed-live dijalankan.
- Tidak ada data live diubah atau dihapus.
- Tidak ada Security Rules diubah.
- Tidak ada deployment dilakukan.
- Tidak ada Blaze/billing diaktifkan.
- Tidak ada transaksi QRIS/COD sungguhan dilakukan.

## Hardening Pembayaran Emulator (11 Desember 2026)

> **Catatan audit historis:** Temuan dan celah pada bagian ini menggambarkan kondisi sebelum hardening Tahap 1. Kondisi sesudah hardening dicatat pada Tahap 1A, 2A, dan 2C di bagian akhir dokumen.

### Perubahan Rules Lokal

Ditambahkan validator Rules khusus:

- `isValidPatientPaymentSummaryUpdate()` membatasi update payment_summary pasien pada status `unpaid` dan `pending_check`, serta membutuhkan method `cod` atau `qris`.
- `isValidPatientPaymentUpdate()` membatasi update payment pasien pada field proof/status, melarang status paid pada resource lama dan resource baru, dan membatasi status payment ke `unpaid`, `pending_verification`, atau `failed`.

Perubahan ini berlaku pada file lokal `firestore.rules` dan hanya diuji pada Emulator. Tidak ada deployment live.

### File yang Diubah

| File | Perubahan |
| --- | --- |
| `firestore.rules` | Menutup tiga celah payment pasien dan mempertahankan hak admin/staff/courier. |
| `functions/src/paymentRulesTest.ts` | Menambahkan serta menyesuaikan skenario pembayaran wajib. |
| `functions/package.json` | Menambahkan script `test:payment-rules`. |
| `docs/BE-Tasklist.md` | Menambah status hardening dan hasil test emulator. |
| `BACKEND_CHANGELOG.md` | Mendokumentasikan perubahan, hasil, dan risiko tersisa. |

### Hasil Pengujian Wajib

- Pasien mengubah payment.status menjadi paid: **DENY**, HTTP 403.
- Pasien mengubah payment_summary.status menjadi paid: **DENY**, HTTP 403.
- Pasien mengganti QRIS proof setelah payment paid: **DENY**, HTTP 403.
- Pasien mengunggah/mengganti QRIS proof sebelum paid: **ALLOW**, HTTP 200.
- Admin memverifikasi QRIS: **ALLOW**, HTTP 200.
- Staff ditugaskan mengonfirmasi COD: **ALLOW**, HTTP 200.
- Kurir ditugaskan mengonfirmasi COD: **ALLOW**, HTTP 200.
- Staff/kurir tidak ditugaskan: **DENY**, HTTP 403.

Validasi lain:
- Pasien tetap dapat membuat dan membaca payment miliknya.
- Pasien ditolak membaca payment milik pasien lain.
- Pasien ditolak mengubah nominal payment.

### Perintah Pengujian

```powershell
cd functions
npm run lint
npm run build
npm run test:payment-rules
```

### Risiko yang Masih Tersisa

- Nominal payment belum divalidasi terhadap `pricing.grand_total` oleh Rules.
- Belum ada uniqueness/idempotency satu payment aktif per booking.
- Payment dan booking belum ditulis dalam satu transaksi atomik.
- Status `failed` belum memiliki alur aplikasi yang lengkap.
- `paid_at` internal belum divalidasi sebagai tipe timestamp; test emulator memakai string dummy.
- Rules belum membatasi admin/staff mengubah payment_summary atau payment ke kondisi transaksi yang konsisten.
- QRIS tetap verifikasi manual; belum ada gateway, webhook, atau sandbox provider.

### Pembatasan Pelaksanaan

- Tidak ada seed-live dijalankan.
- Tidak ada data live diubah.
- Tidak ada deploy Rules dilakukan.
- Tidak ada Blaze/billing diaktifkan.
- Tidak ada transaksi pembayaran sungguhan dilakukan.

## Hardening Harga Booking Non-Farmasi (12 Desember 2026)

### Tujuan

Mencegah pasien memanipulasi harga paket pada pembuatan booking non-farmasi melalui Flutter atau Firestore SDK.

### Perubahan Rules Lokal

Ditambahkan `isValidNonFarmasiBookingCreate()` pada `firestore.rules` yang:

- Membaca `service_packages/{packageId}` melalui `get()`/`exists`.
- Menolak package yang tidak ditemukan.
- Menolak package dengan `is_active != true`.
- Memastikan `package.category_id == booking.category_id`.
- Menolak package kategori `farmasi`.
- Memastikan `pricing.service_subtotal == base_price`.
- Memastikan `pricing.delivery_fee == 0`.
- Memastikan `pricing.discount_amount == 0`.
- Memastikan `pricing.grand_total == pricing.service_subtotal`.
- Tetap mengizinkan status awal non-farmasi:
  - `pending_verification`
  - `waiting_payment`
  - `searching_staff`

Cabang farmasi lama dipertahankan, tetapi sekarang juga memastikan package exists, aktif, dan kategorinya farmasi.

### File yang Diubah

| File | Perubahan |
| --- | --- |
| `firestore.rules` | Menambah validator package/harga booking non-farmasi. |
| `functions/src/bookingPriceRulesTest.ts` | Menambah test emulator package, kategori, subtotal, ongkir, diskon, grand_total, status, dan farmasi. |
| `functions/package.json` | Menambah script `test:booking-price-rules`. |
| `docs/BE-Tasklist.md` | Menambah status hardening harga tahap pertama. |
| `BACKEND_CHANGELOG.md` | Mendokumentasikan implementasi, test, dan dampak sementara. |

### Hasil Emulator

- Active package matching price: ALLOW.
- Pending_verification status: ALLOW.
- Waiting_payment status: ALLOW.
- Missing package: DENY.
- Inactive package: DENY.
- Category mismatch: DENY.
- Subtotal lower/higher than base_price: DENY.
- Delivery fee nonzero: DENY.
- Discount amount nonzero: DENY.
- Wrong grand_total: DENY.
- Non-farmasi rule dengan package farmasi/kategori mismatch: DENY.
- Valid farmasi package: ALLOW.

### Validasi

- `npm run lint`: lulus.
- `npm run build`: lulus.
- `flutter analyze`: no issues.
- `npm run test:booking-price-rules`: lulus semua skenario.
- Firebase Rules dry-run compile: lulus dan tidak ada deployment.

### Dampak Alur

- Booking non-farmasi tanpa promo tetap berfungsi jika subtotal sama dengan base_price.
- Booking non-farmasi dengan promo yang menghasilkan discount_amount nonzero sementara ditolak pada tahap ini.
- Booking farmasi tetap memakai cabang asal dan dapat diteruskan untuk package farmasi aktif.
- Tidak ada perubahan UI, promo, ongkir, payment, atau payment document.

### Risiko yang Masih Tersisa

- `discountAmount` promo belum divalidasi.
- Ongkir belum divalidasi terhadap jarak dan tarif global.
- Pharmacy pricing belum diubah.
- Payment document belum divalidasi.
- Booking/payment atomik belum diimplementasikan.

### Batas Pelaksanaan

- Tidak ada deployment live.
- Tidak ada perubahan data live.
- Tidak ada seed dijalankan.
- Tidak ada Blaze/billing diaktifkan.

## Tahap 1A — COD Courier Searching Staff Compatibility

### Tujuan

Mengizinkan courier yang ditugaskan memperbarui `payment_summary` COD pada booking farmasi berstatus `searching_staff` tanpa membuka akses kepada courier lain atau perubahan field booking yang tidak berkaitan.

### File yang Berubah

| File | Perubahan |
| --- | --- |
| `firestore.rules` | Menambahkan validator khusus `isValidAssignedCourierSearchingPaymentSummaryUpdate(bookingId)` dan menghubungkannya dengan update booking. |
| `functions/src/paymentRulesTest.ts` | Menambahkan fixture booking/courier `searching_staff` serta skenario assigned, unassigned, cancelled, dan batch COD. |

### Ringkasan Perubahan

- Validator hanya berlaku untuk role `courier` aktif.
- Booking harus berstatus `searching_staff`, kategori `farmasi`, dan `courier_uid` harus sama dengan UID login.
- Field yang dapat berubah dibatasi hanya `payment_summary` dan `updated_at`.
- Payment_summary baru harus berstatus `paid` dan method `cod`.
- Paid-state dan cancelled-booking guard tetap dipertahankan.

### Pengujian yang Dijalankan

- `npm run lint`: lulus.
- `npm run build`: lulus.
- `npm run test:payment-rules` pada Firebase Emulator Auth dan Firestore: lulus.

### Hasil Pengujian

- Assigned courier dapat mengubah payment_summary pada searching_staff: ALLOW.
- Unassigned courier ditolak.
- Courier ditolak mengubah field booking yang tidak relevan.
- Booking cancelled ditolak.
- Batch COD payment plus payment_summary lulus.
- Courier tidak dapat mengonfirmasi payment yang sudah paid.

### Batasan dan Pekerjaan Lanjutan

- Pengujian ini dilakukan pada Firebase Emulator, bukan production/live.
- Tidak ada deployment Rules atau perubahan live.
- Compatibility tetap bergantung pada payment payment document yang sesuai dengan booking.

## Tahap 2A — Pharmacy Payment Lock

### Tujuan

Mencegah pharmacist mengubah item atau grand_total setelah pembayaran farmasi berstatus paid.

### File yang Berubah

| File | Perubahan |
| --- | --- |
| `firestore.rules` | Menambahkan guard pada update pricing pharmacist dan write subcollection `pharmacy_items`. |
| `functions/src/paymentRulesTest.ts` | Menambahkan fixture booking/payment farmasi unpaid dan paid serta skenario item/grand_total. |
| `functions/src/firestoreRulesTest.ts` | Melengkapi fixture pharmacy booking dengan `payment_summary` supaya mencerminkan struktur aplikasi. |

### Ringkasan Perubahan

- Pharmacist dapat mengubah pharmacy items dan pricing sebelum payment/summary paid.
- `isValidPharmacistBookingUpdate()` menolak perubahan field `pricing` jika payment_summary sudah paid.
- Subcollection `pharmacy_items` hanya dapat ditulis oleh pharmacist untuk booking farmasi yang belum paid.
- Pemeriksaan payment deterministik `payments/{bookingId}` ditambahkan sebagai lapisan tambahan.
- Admin tetap dapat mengelola subcollection melalui izin admin yang sudah ada.

### Pengujian yang Dijalankan

- `npm run lint`: lulus.
- `npm run build`: lulus.
- `npm run test:payment-rules` pada Firebase Emulator Auth dan Firestore: lulus.
- `npm run test:rules` pada Firebase Emulator Auth dan Firestore: lulus.

### Hasil Pengujian

- Pharmacist mengubah pharmacy item sebelum paid: ALLOW.
- Pharmacist mengubah grand_total sebelum paid: ALLOW.
- Pharmacist mengubah pharmacy item setelah paid: DENY.
- Pharmacist mengubah grand_total setelah paid: DENY.
- Patient tidak dapat menulis pharmacy item: DENY.

### Batasan dan Pekerjaan Lanjutan

- Pengujian dilakukan pada Emulator, bukan production/live.
- Lock bergantung pada konsistensi `payment_summary` dan payment deterministik.
- Validasi quantity × unit_price, subtotal, dan nominal payment terhadap grand_total masih menunggu pekerjaan lanjutan.

## Tahap 2C — Payment Integrity Eva

### Tujuan

Menggunakan satu payment document deterministik berdasarkan booking, menjaga konsistensi payment dan payment_summary dalam satu batch, serta memperkuat anti-rollback dan relasi booking-payment untuk staff, courier, dan admin.

### File yang Berubah

| File | Perubahan |
| --- | --- |
| `lib/features/staff/data/firestore_staff_task_repository.dart` | COD staff kini menggunakan `payments/{bookingId}` dan satu `WriteBatch` untuk payment serta payment_summary. |
| `lib/features/pharmacist/data/firestore_pharmacist_repository.dart` | COD courier kini menggunakan `payments/{bookingId}` dan satu `WriteBatch` untuk payment serta payment_summary. |
| `lib/features/admin/data/firestore_admin_repository.dart` | Verifikasi QRIS admin kini menggunakan `payments/{bookingId}` dan satu `WriteBatch` untuk payment serta payment_summary. |
| `firestore.rules` | Menambahkan relasi payment-booking ID, validasi batch dengan `getAfter()`, anti-rollback, dan payment-summary guard. |
| `functions/src/paymentRulesTest.ts` | Menambahkan batch fixture dan skenario staff/courier/admin, mismatch ID, summary paid tanpa payment, rollback, dan pharmacy lock. |

### Ringkasan Perubahan

- Repository staff, courier, dan admin tidak lagi memakai query `payments` dengan `limit(1)`.
- Ketiga repository mengakses `payments/{bookingId}` secara langsung.
- Payment dan `bookings/{bookingId}.payment_summary` diperbarui dalam satu `WriteBatch`.
- Rules memastikan `paymentId == payment.booking_id`, owner booking/payment cocok, dan booking tidak cancelled.
- Rules COD hanya menerima payment unpaid dengan method cod dari staff/courier yang ditugaskan.
- Rules QRIS hanya menerima payment pending_verification dengan method qris oleh admin aktif.
- `getAfter()` digunakan untuk memastikan payment dan payment_summary berubah konsisten dalam batch.
- Payment paid tidak dapat kembali ke unpaid.
- Payment_summary paid tidak dapat kembali ke unpaid/pending_check pada jalur yang diuji.
- Pharmacy payment lock Tahap 2A dipertahankan.

### Pengujian yang Dijalankan

- `flutter analyze`: lulus tanpa issue.
- `npm run lint`: lulus.
- `npm run build`: lulus.
- `npm run test:payment-rules` pada Firebase Emulator Auth dan Firestore: lulus.
- `npm run test:rules` pada Firebase Emulator Auth dan Firestore: lulus.

### Hasil Pengujian

- Staff COD batch valid: ALLOW.
- Courier COD valid pada searching_staff: ALLOW.
- Admin QRIS batch valid: ALLOW.
- Staff/courier summary paid tanpa payment valid: DENY.
- Admin summary paid tanpa payment valid: DENY.
- Payment paid menjadi unpaid: DENY.
- Summary paid menjadi unpaid: DENY.
- Payment ID dan booking ID tidak cocok: DENY.
- Staff/courier tidak ditugaskan: DENY.
- Pharmacist item dan grand_total setelah paid: DENY.

### Batasan dan Pekerjaan Lanjutan

- Semua pengujian dilakukan pada Firebase Emulator, bukan production/live.
- Repository patient Rinanta belum memakai ID payment deterministik `payments/{bookingId}`.
- QRIS proof upload dan COD selection pada patient repository masih perlu disesuaikan.
- Validasi owner booking dan nominal terhadap `grand_total`, atomic create booking/payment, dan payment migration masih belum selesai.
- Existing payment dengan ID acak belum memiliki strategi migrasi.
- Tidak ada deployment Rules, live write, seed, atau pengaktifan Blaze.
