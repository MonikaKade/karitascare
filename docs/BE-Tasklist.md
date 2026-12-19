# Backend Tasklist (Firebase & Cloud Functions) — Karitas Home Care

**Proyek:** Aplikasi Layanan Kesehatan Rumah RS Karitas Weetabula  
**Tech Stack:** Firebase (Authentication, Cloud Firestore, Cloud Storage, Cloud Functions, FCM) — *SIMRS-Ready Architecture*  
**Panduan Penggunaan:** Ubah `- [ ]` menjadi `- [x]` setiap kali item pekerjaan selesai dibangun, di-deploy, dan sudah diuji.

> **Alur Kerja FE-First (Backend Menyesuaikan Frontend):**  
> Tim Frontend (**Zalfa** & **Fida**) membangun UI lebih dulu menggunakan model & *repository interface* yang mengacu pada `ERD.md`. Saat mengerjakan Backend, **Eva** dan **Rinanta** wajib menyesuaikan implementasi Firestore/Cloud Functions dengan:
> 1. Kontrak model & interface di folder `lib/features/*/domain/` dan `lib/features/*/data/`.
> 2. Daftar **Catatan Penyesuaian Saat Integrasi Backend** yang tercantum di tiap akhir fase pada [FE-Tasklist.md](FE-Tasklist.md) serta komentar `TODO(BE-Eva)` / `TODO(BE-Rinanta)` di kode Flutter.

---

## Pembagian Tugas & PIC Backend

| PIC | Fokus Utama | Fase yang Dikerjakan |
| :--- | :--- | :--- |
| **Rinanta** | Backend untuk seluruh bagian **FE Fida** (Auth Pasien, Profil & Alamat, Validasi Radius Tambolaka, Katalog & Promo Pasien, Booking & Upload Resep, Kalkulator Ongkir, Tracking Real-Time, Akses Rekam Medis Pasien) | **Fase 1** *(bersama Eva)*, **Fase 2**, **Fase 3**, **Fase 7** *(Security Rules & Testing sisi Pasien)* |
| **Eva** | Backend untuk seluruh bagian **FE Zalfa** (Auth & Role Internal RS, Manajemen Shift & Availability, Cloud Functions Auto-Matching Nakes & Kurir, Farmasi & Kurir Flow, Rekam Medis & Hasil Lab Upload, Admin Dashboard CRUD & Export SIMRS) | **Fase 1** *(bersama Rinanta)*, **Fase 4**, **Fase 5**, **Fase 6**, **Fase 7** *(Security Rules, Indexes & Testing sisi Internal/Admin)* |

---

## Ringkasan Progres per Fase

| Fase | Judul Fase | PIC | Status |
| :--- | :--- | :--- | :--- |
| Fase 1 | Setup Firebase Project, Skema Firestore & Seed Data Awal | **Rinanta & Eva** | **PARTIAL** *(Lokal/Emulator: **DONE** — Functions lint/build, `global_config` & `seed.ts` terverifikasi; Live: **BLOCKED** — Auth provider, Storage/Functions/FCM & Blaze Plan menunggu)* |
| Fase 2 | Layanan Backend Autentikasi, Profil, Lokasi & Katalog (Sisi Pasien) | **Rinanta** | Selesai di Kode *(Auth OTP, FCM token, Profil, Alamat & Radius, Katalog, Promo & Rekam Medis)* |
| Fase 3 | Layanan Backend Booking, Ongkir, Promo, Pembayaran & Tracking (Sisi Pasien) | **Rinanta** | Selesai di Kode *(`claimPromo` Cloud Function, Booking Alur A & B, Upload Resep & Bukti QRIS, Real-Time Stream)* |
| Fase 4 | Layanan Backend Shift, Auto-Matching & Notifikasi FCM (Sisi Internal RS) | **Eva** | **DONE** *(Lokal/Emulator)* / **PENDING LIVE** *(Auth internal, `autoAssignStaff`, `autoAssignCourier`, `resetDailyTaskCounts`, `onBookingStatusChanged` lulus `flutter test` & Emulator; deploy Blaze & uji FCM HP fisik menunggu)* |
| Fase 5 | Layanan Backend Operasional Petugas Lapangan, Farmasi & Kurir | **Eva** | **DONE** *(Lokal/Emulator)* / **PENDING LIVE** *(Repository Firestore/Storage, COD atomik, `medical_records` & UI wiring lulus `flutter test` 83/83 & Emulator; uji Firebase Live menunggu)* |
| Fase 6 | Layanan Backend Admin Dashboard, Master Data & Export SIMRS | **Eva** | **DONE** *(Lokal/Emulator)* / **PENDING LIVE** *(`FirestoreAdminRepository`, `createInternalUser`, CSV & PDF export SIMRS lulus `flutter test` 83/83 & Emulator; uji Firebase Live menunggu)* |
| Fase 7 | Firestore Security Rules, Storage Rules, Composite Indexes & Pengujian | **Rinanta & Eva** | **DONE** *(Lokal/Emulator)* / **PENDING LIVE** *(Rules, 5 Indexes, `test:rules`, `test:storage-rules`, `test:booking-price-rules`, `test:payment-rules` & integration tests lulus 100%; deploy Live menunggu)* |

---

## Fase 1: Setup Firebase Project, Skema Firestore & Seed Data Awal
> **PIC:** **Rinanta** & **Eva**

### 1.1. Konfigurasi Firebase Project *(Rinanta & Eva)*
- [x] Buat & konfigurasi Firebase Project untuk **Karitas Home Care** (Android & iOS apps). *(App Android & iOS `com.karitasweetabula.karitascare` sudah didaftarkan ke `karitascare` via Firebase MCP; `firebase_options.dart`, `google-services.json`, `GoogleService-Info.plist`, plugin Gradle, dan `main.dart` sudah terpasang.)*
- [ ] Aktifkan **Firebase Authentication** (Provider: Email/Password dan Phone/OTP). *(Status: **BLOCKED** — Emulator Auth sudah aktif; aktivasi provider di Firebase Console Live menunggu akses/koordinasi tim.)*
- [ ] Aktifkan **Cloud Firestore**, **Firebase Storage**, **Cloud Functions** (Node.js/TypeScript), dan **Firebase Cloud Messaging (FCM)**. *(Status: **BLOCKED** — Firestore `(default)` sudah aktif. Project `karitascare` masih `Billing Enabled: No` — perlu upgrade ke **Blaze plan** oleh pemilik proyek sebelum deploy Cloud Functions ke produksi.)*
- [x] Setup project Cloud Functions (`functions/`) lengkap dengan linter & emulator suite untuk pengujian lokal. *(Status: **DONE** — ESLint, TypeScript `rootDir: src`, `firebase.json` emulators, serta `npm run lint` & `npm run build` lulus exit 0.)*

### 1.2. Inisialisasi Koleksi & Seed Data Awal *(Rinanta & Eva)*
- [x] Buat dokumen konfigurasi awal `system_settings/global_config` *(Eva)*: *(Status: **DONE** [Lokal/Emulator] / **PENDING LIVE** [Aset QRIS] — Sudah masuk ke Firestore live `karitascare` dan Emulator lokal; `hospital_qris_image_url` masih `""` menunggu upload gambar QRIS ke `/system_assets/`.)*
  - `hospital_name`: `"RS Karitas Weetabula"`
  - `hospital_address`: `"Jl. Bulgur No. 1 Kec. Tambolaka, Sumba Barat Daya, NTT"`
  - `hospital_coordinates` (`GeoPoint` RS Karitas Weetabula)
  - `max_service_radius_km`, `pharmacy_rate_per_km`, `emergency_phone` (`"0821-9982-6890"`), `info_phone` (`"0821-3271-4351"`), `hospital_qris_image_url`.
- [x] Seed koleksi `service_categories` untuk 4 pilar utama (`keperawatan`, `fisioterapi`, `farmasi`, `lab`) *(Rinanta)*. *(Ditambahkan ke `functions/src/seed.ts` -> `seedServiceCategories()`.)*
- [x] Seed koleksi `service_packages` sesuai daftar layanan resmi RS Karitas Weetabula (beserta `simrs_service_code`, `base_price`, dan `requires_prescription`) *(Rinanta)*. *(16 paket resmi ditambahkan ke `functions/src/seed.ts` -> `seedServicePackages()`; siap dijalankan via `npm run seed`.)*
- [ ] Seed akun uji coba untuk seluruh 7 role (`patient`, `admin`, `nurse`, `physiotherapist`, `lab_analyst`, `pharmacist`, `courier`) beserta contoh `staff_shifts` *(Eva)*. *(Status: **DONE** [Lokal/Emulator] / **BLOCKED** [Live] — `functions/src/seed.ts` selesai & berhasil di-seed ke Emulator lokal; seed Live melalui `functions/seed-live.ps1` membutuhkan kredensial `GOOGLE_APPLICATION_CREDENTIALS`.)*

---

## Fase 2: Layanan Backend Autentikasi, Profil, Lokasi & Katalog (Sisi Pasien)
> **PIC:** **Rinanta** *(Mendukung FE Fida)*

### 2.1. Autentikasi & Manajemen Akun Pasien
- [x] Service/Repository Auth Pasien: registrasi Email/Password & verifikasi No. HP (OTP), otomatis membuat dokumen di koleksi `users/{uid}` dengan `role: "patient"` dan `is_active: true`. *(Selesai di `PatientAuthService`: `verifyPhoneNumber`, `verifyPhoneOtp`, `registerPatient`, `signInWithEmail`.)*
- [x] Penyimpanan & pembaruan `fcm_token` pada `users/{uid}` saat pasien login atau token diperbarui. *(`syncFcmToken` & `listenFcmTokenRefresh` di `PatientAuthService`, terhubung ke `PatientPortal`.)*
- [x] Service baca & update profil pasien (`full_name`, `phone_number`, `birth_date`, `gender`, `no_rm_rs` opsional). *(`PatientPortalRepository.profile()` & `updateProfile()` + UI edit profil di `PatientPortal`.)*

### 2.2. Manajemen Alamat Pasien & Validasi Radius Tambolaka
- [x] CRUD sub-koleksi `users/{uid}/addresses` (`label`, `full_address`, `district`, `coordinates` GeoPoint, `distance_from_rs_km`, `is_primary`). *(`watchAddresses`, `saveAddress`, `setPrimaryAddress`, `deleteAddress` di `PatientPortalRepository`.)*
- [x] Fungsi/Helper kalkulasi jarak (Haversine / rute) antara `coordinates` pasien dengan `hospital_coordinates` di `system_settings/global_config`. *(`distanceKm` di `patient_models.dart` & `saveAddress`.)*
- [x] Validasi wilayah layanan: cek apakah `distance_from_rs_km <= max_service_radius_km` (sekitar Kec. Kota Tambolaka). *(`isWithinServiceRadius` & validasi di `createBooking` + `_LiveBookingForm`.)*

### 2.3. Read Data Katalog, Pengaturan Publik & Rekam Medis Pasien
- [x] Service/Stream baca `service_categories` (aktif) dan `service_packages` berdasarkan `category_id`. *(`watchCategories` & `packages` di `PatientPortalRepository`.)*
- [x] Service baca `system_settings/global_config` untuk nomor darurat (`emergency_phone`), nomor info, tarif ongkir per km, dan URL QRIS RS. *(`loadGlobalConfig` & `watchGlobalConfig` di `PatientPortalRepository`.)*
- [x] Service/Query baca daftar promo aktif (`promos` where `is_active == true`, dalam rentang `valid_from`–`valid_until`, `used_count < quota`). *(`watchActivePromos` di `PatientPortalRepository`.)*
- [x] Service baca & unduh `medical_records` milik pasien (`where patient_uid == currentUid`) termasuk akses download URL file hasil lab di Storage (`/lab_results/{patient_uid}/{booking_id}/`). *(`patientDocuments('medical_records')` + viewer lampiran di `PatientPortal`.)*

---

## Fase 3: Layanan Backend Booking, Ongkir, Promo, Pembayaran & Tracking (Sisi Pasien)
> **PIC:** **Rinanta** *(Mendukung FE Fida)*

### 3.1. Pembuatan Pesanan (*Booking Creation*) & Upload Dokumen
- [x] Generator `booking_number` unik & ramah pengguna (format: `KHC-YYYYMMDD-XXX`). *(`generateBookingNumber` di `patient_models.dart`.)*
- [x] Service upload foto resep/surat pengantar dokter ke Firebase Storage path `/prescriptions/{patient_uid}/{booking_id}/{filename}`. *(`uploadPrescription` di `PatientPortalRepository`.)*
- [x] Service pembuatan dokumen `bookings/{booking_id}` (Alur A: Keperawatan, Fisioterapi, Home Lab): *(`createBooking` di `PatientPortalRepository` + `_LiveBookingForm` / `_LiveCheckoutPage`.)*
  - Menyimpan `patient_snapshot`, `address_snapshot`, `category_id`, `package_id`, `scheduled_at`, `patient_notes`, `prescription_url`, `pricing`, `payment_summary`, dan `is_exported_to_simrs: false`.
  - Penentuan status awal: `"pending_verification"` (jika butuh verifikasi resep) atau `"waiting_payment"` / `"searching_staff"` sesuai alur.
- [x] Service pembuatan dokumen `bookings/{booking_id}` (Alur B: Home Farmasi): *(`createBooking` untuk kategori `farmasi`.)*
  - Menyimpan `pharmacy_patient_type` (`"otc"`, `"prb_kronis"`, `"umum"`, `"asuransi"`, `"perusahaan"`).
  - Kalkulasi otomatis `delivery_fee = ceil(distance_from_rs_km) * pharmacy_rate_per_km`.
  - Status awal `"pending_verification"` menunggu Petugas Farmasi menginput rincian harga obat.

### 3.2. Klaim Voucher Promo & Pembayaran (Pasien)
- [x] Fungsi validasi & klaim promo (Cloud Function / Firestore Transaction): cek `min_transaction`, `applicable_categories`, masa berlaku, dan increment `used_count` secara atomik agar tidak melebihi `quota`. *(Cloud Function `claimPromo` di `functions/src/promos.ts` + `PatientPortalRepository.claimPromo`.)*
- [x] Pembuatan dokumen transaksi di koleksi `payments/{payment_id}` untuk metode **COD** (`status: "unpaid"`) maupun **QRIS** (`status: "pending_verification"`). *(`createPayment` & `selectCodPaymentForBooking` di `PatientPortalRepository`.)*
- [x] Service upload bukti pembayaran QRIS ke Firebase Storage path `/payment_proofs/{patient_uid}/{booking_id}/{filename}` dan update `qris_proof_url` di `payments` & `payment_summary` di `bookings`. *(`uploadPaymentProof` & `submitQrisPaymentProof` di `PatientPortalRepository` + `_LivePaymentPage`.)*

### 3.3. Pelacakan Real-Time & Notifikasi Pasien
- [x] Stream listener `bookings` milik pasien (`patient_uid == currentUid`, diurutkan `created_at DESC`) untuk pembaruan status `< 2 detik`. *(`patientDocuments('bookings')` & `booking(id)` di `PatientPortalRepository`.)*
- [x] Penanganan listener notifikasi FCM pada sisi aplikasi pasien untuk setiap perubahan status pesanan dan terbitnya hasil lab. *(`FirebaseMessaging.onMessage`, `onMessageOpenedApp`, `getInitialMessage` di `PatientPortal`.)*

---

## Fase 4: Layanan Backend Shift, Auto-Matching & Notifikasi FCM (Sisi Internal RS)
> **PIC:** **Eva** *(Mendukung FE Zalfa)*

### 4.1. Manajemen Akun, Shift & Ketersediaan Petugas
- [x] Service Auth & Role Verification untuk 6 role internal (`admin`, `nurse`, `physiotherapist`, `lab_analyst`, `pharmacist`, `courier`), termasuk validasi `is_active == true`. *(Status: **DONE** [Lokal/Emulator] / **PENDING LIVE** — Firebase Auth, baca `users/{uid}`, validasi role/status aktif, sinkronisasi `fcm_token`, dan login internal tersedia di `lib/core/auth/auth_session.dart`; teruji lewat `flutter analyze` & `flutter test` [83/83 passed]. Deployment & uji Live Auth belum dilakukan.)*
- [x] Service toggle `availability_status` (`"available"`, `"busy"`, `"offline"`) pada `users/{uid}` untuk petugas lapangan & kurir. *(Sudah diimplementasikan di `FirestoreStaffTaskRepository` & `StaffTaskController`.)*
- [x] Service/Query baca jadwal `staff_shifts` milik petugas yang sedang login (`staff_uid == currentUid`). *(Sudah diimplementasikan di `FirestoreStaffTaskRepository.watchMyShifts()`.)*

### 4.2. Cloud Functions: Auto-Matching Petugas & Kurir
- [x] **Cloud Function `autoAssignStaff`** (dipicu saat status booking berubah menjadi `"searching_staff"` untuk Keperawatan, Fisioterapi, dan Home Lab): *(Status: **DONE** [Lokal/Emulator] / **PENDING LIVE** — Kode selesai di `functions/src/autoAssign.ts` & lulus `npm run test:integration`; deploy ke Firebase Live menunggu Blaze Plan.)*
  - [x] Cek `required_staff_role` dari kategori layanan.
  - [x] Query `staff_shifts` berdasarkan `staff_role`, `day_of_week`, jam `scheduled_at` berada dalam `start_time`–`end_time`, dan `is_active == true`.
  - [x] Filter `users` dengan `availability_status == "available"`, `is_active == true`, dan urutkan berdasarkan `active_task_count_today ASC` (*least-loaded*).
  - [x] Update `bookings/{booking_id}` (`assigned_staff_uid`, `assigned_staff_name`, `status: "assigned"`) dan increment `active_task_count_today` secara atomik.
- [x] **Cloud Function `autoAssignCourier`** (khusus Home Farmasi, dipicu saat Petugas Farmasi menandai paket siap dikirim): *(Status: **DONE** [Lokal/Emulator] / **PENDING LIVE** — Kode `onCall` selesai di `functions/src/autoAssign.ts`, terhubung ke `FirestorePharmacistRepository`, dan lulus `npm run test:integration` serta `npm run test:auto-assign-courier`; deploy ke Firebase Live menunggu Blaze Plan.)*
  - [x] Cari `users` dengan `role == "courier"`, memiliki shift aktif, `availability_status == "available"`, `active_task_count_today ASC`.
  - [x] Update `courier_uid`, `courier_name`, dan status pengantaran pada `bookings/{booking_id}`.
- [x] **Scheduled Cloud Function (Cron Harian)** untuk mereset `active_task_count_today` menjadi `0` setiap pergantian hari (00:00 WITA). *(Status: **DONE** [Lokal/Emulator] / **PENDING LIVE** — Kode `resetDailyTaskCounts` dengan `timeZone: "Asia/Makassar"` selesai & terload di Emulator; deploy menunggu Blaze Plan.)*

### 4.3. Cloud Functions: Trigger Notifikasi Push (FCM)
- [x] Kirim notifikasi FCM ke **Petugas/Kurir** saat mendapat penugasan baru (`assigned`) atau ada pesanan farmasi baru untuk diverifikasi. *(Status: **DONE** [Lokal/Mock] / **PENDING LIVE** — Kode selesai di `functions/src/notifications.ts` -> `onBookingStatusChanged` & lulus `npm run test:notifications`; verifikasi FCM pada HP fisik menunggu deploy Blaze.)*
- [x] Kirim notifikasi FCM ke **Pasien** di setiap perubahan status (`assigned`, `on_the_way`, `in_progress`, `completed`, serta saat tagihan farmasi siap dibayar atau hasil lab terbit).
- [x] Kirim notifikasi FCM ke **Admin** saat ada resep baru atau bukti bayar QRIS yang butuh verifikasi.

---

## Fase 5: Layanan Backend Operasional Petugas Lapangan, Farmasi & Kurir
> **PIC:** **Eva** *(Mendukung FE Zalfa)*

### 5.1. Operasional Petugas Lapangan (`nurse`, `physiotherapist`, `lab_analyst`)
- [x] Stream daftar tugas aktif & riwayat (`bookings` where `assigned_staff_uid == currentUid`). *(Selesai di `FirestoreStaffTaskRepository`.)*
- [x] Service update status kunjungan (`assigned` → `on_the_way` → `in_progress` → `completed`) disertai pembaruan `updated_at`.
- [x] Service konfirmasi terima pembayaran tunai (COD) oleh petugas lapangan: update `payments` (`status: "paid"`, `collected_by_uid`, `paid_at`) dan `bookings.payment_summary.status = "paid"`.

### 5.2. Rekam Tindakan Medis & Hasil Lab (`medical_records`)
- [x] Service upload lampiran dokumentasi klinis (`/clinical_attachments/{patient_uid}/{booking_id}/{file}`) untuk Perawat/Fisioterapis. *(Terhubung dengan `FilePicker` di `medical_record_form_sheet.dart`.)*
- [x] Service upload file hasil lab PDF/JPG (`/lab_results/{patient_uid}/{booking_id}/{filename}`) untuk Analis Lab.
- [x] Service simpan dokumen `medical_records/{record_id}` (`booking_id`, `patient_uid`, `no_rm_rs`, `staff_uid`, `staff_name`, `record_type`, `vital_signs`, `clinical_notes`, `attachment_urls`, `created_at`).

### 5.3. Operasional Petugas Farmasi (`pharmacist`) & Kurir (`courier`)
- [x] Stream antrean pesanan Home Farmasi untuk `pharmacist`. *(Selesai di `FirestorePharmacistRepository`.)*
- [x] Service verifikasi resep farmasi & CRUD sub-koleksi `bookings/{booking_id}/pharmacy_items` (`item_name`, `quantity`, `unit`, `unit_price`, `subtotal`).
- [x] Kalkulasi otomatis `pricing.service_subtotal` & `pricing.grand_total` saat farmasi mengirim tagihan, lalu ubah status booking ke `"waiting_payment"`.
- [x] Service trigger penyiapan selesai oleh farmasi untuk memanggil `autoAssignCourier`.
- [x] Stream daftar tugas pengantaran untuk `courier` (`courier_uid == currentUid`), update status pengantaran, dan konfirmasi pembayaran COD oleh kurir.

> **Catatan Progres Eva (Fase 5):** Seluruh `TODO(BE-Eva)` pada `StaffTaskController`, `FirestoreStaffTaskRepository`, `FirestorePharmacistRepository`, `medical_record_form_sheet.dart`, dan `staff_task_detail_screen.dart` (Google Maps via `url_launcher`) sudah diimplementasikan dan lulus `flutter analyze`, `flutter test` (83/83 passed), `test:medical-records-e2e`, `test:medical-records-latest`, serta `test:payment-rules` (**DONE** Lokal/Emulator; **PENDING LIVE** untuk pengujian pada Firebase Live & APK perangkat nyata).

> **Kontrak FE yang Sudah Tersedia untuk Fase 4 & 5 (FE Zalfa):**
> - **Auth & Role (`lib/core/auth/`):** `UserRole.firestoreValue` menggunakan `"patient"`, `"admin"`, `"nurse"`, `"physiotherapist"`, `"lab_analyst"`, `"pharmacist"`, `"courier"`; session dihubungkan ke `AuthSessionNotifier`.
> - **Petugas Lapangan (`lib/features/staff/data/staff_task_repository.dart`):** Penuhi seluruh `TODO(BE-Eva)` pada `StaffTaskController` (`users.availability_status`, `staff_shifts`, `bookings`, `payments`, `medical_records`, dan Firebase Storage `/clinical_attachments/` serta `/lab_results/`).
> - **Farmasi & Kurir (`lib/features/pharmacist/data/pharmacist_repository.dart`):** Buat implementasi `FirestorePharmacistRepository` dari kontrak `PharmacistRepository` (mendukung status `pending_verification`, `waiting_payment`, `ready_to_pack`, `searching_staff`, `on_the_way`, `completed`, `cancelled` serta sub-koleksi `pharmacy_items`).

---

## Fase 6: Layanan Backend Admin Dashboard, Master Data & Export SIMRS
> **PIC:** **Eva** *(Mendukung FE Zalfa)*

### 6.1. Verifikasi, Monitoring & Penugasan Manual
- [x] Stream seluruh `bookings` dengan dukungan filter status, kategori, tanggal, dan pencarian nomor pesanan. *(Selesai di `FirestoreAdminRepository.watchOrders()`.)*
- [x] Service verifikasi dokumen medis (`is_prescription_verified`, `verified_by_uid`) dan pembaruan status booking ke `"searching_staff"` atau `"waiting_payment"`.
- [x] Service verifikasi pembayaran QRIS oleh Admin (`payments.status = "paid"`, `collected_by_uid = adminUid`, `paid_at`) dan update `bookings.payment_summary.status = "paid"`.
- [x] Service penugasan manual (*manual override*) petugas/kurir jika diperlukan oleh Admin.

### 6.2. Manajemen Master Data, Tarif, Promo & Shift
- [x] CRUD `service_categories` & `service_packages` (termasuk `simrs_service_code`, `base_price`, `requires_prescription`).
- [x] Service update `system_settings/global_config` (`pharmacy_rate_per_km`, `max_service_radius_km`, `hospital_coordinates`, `emergency_phone`, `hospital_qris_image_url`).
- [x] CRUD `promos` (kode promo, tipe & nilai diskon, `min_transaction`, `quota`, `valid_from`, `valid_until`, `is_active`).
- [x] CRUD akun petugas internal (`users` dengan role staff) dan manajemen jadwal `staff_shifts`. *(Catatan: CRUD `staff_shifts` selesai; UI `createInternalStaff` tersedia di `admin_shifts_screen.dart` [teruji widget test `test/admin_shifts_create_staff_test.dart`] dan terhubung melalui `AdminController` & `FirestoreAdminRepository` ke callable `createInternalUser` yang sudah lulus pengujian Firebase Emulator.)*

### 6.3. Generator Laporan & Export Data SIMRS
- [x] Query agregasi data kunjungan selesai (`bookings` + `medical_records` + `service_packages`) berdasarkan rentang tanggal dan status `is_exported_to_simrs`.
- [x] Generator file **CSV** & **PDF** rekapitulasi tindakan medis dan hasil lab yang memuat atribut standar SIMRS (`booking_number`, `no_rm_rs`, `simrs_service_code`, `clinical_notes`, `vital_signs`, `grand_total`). *(Status: **DONE** [Lokal/Emulator] / **PENDING LIVE** — Generator CSV & PDF tersedia di `AdminController`; `vital_signs` dipertahankan dari dokumen `medical_records` tanpa mengarang struktur; lulus `flutter test` 83/83 passed termasuk `admin_reports_export_test.dart`, `admin_reports_screen_export_test.dart`, dan `widget_test.dart`. Deployment/live export belum dilakukan.)*
- [x] Service batch update `is_exported_to_simrs = true` pada `bookings` setelah laporan berhasil diekspor Admin.

> **Kontrak FE yang Sudah Tersedia untuk Fase 6 (FE Zalfa):**
> - **Admin Repository (`lib/features/admin/data/admin_repository.dart`):** Buat implementasi `FirestoreAdminRepository` dari kontrak `AdminRepository` dan sambungkan seluruh `TODO(BE-Eva)` pada `AdminController` (`bookings`, `payments`, `service_packages`, `system_settings/global_config`, `promos`, `staff_shifts`, serta batch update `is_exported_to_simrs`).

---

## Fase 7: Firestore Security Rules, Storage Rules, Composite Indexes & Pengujian
> **PIC:** **Rinanta** (Rules & Pengujian sisi Pasien) & **Eva** (Rules sisi Staff/Admin, Composite Indexes & Pengujian Cloud Functions)

### 7.1. Firestore Security Rules
- [x] Rules `users` & `users/{uid}/addresses`: Pasien hanya boleh membaca/mengubah profil & alamat miliknya sendiri *(Rinanta)*; Admin boleh mengelola akun internal & Petugas hanya boleh update `availability_status` & `fcm_token` miliknya *(Eva)*. *(Sudah ditulis di `firestore.rules` & lolos validasi sintaks; perlu review & deploy.)*
- [x] Rules `service_categories`, `service_packages`, `promos`, `system_settings`: Semua user terautentikasi boleh membaca *(Rinanta)*; hanya `admin` yang boleh menulis/mengubah *(Eva)*.
- [x] Rules `staff_shifts`: Petugas boleh membaca shift miliknya, hanya `admin` yang boleh CRUD *(Eva)*.
- [x] Rules `bookings` & `pharmacy_items`: Pasien hanya bisa membuat & membaca `bookings` miliknya *(Rinanta)*; Petugas/Kurir hanya bisa membaca & update `bookings` yang ditugaskan kepadanya; Farmasi & Admin memiliki akses sesuai wewenang *(Eva)*.
- [x] Rules `payments` & `medical_records`: Pasien hanya bisa membaca data miliknya *(Rinanta)*; Nakes/Kurir/Admin hanya bisa menulis sesuai transaksi yang ditugaskan *(Eva)*.

### 7.2. Firebase Storage Security Rules
- [x] Rules `/prescriptions/{patient_uid}/...` dan `/payment_proofs/{patient_uid}/...`: hanya `patient_uid` pemilik yang dapat upload; dapat dibaca oleh pemilik, petugas terkait, dan `admin` *(Rinanta & Eva)*. *(Sudah ditulis di `storage.rules` & lolos validasi sintaks; perlu deploy.)*
- [x] Rules `/lab_results/{patient_uid}/...` dan `/clinical_attachments/{patient_uid}/...`: hanya petugas yang ditugaskan (`lab_analyst`/`nurse`/`physiotherapist`) atau `admin` yang dapat upload; hanya pasien pemilik, petugas terkait, dan `admin` yang dapat membaca *(Eva & Rinanta)*.

### 7.3. Composite Indexes & Pengujian Akhir
- [x] Buat 5 **Composite Indexes** wajib di Firestore Console (`firestore.indexes.json`) *(Eva)*: *(Sudah ditulis di `firestore.indexes.json`; siap di-deploy ke `karitascare`.)*
  1. `staff_shifts`: `staff_role (ASC)`, `day_of_week (ASC)`, `is_active (ASC)`.
  2. `users`: `role (ASC)`, `availability_status (ASC)`, `is_active (ASC)`, `active_task_count_today (ASC)`.
  3. `bookings` (Riwayat Pasien): `patient_uid (ASC)`, `created_at (DESC)`.
  4. `bookings` (Daftar Tugas Petugas): `assigned_staff_uid (ASC)`, `status (ASC)`, `scheduled_at (ASC)`.
  5. `bookings` (Daftar Pengantaran Kurir): `courier_uid (ASC)`, `status (ASC)`, `scheduled_at (ASC)`.
- [x] Pengujian unit/integrasi alur booking, kalkulasi ongkir & promo di sisi Pasien *(Rinanta)*. *(Unit test `test/patient_backend_test.dart` [9/9] & `test/fida_patient_flow_test.dart` [2/2] lulus; uji emulator/live menunggu environment Firebase Emulator/Blaze.)*
- [x] Pengujian Cloud Functions `autoAssignStaff`, `autoAssignCourier`, FCM trigger, dan export SIMRS *(Eva)*. *(Status: **DONE** [Lokal/Emulator] / **PENDING LIVE** — Lulus seluruh pemeriksaan lokal & Emulator: `flutter analyze`, `flutter test` [83/83 passed], `npm run lint`, `npm run build`, `test:rules`, `test:storage-rules`, `test:booking-price-rules`, `test:payment-rules`, `test:integration`, `test:medical-records-e2e`, `test:medical-records-latest`, `test:notifications`, dan `test:auto-assign-courier`. Deploy Rules/Indexes/Functions ke Firebase Live, verifikasi FCM pada HP fisik, serta build/uji APK final BELUM dilakukan dan menunggu Blaze Plan / koordinasi tim.)*

### 7.4. Pengujian dan Hardening Pembayaran
- **Tahap 1 - [EMULATOR TESTED]** Pasien ditolak mengubah `payments.status` menjadi `paid` melalui emulator.
- **Tahap 1 - [EMULATOR TESTED]** Pasien ditolak mengubah `bookings.payment_summary.status` menjadi `paid`.
- **Tahap 1 - [EMULATOR TESTED]** Pasien ditolak mengganti `qris_proof_url` setelah payment berstatus `paid`.
- **Tahap 1 - [EMULATOR TESTED]** Pasien tetap dapat mengunggah/mengganti bukti QRIS sebelum payment lunas.
- **Tahap 1 - [EMULATOR TESTED]** Admin dapat memverifikasi QRIS yang valid menjadi `paid`, dan staff/kurir yang ditugaskan dapat mengonfirmasi COD.
- **Tahap 1 - [EMULATOR TESTED]** Staff/kurir yang tidak ditugaskan ditolak mengonfirmasi COD.
- **Tahap 1 - [BLOCKED]** Nominal payment vs `pricing.grand_total`, satu payment per booking, status failed, dan atomic booking/payment masih menunggu implementasi pihak terkait.

#### Tahap 1A - COD Courier Compatibility
- **[DONE]** Courier yang ditugaskan pada booking farmasi berstatus `searching_staff` dapat memperbarui `payment_summary` COD menjadi `paid`.
- **[EMULATOR TESTED]** Courier tidak ditugaskan ditolak.
- **[EMULATOR TESTED]** Courier ditolak mengubah field booking yang tidak berkaitan atau memproses booking `cancelled`.
- Batas pengujian: batch payment dan payment_summary lulus pada Firebase Emulator; belum deployed ke production.

#### Tahap 2A - Pharmacy Payment Lock
- **[DONE]** Pharmacist dapat mengubah pharmacy items dan pricing ketika payment belum paid.
- **[DONE]** Pharmacist ditolak mengubah pharmacy items dan `pricing.grand_total` setelah payment_summary dan payment deterministik sudah paid.
- **[EMULATOR TESTED]** User tidak berwenang ditolak mengubah pharmacy items.
- Lock memakai `payment_summary.status` serta pemeriksaan payment deterministik pada `payments/{bookingId}`.

#### Tahap 2C - Payment Integrity Eva
- **[DONE]** Repository staff COD menggunakan `payments/{bookingId}` dan memperbarui payment serta `bookings/{bookingId}.payment_summary` dalam satu `WriteBatch`.
- **[DONE]** Repository courier COD menggunakan `payments/{bookingId}` dan memperbarui payment serta payment_summary dalam satu `WriteBatch`.
- **[DONE]** Repository admin QRIS menggunakan `payments/{bookingId}` dan memperbarui payment serta payment_summary dalam satu `WriteBatch`.
- **[EMULATOR TESTED]** Rules memakai relasi `payment.booking_id == documentId`, `booking.patient_uid`, status booking, role penugasan, dan `getAfter()` untuk memastikan batch payment/payment_summary konsisten.
- **[EMULATOR TESTED]** Payment paid tidak dapat kembali ke `unpaid`; payment_summary paid tidak dapat kembali ke `unpaid/pending_check`.
- **[EMULATOR TESTED]** Summary paid tanpa payment paid valid ditolak untuk staff, courier, dan admin.
- **[DONE - IN CODE]** Create & update payment pasien di `PatientPortalRepository` sudah memakai `payments/{bookingId}` dan `WriteBatch` atomik bersama `bookings/{bookingId}`.
- **[DONE - IN RULES]** `firestore.rules` (`isValidPatientPaymentCreate`) sudah memvalidasi `paymentId == booking_id`, owner booking (`getAfter`), `amount == pricing.grand_total`, dan status awal non-`paid` *(belum diuji di Firebase Emulator & belum di-deploy ke production)*.
- **[NOT STARTED]** Migrasi data payment lama yang masih memakai ID acak (jika sudah ada di environment live/dev).

---

## Catatan Tindak Lanjut Tim (Update Eva)
1. **Jalankan `flutterfire configure`** untuk mendaftarkan app Android/iOS ke project `karitascare` agar `main.dart` otomatis aktif dengan Firestore (bukan fallback mock).
2. **Sambungkan `AuthSessionNotifier` (`lib/core/auth/auth_session.dart`)** ke `FirebaseAuth` + `users/{uid}` (`role`, `is_active`, `fcm_token`) untuk menyelesaikan Fase 4.1.
3. **Upgrade `karitascare` ke Blaze Plan** sebelum deploy Cloud Functions (`npx -y firebase-tools@latest deploy --only functions`), lalu deploy Rules & Indexes (`npx -y firebase-tools@latest deploy --only firestore:rules,firestore:indexes,storage`).
4. **Menjalankan Emulator Lokal di Windows**: pastikan `JAVA_HOME` mengarah ke `C:\Program Files\Eclipse Adoptium\jdk-21.0.13.10002-hotspot` dan masuk `PATH`, jalankan `npx -y firebase-tools@latest emulators:start` di Terminal 1, lalu jalankan `npm run seed` (dengan `FIRESTORE_EMULATOR_HOST=127.0.0.1:8080` dan `FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099`) di Terminal 2.
5. **Sisa Pekerjaan Operasional / Live (Di luar kode lokal Eva):** aktivasi provider Auth Live & upload aset QRIS `/system_assets/`, upgrade `karitascare` ke Blaze Plan, deploy Cloud Functions/Rules/Indexes, jalankan `seed-live.ps1` dengan service account, verifikasi FCM pada HP fisik, serta build & uji APK final.
