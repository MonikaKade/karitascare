# Frontend Tasklist (Flutter) — Karitas Home Care

**Proyek:** Aplikasi Layanan Kesehatan Rumah RS Karitas Weetabula  
**Tech Stack:** Flutter (Android & iOS) — *Multi-Role Single App*  
**Panduan Penggunaan:** Ubah `- [ ]` menjadi `- [x]` setiap kali item pekerjaan selesai diimplementasikan dan sudah diuji tampilannya.

---

## Pembagian Tugas & PIC Frontend

| PIC | Fokus Utama | Fase yang Dikerjakan |
| :--- | :--- | :--- |
| **Fida** | UI/UX Sisi **Pasien & Keluarga**, Design System, Katalog 4 Pilar, Booking & Lokasi, Emergency 24 Jam | **Fase 1** *(bersama Zalfa)*, **Fase 2**, **Fase 3**, **Fase 4**, **Fase 8** *(integrasi sisi Pasien)* |
| **Zalfa** | UI/UX Sisi **Internal RS** (Perawat, Fisioterapis, Analis Lab, Farmasi, Kurir, Admin), Shift, Tindakan Medis, Dashboard Admin | **Fase 1** *(bersama Fida)*, **Fase 5**, **Fase 6**, **Fase 7**, **Fase 8** *(integrasi sisi Petugas & Admin)* |

---

## Ringkasan Progres per Fase

| Fase | Judul Fase | PIC | Status |
| :--- | :--- | :--- | :--- |
| Fase 1 | Setup Project, Design System & Autentikasi | **Fida & Zalfa** | Selesai (Fida & Zalfa) |
| Fase 2 | Beranda Pasien, Emergency 24 Jam & Katalog 4 Pilar | **Fida** | Selesai (UI & Mock — Menunggu Backend Rinanta & Integrasi Eva) |
| Fase 3 | Alur Booking, Peta Lokasi, Promo & Pembayaran (Pasien) | **Fida** | Selesai (UI & Mock — Menunggu Backend Rinanta & Integrasi Eva) |
| Fase 4 | Pelacakan Pesanan Real-Time, Rekam Medis & Profil Pasien | **Fida** | Selesai (UI & Mock — Menunggu Backend Rinanta & Integrasi Eva) |
| Fase 5 | Dashboard & Alur Kerja Petugas Lapangan (Perawat, Fisioterapis, Analis Lab) | **Zalfa** | Selesai (UI & Mock — Menunggu Integrasi BE Eva) |
| Fase 6 | Alur Kerja Petugas Farmasi & Pengantar Obat Internal RS (Kurir) | **Zalfa** | Selesai (UI & Mock — Menunggu Integrasi BE Eva) |
| Fase 7 | Dashboard Admin Home Care & Export Laporan SIMRS | **Zalfa** | Selesai (UI & Mock — Menunggu Integrasi BE Eva) |
| Fase 8 | Integrasi End-to-End, Polish UI/UX & Pengujian | **Fida & Zalfa** | Sedang Berjalan (UAT Lokal Fida & Zalfa Selesai — Menunggu Backend Rinanta & Integrasi Eva) |

---

## Fase 1: Setup Project, Design System & Autentikasi
> **PIC:** **Fida** (Design System, Komponen Reusable, UI Auth Pasien) & **Zalfa** (Role-Based Routing Internal RS & Shell Navigasi Staff/Admin)

### 1.1. Inisialisasi Project & Arsitektur Flutter *(Fida & Zalfa)*
- [x] Inisialisasi project Flutter (`karitascare`) dan struktur folder (*clean/feature-first architecture*: `core/`, `features/`, `shared/`).
- [x] Setup package utama (`firebase_core`, `firebase_auth`, `cloud_firestore`, `firebase_storage`, `firebase_messaging`, state management, routing, `geolocator`/maps, `url_launcher`, `image_picker`, `file_picker`).
- [x] Konfigurasi `flavors` / environment dan aset awal (logo RS Karitas Weetabula, ikon 4 pilar layanan).

### 1.2. Design System & Komponen UI Reusable *(Fida)*
- [x] Definisi palet warna resmi identitas visual RS Karitas Weetabula (`AppColors`: primary, secondary, semantic success/warning/error/emergency).
- [x] Definisi tipografi (`AppTextStyles`) dan spacing/radius constants (`AppSpacing`).
- [x] Komponen tombol reusable (`PrimaryButton`, `SecondaryButton`, `EmergencyButton` dengan aksen mencolok).
- [x] Komponen input form reusable (`CustomTextField`, `PhoneInputField`, `DateTimePickerField`, `ImageUploadBox`).
- [x] Komponen kartu reusable (`ServiceCategoryCard`, `ServicePackageCard`, `PromoBannerCard`, `StatusBadge`, `EmptyStateWidget`, `LoadingSkeleton`).

### 1.3. Autentikasi & Multi-Role Routing *(Fida & Zalfa)*
- [x] Splash Screen dengan pengecekan sesi login & auto-redirect berdasarkan `role` (`patient`, `admin`, `nurse`, `physiotherapist`, `lab_analyst`, `pharmacist`, `courier`) *(Fida & Zalfa)*.
- [x] Layar Login (Email/Password & Nomor HP OTP) *(Fida)*.
- [x] Layar Registrasi Akun Pasien (Nama lengkap, No. HP/WA, Email, Password, opsional `no_rm_rs`) *(Fida)*.
- [x] Layar Lupa Password / Verifikasi OTP *(Fida)*.
- [x] Router & Shell Bottom Navigation Bar khusus masing-masing role internal RS (Petugas Lapangan, Farmasi, Kurir, Admin) *(Zalfa)*.

---

## Fase 2: Beranda Pasien, Emergency 24 Jam & Katalog 4 Pilar
> **PIC:** **Fida**
> **Status:** UI & Mock selesai berdasarkan laporan UAT lokal Fida; integrasi aktual belum selesai.
> **Pembagian integrasi:** Rinanta menangani arsitektur Firebase, skema data, keamanan dan logika backend; Eva menangani koneksi Flutter–Firebase, repository, state management dan pengujian integrasi.

### 2.1. Layar Beranda Pasien (*Home Screen*)
- [x] Header sapaan pasien, pilihan alamat aktif saat ini, dan ikon notifikasi.
- [x] **Tombol Darurat Emergency 24 Jam** yang mencolok di halaman utama:
  - [x] Modal/Bottom Sheet pilihan aksi cepat: **Telepon Langsung (`0821-9982-6890`)** via `tel:` dan **Chat WhatsApp Darurat** via `wa.me/` tanpa melewati alur booking.
  - [x] Informasi nomor layanan/info RS (`0821-3271-4351`).
- [x] Section **4 Pilar Layanan Home Care** (Home Care Keperawatan, Home Fisioterapi, Home Farmasi, Home Lab).
- [x] Carousel / Banner **Promo & Diskon Aktif** (contoh: *Promo Bulan Maret - Diskon 5%*).
- [x] Widget ringkasan **Pesanan Berjalan** (*Active Booking Card*) di beranda untuk akses cepat status kunjungan.

### 2.2. Katalog Layanan & Detail Paket
- [x] Layar daftar paket **Home Care Keperawatan** (Perawatan Luka, Pasang/Lepas NGT & Kateter, Injeksi IM/IV, Cairan Infus & Vitamin, Pendampingan Ibu Pasca Melahirkan, Perawatan Bayi Baru Lahir, Perawatan Jenazah) lengkap dengan badge wajib/tidaknya resep.
- [x] Layar daftar paket **Home Fisioterapi** (Rehabilitasi Pasca Stroke, Fisioterapi Pasca Operasi, Cedera Otot & Sendi, Fisioterapi Lansia, Fisioterapi Anak) dengan keterangan wajib surat rujukan/pengantar.
- [x] Layar pilihan jenis **Home Farmasi** (Pembelian Obat & Alkes OTC, Pengiriman Obat Pasien PRB & Kronis, Pengiriman Obat Pasien Umum/Asuransi/Perusahaan).
- [x] Layar layanan **Home Lab** (Pengambilan Sampel di Rumah/Lokasi Pasien) dengan keterangan wajib formulir permintaan lab/pengantar dokter.
- [x] Layar Detail Paket Layanan (deskripsi cakupan tindakan, tarif dasar, persyaratan dokumen medis, dan tombol **Pesan Sekarang**).

> **Catatan Penyesuaian Backend & Integrasi (Rinanta & Eva):**
> 1. Finalisasi repository pasien (`lib/features/patient/data/`) untuk katalog `service_categories` dan `service_packages`, promo `promos`, alamat aktif dan ringkasan `bookings` berdasarkan UID pasien.
> 2. Sinkronkan nomor kontak, tarif dan informasi resmi RS dengan `system_settings/global_config`. Data demo bukan data resmi; promo, tarif dan pesanan aktual belum terverifikasi.
> 3. Uji tautan telepon dan WhatsApp pada perangkat mobile tanpa melakukan panggilan atau pengiriman pesan darurat yang tidak diperlukan.

---

## Fase 3: Alur Booking, Peta Lokasi, Promo & Pembayaran (Pasien)
> **PIC:** **Fida**
> **Status:** UI & Mock selesai berdasarkan laporan UAT lokal Fida; integrasi aktual belum selesai.
> **Pembagian integrasi:** Rinanta menangani arsitektur Firebase, skema data, keamanan dan logika backend; Eva menangani koneksi Flutter–Firebase, repository, state management dan pengujian integrasi.

### 3.1. Pemilihan Titik Lokasi & Validasi Radius
- [x] Layar daftar alamat tersimpan milik pasien & form tambah/edit alamat baru.
- [x] Integrasi **Pin Peta / GPS Picker** untuk menentukan koordinat (`latitude`, `longitude`) rumah pasien.
- [x] Tampilan indikator jarak dari RS Karitas Weetabula (Jl. Bulgur No. 1, Kec. Kota Tambolaka) dan pesan peringatan jika lokasi berada di luar radius jangkauan layanan.

### 3.2. Formulir Booking & Unggah Dokumen Medis
- [x] Form pemesanan Kunjungan (Keperawatan, Fisioterapi, Home Lab): pilih tanggal & jam kunjungan, input keluhan/catatan pasien.
- [x] Komponen unggah foto **Resep Dokter / Surat Pengantar / Form Lab** (kamera & galeri) dengan preview dan status wajib sesuai aturan paket.
- [x] Form pemesanan **Home Farmasi**: pilih kategori pasien (OTC / PRB & Kronis / Umum-Asuransi-Perusahaan), unggah foto resep (untuk non-OTC) atau input daftar kebutuhan obat/alkes OTC, serta tampilan estimasi ongkir otomatis (`ceil(jarak) × tarif_per_km`).

### 3.3. Promo, Ringkasan Checkout & Pembayaran
- [x] Halaman/Bottom Sheet daftar **Voucher Promo Aktif** dengan validasi syarat minimal transaksi, kategori berlaku, dan tombol klaim/pakai voucher.
- [x] Layar Ringkasan Checkout (rincian harga layanan/obat, ongkos kirim farmasi, potongan diskon promo, dan `grand_total`).
- [x] Layar khusus status menunggu input harga obat dari Petugas Farmasi (untuk alur Home Farmasi sebelum pembayaran).
- [x] Pilihan metode pembayaran:
  - [x] **Tunai di Tempat (COD)** dengan instruksi pembayaran ke petugas/kurir saat tiba.
  - [x] **QRIS** dengan tampilan gambar/kode QRIS RS Karitas Weetabula, nominal tagihan, dan form unggah bukti bayar QRIS (jika verifikasi manual).

> **Catatan Penyesuaian Backend & Integrasi (Rinanta & Eva):**
> 1. Integrasikan penyimpanan alamat, koordinat dan validasi radius dengan konfigurasi backend; validasi ulang jarak, tarif dan ongkir di server.
> 2. Sambungkan pembuatan booking dan status tagihan farmasi dengan `bookings` serta alur petugas farmasi.
> 3. Integrasikan unggah resep, surat pengantar, formulir lab dan bukti pembayaran dengan Firebase Storage dan aturan akses pasien.
> 4. Finalisasi validasi voucher dan perhitungan checkout di backend, serta transaksi COD/QRIS melalui `payments`. QRIS demo masih berupa placeholder; kode resmi dan verifikasi pembayaran belum terintegrasi.

---

## Fase 4: Pelacakan Pesanan Real-Time, Rekam Medis & Profil Pasien
> **PIC:** **Fida**
> **Status:** UI & Mock selesai berdasarkan laporan UAT lokal Fida; integrasi aktual belum selesai.
> **Pembagian integrasi:** Rinanta menangani arsitektur Firebase, skema data, keamanan dan logika backend; Eva menangani koneksi Flutter–Firebase, repository, state management dan pengujian integrasi.

### 4.1. Riwayat & Pelacakan Status Real-Time
- [x] Layar Daftar Pesanan Pasien (Tab *Aktif* dan Tab *Riwayat Selesai/Dibatalkan*).
- [x] Layar Detail Pesanan dengan **Timeline Status Real-Time** (`pending_verification` → `waiting_payment` → `searching_staff` → `assigned` → `on_the_way` → `in_progress` → `completed`).
- [x] Kartu informasi Petugas / Pengantar Obat RS yang ditugaskan (nama, peran, status ketersediaan/perjalanan).

### 4.2. Rekam Tindakan Medis & Hasil Lab
- [x] Layar Daftar Rekam Medis & Hasil Lab milik pasien.
- [x] Layar Detail Catatan Asuhan Keperawatan / Evaluasi Fisioterapi (tanda-tanda vital: tekanan darah, nadi, suhu, pernapasan, SpO2, serta catatan klinis).
- [x] Viewer & tombol **Unduh File Hasil Lab** (PDF / Gambar) dan dokumentasi medis.

### 4.3. Profil & Notifikasi Pasien
- [x] Layar Profil Pasien (edit nama, No. HP, tanggal lahir, jenis kelamin, opsional `no_rm_rs`, dan kelola alamat tersimpan).
- [x] Layar Pusat Notifikasi (riwayat push notification status pesanan, penugasan petugas, dan terbitnya hasil lab).

> **Catatan Penyesuaian Backend & Integrasi (Rinanta & Eva):**
> 1. Finalisasi stream `bookings` berdasarkan UID pasien, status real-time, dan informasi petugas yang ditugaskan.
> 2. Integrasikan `medical_records`, viewer/unduh PDF dan gambar dari Firebase Storage; lampiran yang diuji lokal menggunakan data demo; PDF aktual dan push notification belum terverifikasi.
> 3. Sambungkan penyimpanan profil serta alamat ke backend dan pastikan isolasi akses data antar pasien.
> 4. Finalisasi FCM, riwayat notifikasi dan deep-link detail pesanan bersama Rinanta (backend) dan Eva (integrasi).

---

## Fase 5: Dashboard & Alur Kerja Petugas Lapangan (Perawat, Fisioterapis, Analis Lab)
> **PIC:** **Zalfa**

### 5.1. Beranda Petugas & Manajemen Ketersediaan
- [x] Layar Beranda Petugas (`nurse`, `physiotherapist`, `lab_analyst`) dengan ringkasan jumlah tugas hari ini.
- [x] **Toggle Status Ketersediaan** (`Available` / `Busy` / `Offline`) yang mudah diakses di header/beranda.
- [x] Layar **Jadwal Shift Petugas** (melihat daftar shift aktif mingguan berdasarkan hari & jam kerja).

### 5.2. Daftar Tugas & Detail Kunjungan Lapangan
- [x] Layar Daftar Penugasan (Tab *Tugas Aktif* dan Tab *Riwayat Kunjungan*).
- [x] Layar Detail Tugas Kunjungan: data pasien (nama, No. RM jika ada, telepon), keluhan, foto resep/surat pengantar, paket tindakan, alamat lengkap + tombol **Buka di Peta/Maps** untuk navigasi.
- [x] Kontrol update status perjalanan/kunjungan bertahap:
  - [x] Perawat & Fisioterapis: *Menuju Lokasi (`on_the_way`)* → *Tiba / Tindakan Berlangsung (`in_progress`)* → *Selesai (`completed`)*.
  - [x] Analis Lab: *Menuju Lokasi* → *Sampel Diambil & Diproses di Lab RS (`in_progress`)* → *Hasil Terbit (`completed`)*.
- [x] Modal/Tombol **Konfirmasi Terima Pembayaran Tunai (COD)** jika metode bayar pasien adalah COD.

### 5.3. Form Catatan Tindakan Medis & Unggah Hasil Lab
- [x] Form **Catatan Asuhan Keperawatan** (khusus `nurse`): input tanda vital (`blood_pressure`, `heart_rate`, `temperature`, `respiratory_rate`, `spo2`), catatan tindakan, dan unggah foto dokumentasi klinis (misal perawatan luka).
- [x] Form **Evaluasi & Progres Fisioterapi** (khusus `physiotherapist`): input tanda vital, catatan evaluasi terapi, dan lampiran pendukung.
- [x] Form **Unggah Hasil Lab** (khusus `lab_analyst`): unggah file PDF/gambar hasil pemeriksaan laboratorium ke Storage dan input keterangan hasil lab.

> **Catatan Penyesuaian Saat Integrasi Backend (BE Eva):**
> 1. **Repository & Stream (`lib/features/staff/data/staff_task_repository.dart`):** Ganti data *in-memory mock* pada `StaffTaskController` dengan *Firestore Snapshot Listeners* dari `bookings` (`assigned_staff_uid == uid`), `staff_shifts` (`staff_uid == uid`), dan `users/{uid}` (`availability_status`, `str_sip_number`).
> 2. **Konfirmasi COD & Status (`StaffTaskController`):** Sambungkan `advanceTaskStatus` ke update `bookings/{bookingId}` (`status`, `updated_at`) dan `confirmCodPayment` ke transaksi update `payments/{paymentId}` (`status: "paid"`, `collected_by_uid`, `paid_at`) + `bookings/{bookingId}.payment_summary.status`.
> 3. **Upload File & Foto (`medical_record_form_sheet.dart`):** Tambahkan `image_picker` / `file_picker` untuk menggantikan tombol lampiran mock, lalu unggah ke Firebase Storage (`/clinical_attachments/{patient_uid}/{booking_id}/` untuk Perawat/Fisioterapis dan `/lab_results/{patient_uid}/{booking_id}/` untuk Analis Lab) sebelum menyimpan dokumen `medical_records`.
> 4. **Navigasi Peta & Viewer Resep (`staff_task_detail_screen.dart`):** Hubungkan tombol **Buka di Peta / Maps** dengan `url_launcher` menuju koordinat `latitude, longitude`, serta tambahkan pratinjau gambar dari `prescription_url` Firebase Storage.

---

## Fase 6: Alur Kerja Petugas Farmasi & Pengantar Obat Internal RS (Kurir)
> **PIC:** **Zalfa**

### 6.1. Antarmuka Petugas Farmasi (`pharmacist`)
- [x] Layar Beranda & Antrean Pesanan Home Farmasi (Filter: *Perlu Verifikasi*, *Menunggu Pembayaran*, *Siap Dikemas*).
- [x] Layar **Verifikasi Resep & Input Rincian Obat**:
  - [x] Viewer foto resep dokter / daftar permintaan OTC pasien.
  - [x] Form dinamis tambah/edit item obat (`item_name`, `quantity`, `unit`, `unit_price`, auto-hitung `subtotal`).
  - [x] Tombol *Konfirmasi Resep & Kirim Tagihan ke Pasien* atau *Tolak Resep* (dengan alasan).
- [x] Layar Penyiapan Paket Obat (setelah pembayaran terkonfirmasi) dengan tombol **Paket Siap — Cari Pengantar Obat RS** untuk memicu auto-matching kurir.

### 6.2. Antarmuka Pengantar Obat Internal RS (`courier`)
- [x] Layar Beranda Kurir RS dengan toggle status ketersediaan (`Available` / `Busy` / `Offline`) dan jadwal shift.
- [x] Layar Daftar Tugas Pengantaran Obat (alamat tujuan, jarak km, rincian item obat, status pembayaran COD/QRIS).
- [x] Detail Pengantaran dengan tombol navigasi peta ke alamat pasien, update status (*Dalam Perjalanan* → *Obat Diterima*).
- [x] Konfirmasi **Terima Uang Tunai (COD)** saat menyerahkan obat kepada pasien.

> **Catatan Penyesuaian Saat Integrasi Backend (BE Eva):**
> 1. **Repository Interface (`lib/features/pharmacist/data/pharmacist_repository.dart`):** Buat implementasi `FirestorePharmacistRepository` dari kontrak `PharmacistRepository` untuk menggantikan `MockPharmacistRepository` tanpa mengubah UI.
> 2. **Stream & Sub-koleksi Farmasi:** `PharmacistController` perlu membaca `bookings` (`category_id == 'farmasi'`) dan sub-koleksi `bookings/{bookingId}/pharmacy_items`, serta menulis `pricing.service_subtotal`, `pricing.grand_total`, dan `is_prescription_verified = true`.
> 3. **Auto-Matching Kurir & FCM:** `triggerCourierAutoMatch` memanggil Cloud Function `autoAssignCourier` agar `courier_uid` terisi otomatis dan memicu notifikasi push ke Kurir RS.
> 4. **Kurir & Peta (`courier_delivery_detail_screen.dart`):** Hubungkan `advanceCourierStatus` & `confirmCourierCod` ke Firestore (`bookings` + `payments`), serta sambungkan tombol peta ke `url_launcher` dan pratinjau `prescription_url` dari Firebase Storage.

---

## Fase 7: Dashboard Admin Home Care & Export Laporan SIMRS
> **PIC:** **Zalfa**

### 7.1. Ringkasan Operasional & Monitoring Pesanan
- [x] Layar Dashboard Admin: statistik harian/bulanan (total pesanan per 4 pilar layanan, pendapatan, pesanan aktif).
- [x] Layar Monitoring Semua Pesanan Real-Time (filter berdasarkan status, kategori layanan, tanggal, dan petugas).
- [x] Layar **Verifikasi Dokumen Medis & Pembayaran QRIS**:
  - [x] Tinjau & setujui/tolak foto resep atau surat pengantar dokter.
  - [x] Tinjau bukti bayar QRIS dan konfirmasi status lunas (`paid`).
  - [x] Opsi penugasan manual petugas (*manual override*) jika auto-matching membutuhkan penyesuaian.

### 7.2. Manajemen Master Data, Shift & Pengaturan Sistem
- [x] Layar Kelola **Katalog Layanan & Paket** (`service_categories` & `service_packages`: tambah/edit paket, harga dasar, `simrs_service_code`, toggle `requires_prescription` & `is_active`).
- [x] Layar Kelola **Pengaturan Sistem** (`system_settings`):
  - [x] Ubah **Tarif Ongkir Farmasi per Km** (`pharmacy_rate_per_km`).
  - [x] Atur **Batas Radius Layanan Tambolaka** (`max_service_radius_km`) & titik koordinat RS.
  - [x] Kelola gambar QRIS RS & nomor kontak darurat/info.
- [x] Layar Kelola **Promo & Voucher Diskon** (`promos`: buat/edit kode promo, tipe diskon `%` atau nominal, min. transaksi, kuota, periode berlaku).
- [x] Layar Kelola **Akun & Jadwal Shift Petugas** (`users` internal & `staff_shifts`: atur hari dan jam shift per petugas).

### 7.3. Export Laporan SIMRS-Ready
- [x] Layar **Laporan & Ekspor Data SIMRS**:
  - [x] Filter rentang tanggal, kategori layanan, dan status ekspor (`is_exported_to_simrs`).
  - [x] Pratinjau tabel rekapitulasi kunjungan, tindakan medis (`simrs_service_code`, `no_rm_rs`), dan hasil lab.
  - [x] Tombol **Export ke CSV** dan **Export ke PDF** serta penandaan data sudah diekspor.

> **Catatan Penyesuaian Saat Integrasi Backend (BE Eva):**
> 1. **Repository Interface (`lib/features/admin/data/admin_repository.dart`):** Buat implementasi `FirestoreAdminRepository` dari kontrak `AdminRepository` tanpa mengubah UI di `lib/features/admin/presentation/`.
> 2. **Verifikasi & Override (`AdminController`):** Hubungkan `verifyPrescription`, `verifyQrisPayment`, dan `assignStaffManually` ke update Firestore `bookings` & `payments` (serta trigger FCM).
> 3. **CRUD Master Data:** Sambungkan `savePackage`/`togglePackageActive` ke `service_packages`, `updateSettings` ke `system_settings/global_config`, `savePromo`/`togglePromoActive` ke `promos`, dan `addShift`/`toggleShiftActive` ke `staff_shifts`.
> 4. **Export SIMRS (`admin_reports_screen.dart`):** Sambungkan `generateCsvExport` / PDF generator ke package `share_plus` / `pdf` + `printing` untuk mengunduh file asli, lalu jalankan batch update `markExportedToSimrs` ke Firestore.

---

## Fase 8: Integrasi End-to-End, Polish UI/UX & Pengujian
> **PIC:** **Fida** (Sisi Pasien) & **Zalfa** (Sisi Petugas & Admin)

- [ ] Integrasi penuh seluruh stream real-time Firestore & penanganan *loading/error/empty state* di semua layar *(Fida & Zalfa — komponen `EmptyStateView` & filter kategori/4-pilar Admin sudah selesai oleh Zalfa; menunggu finalisasi stream Firestore Rinanta (backend seluruh aplikasi) dan Eva (integrasi Flutter–Firebase seluruh role))*.
- [ ] Pengujian alur *Push Notification (FCM)* dan deep-link notifikasi ke halaman detail pesanan *(Fida & Zalfa — menunggu backend FCM Rinanta dan integrasi Eva)*.
- [x] Pengujian responsivitas UI di berbagai ukuran layar Android & iOS *(Zalfa: diuji & bebas overflow pada viewport `390x844` di `test/zalfa_e2e_uat_test.dart`; Fida: UAT lokal sisi pasien dilaporkan selesai)*.
- [ ] Uji coba skenario lengkap (End-to-End UAT):
  - [x] Alur A (Sisi Petugas & Admin — Mock): Verifikasi → Kunjungan Perawat/Fisioterapis/Analis Lab → Catatan Medis/Hasil Lab → Selesai *(Zalfa)*; *(UAT lokal sisi pasien Fida selesai berdasarkan laporan; integrasi lintas role belum diuji)*.
  - [x] Alur B (Sisi Farmasi & Kurir — Mock): Input Harga Obat → Siap Kirim → Kurir RS → COD → Obat Diterima *(Zalfa)*; *(UAT lokal sisi pasien Fida selesai berdasarkan laporan; integrasi lintas role belum diuji)*.
  - [x] Export Laporan SIMRS (CSV/PDF & `is_exported_to_simrs`) *(Zalfa)*; *(Tombol Emergency 24 Jam sisi Pasien diuji lokal oleh Fida berdasarkan laporan)*.

> **Catatan Progres Fida — 10 Desember 2026:**
> - Implementasi UI & Mock Fase 2–4 dan sebagian adapter pembacaan data pasien tersedia; UAT lokal dilaporkan selesai oleh Fida.
> - `flutter pub get` berhasil, `flutter analyze --no-pub` menghasilkan `No issues found!`, dan `flutter test --no-pub` berhasil dengan 26/26 tests passed (`All tests passed!`).
> - Pengujian transaksi aktual, keamanan akses, FCM/deep-link, dan UAT end-to-end lintas role tetap belum selesai; koordinasikan dengan Rinanta (backend seluruh aplikasi), Eva (integrasi seluruh role), dan Zalfa.
