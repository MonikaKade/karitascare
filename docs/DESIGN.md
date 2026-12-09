# DESIGN.md — KaritasCare

> Mobile app (Android/iOS, 390x844 portrait) for RS Karitas Weetabula, Tambolaka, Sumba Barat Daya, NTT, Indonesia.
> Patients order in-home medical visits: Home Care Keperawatan, Home Fisioterapi, Home Farmasi, Home Lab.
> All UI text is in Bahasa Indonesia. Single app, multi-role: patient, admin, nurse, physiotherapist, lab analyst, pharmacist, courier.

---

## 1. Brand & Style

- **Personality:** warm, trustworthy, calm, compassionate. A hospital with a subtle faith-based warmth, never cold or clinical.
- **Look:** clean and modern, generous whitespace, rounded cards, soft shadows.
- **Audience:** families and older users, so large touch targets (min 48px) and highly readable type.
- **Logo:** a heart combined with a home or cross symbol, in burgundy.

## 2. Color Palette (strict, use only these)

| Role | Name | Hex | Usage |
| :-- | :-- | :-- | :-- |
| Primary | Burgundy | `#82001E` | App bars, primary buttons, active nav icon, headings |
| Accent | Sand | `#E5D3AF` | Secondary buttons, badges, promo tags, progress highlights (always with burgundy text, never white text) |
| Background | Off-white | `#FFF8F2` | Main screen background |
| Surface | Cream | `#F2E6D3` | Cards, chips, input fields, section backgrounds |
| Text primary | Dark burgundy-black | `#2B0A10` | Body text |
| Text secondary | Muted rose-brown | `#7A5C60` | Captions, hints |
| Success | Green | `#2E8B57` | Status "Selesai", in-range banner |
| Warning | Amber | `#E0A100` | Status "Diproses", out-of-range banner |
| Error | Crimson | `#B3261E` | Status "Dibatalkan" / "Ditolak", error validasi form, peringatan gagal |
| Pending | Sand | `#E5D3AF` | Status "Menunggu" (burgundy text and thin burgundy border for contrast) |

Do not use blue or pink-red as a primary or accent color. Sand `#E5D3AF` is light, so any text or icon on it must be burgundy `#82001E` or dark `#2B0A10`.

## 3. Typography

- **Font:** Plus Jakarta Sans (fallback Poppins).
- Headings: Bold, 20–24px. Section titles: SemiBold, 16–18px. Body: Regular, 14–16px. Caption: 12px.

## 4. Shape, Elevation, Spacing

- Card radius 16px, button radius 12px, chip radius 999px.
- Soft shadow (low opacity burgundy tint), no harsh borders.
- 8px spacing grid, 16–20px screen padding.
- Icons: rounded line icons with consistent stroke.

## 5. Core Components

- **Primary button:** burgundy fill, white text, full width, 52px height.
- **Secondary button:** sand fill with burgundy text, or burgundy outline.
- **Input field:** cream fill, 12px radius, burgundy focus border.
- **Service card:** cream surface, icon on top, title below.
- **Status badge:** pill with status color.
- **Emergency button:** the most prominent element on the patient home screen, large solid burgundy card with sand accents and phone and WhatsApp quick actions.
- **Timeline:** vertical, completed steps green, current step burgundy with pulse, upcoming steps grey-cream.
- **Vital signs grid:** compact 2-column cream cards/chips for TD, Nadi, Suhu, Pernapasan, and SpO2.
- **Empty & error states:** centered soft illustration with concise Bahasa Indonesia message and a clear action button.

## 6. Navigation

- **Patient bottom nav (4 tabs):** Beranda, Pesanan, Riwayat Medis, Profil.
- **Field Staff bottom nav (`nurse`, `physiotherapist`, `lab_analyst`, `courier`):** Tugas, Jadwal Shift, Riwayat, Profil.
- **Pharmacist bottom nav (`pharmacist`):** Antrean Resep, Siap Kirim, Riwayat, Profil.
- **Admin navigation (`admin`):** Dashboard, Pesanan, Kelola Data, Laporan SIMRS (using the same visual system).

---

## 7. Screens

### 7.1 Splash, Login, Registrasi & OTP
Splash with KaritasCare logo on burgundy background (auto-redirect by `role`). Login screen on off-white: toggle "Email" / "No. HP (OTP)", cream inputs, burgundy button "Masuk", link "Daftar akun baru" and "Lupa kata sandi", friendly hospital illustration at top.
- **Registrasi Pasien:** form nama lengkap, No. HP/WA, email, kata sandi, tanggal lahir, jenis kelamin, dan field opsional `Nomor Rekam Medis RS (No. RM)`.
- **Verifikasi OTP / Lupa Kata Sandi:** 6-digit OTP input boxes with resend timer and burgundy confirm button.

### 7.2 Beranda Pasien (Home)
Top: greeting "Halo, Bapak/Ibu", address chip "Jl. ... Tambolaka", notification bell (opens Pusat Notifikasi).
Below: a large Emergency card "Emergency 24 Jam" with subtitle "Hubungi RS Karitas sekarang (0821-9982-6890)" and two quick actions "Telepon" (`tel:082199826890`) and "WhatsApp" (`wa.me/`) — direct action without booking flow.
Then a 2x2 grid of service cards: Home Care Keperawatan, Home Fisioterapi, Home Farmasi, Home Lab.
Then a horizontal promo carousel (e.g. "Promo Bulan Ini – Diskon 5%") in sand accent.
Then a "Pesanan Aktif" card with a mini status timeline. Bottom nav visible.

### 7.3 Pilih Paket Layanan
- **Home Care Keperawatan:** Back arrow and title. Selectable cards: Perawatan Luka, Pasang & Lepas NGT/Kateter, Injeksi IM/IV, Infus & Vitamin, Pendampingan Ibu Pasca Melahirkan, Perawatan Bayi Baru Lahir, Perawatan Jenazah. Each shows "Mulai Rp ..." and a sand tag "Perlu resep dokter" (burgundy text) where required. Sticky burgundy button "Lanjut".
- **Home Fisioterapi:** Selectable cards: Rehabilitasi Pasca Stroke, Fisioterapi Pasca Operasi, Cedera Otot & Sendi, Fisioterapi Lansia, Fisioterapi Anak (all tagged "Perlu surat rujukan/pengantar").
- **Home Lab:** Package card "Pengambilan Sampel di Rumah / Lokasi Pasien" (tagged "Perlu formulir permintaan lab / pengantar dokter").
- **Home Farmasi:** Category selection (Obat & Alkes OTC, Obat PRB & Kronis, Obat Umum/Asuransi/Perusahaan).

### 7.4 Form Booking
Step indicator (1 Alamat, 2 Jadwal, 3 Dokumen, 4 Bayar). Scrollable form with:
- Map pin selector with the patient's address.
- Green banner "Lokasi dalam jangkauan layanan Tambolaka" (variant: amber banner "Di luar area jangkauan").
- Date chips and time-slot chips.
- Upload area "Unggah foto resep / surat pengantar dokter" with camera and gallery buttons.
- Burgundy button "Lanjut ke Pembayaran".

### 7.5 Home Farmasi + Ongkir
Segmented options: Obat & Alkes OTC / Obat PRB & Kronis / Obat Umum, Asuransi, Perusahaan. Prescription upload card (for OTC, a text list of needed items). Delivery cost card: "Jarak 3,2 km → dibulatkan 4 km × Rp tarif/km = Ongkir Rp ...". Note: "Dikirim oleh pengantar resmi RS Karitas".
- **Menunggu Input Harga Farmasi:** After submitting the prescription/OTC list, status shows "Menunggu Verifikasi & Rincian Harga Farmasi". Once Petugas Farmasi inputs item prices (`pharmacy_items`), patient receives a notification and opens the itemized bill (daftar obat + ongkir) to claim promo and proceed to payment.

### 7.6 Checkout & Pembayaran
Order summary card. Voucher selector "Pilih Promo" opening a list of active promos (min. transaksi, masa berlaku). Payment radio cards: "Tunai di Tempat (COD)" and "QRIS". Price breakdown: subtotal, ongkir, diskon, total in bold burgundy. Burgundy button "Buat Pesanan".
Variant: QRIS screen with QR code, amount, and button "Unggah Bukti Bayar".

### 7.7 Daftar Pesanan & Lacak Pesanan (Real-time)
- **Daftar Pesanan (Tab Pesanan):** Tabs "Aktif" and "Riwayat". Cards showing `booking_number`, service category/package, scheduled date, and status badge; tapping opens detail tracking.
- **Detail Lacak Pesanan:** Assigned staff card (photo, name, role, call/chat buttons). Vertical timeline: Pesanan Dikonfirmasi → Petugas Ditugaskan → Menuju Lokasi → Tiba → Tindakan Selesai (or Pengantaran Obat untuk Farmasi). Status badge at top and payment status chip.

### 7.8 Riwayat Medis & Hasil Lab
Tabs "Catatan Tindakan" and "Hasil Lab". List cards with date, service name, staff name, and button "Unduh PDF".
- **Detail Catatan Tindakan:** Displays vital signs grid (Tekanan Darah, Nadi, Suhu, Laju Napas, SpO2), clinical notes, and clinical attachment photos.
- **Detail Hasil Lab:** PDF/image preview with "Unduh PDF" button and analyst notes.

### 7.9 Profil Pasien, Kelola Alamat & Pusat Notifikasi
- **Profil Pasien (Tab Profil):** Profile header with `no_rm_rs` (opsional), edit profil (nama, No. HP, tanggal lahir, jenis kelamin, `no_rm_rs`), menu "Alamat Tersimpan" (add/edit/delete addresses with map pin and "Jadikan Alamat Utama" toggle), hospital info card (RS Karitas Weetabula, Jl. Bulgur No. 1, Info: `0821-3271-4351`), and "Keluar" button.
- **Pusat Notifikasi:** Chronological list of push notifications (status pesanan, penugasan petugas, tagihan farmasi siap dibayar, hasil lab terbit) with unread indicator; tapping opens the relevant booking/record.

### 7.10 Dashboard Petugas (Perawat / Fisioterapis / Analis Lab / Kurir)
Status toggle at top: "Tersedia / Sibuk / Libur". Today's shift card & dedicated **Jadwal Shift** tab (weekly schedule list). List of assigned visits (patient name, address, time, service). Visit detail has map navigation button, large action buttons "Menuju Lokasi", "Tiba", "Selesai", a form for catatan tindakan (including structured **Tanda-Tanda Vital**: TD, Nadi, Suhu, RR, SpO2 + **Unggah Foto Dokumentasi**), and for COD a button "Konfirmasi Terima Tunai".
Variants: Analis Lab with "Unggah Hasil Lab" (PDF/image upload; statuses Sampel Diambil, Diproses di Lab RS, Hasil Terbit); Fisioterapis with evaluasi and progres terapi form; Kurir with "Dalam Perjalanan", "Obat Diterima", and COD confirmation.

### 7.11 Dashboard Admin & Petugas Farmasi
- **Admin Dashboard:** Summary cards (pesanan hari ini, menunggu verifikasi, petugas aktif) and real-time order monitoring with status/category/date filters.
- **Verifikasi & Penugasan:** "Verifikasi Dokumen" list (approve/reject resep), **Verifikasi Pembayaran QRIS** (review proof image & mark lunas), and **Penugasan Manual Petugas** (*manual override*) when needed.
- **Kelola Master Data:**
  - **Kelola Paket & Kategori:** CRUD packages, `base_price`, `simrs_service_code`, `requires_prescription`, and active toggle.
  - **Pengaturan Sistem:** Edit `pharmacy_rate_per_km` (Tarif per Km), `max_service_radius_km` (Radius Tambolaka), hospital coordinates, QRIS image, and emergency/info phone numbers.
  - **Kelola Promo & Voucher:** CRUD promo code, discount type (`%` / nominal), min. transaction, quota, and validity period.
  - **Kelola Akun & Jadwal Shift:** Manage internal staff accounts (`str_sip_number`) and weekly `staff_shifts`.
- **Export Laporan SIMRS:** Date range, category, and `is_exported_to_simrs` filter; preview table showing `booking_number`, `no_rm_rs`, `simrs_service_code`, and clinical/lab summary; buttons "Export CSV" and "Export PDF".
- **Farmasi:** Queue tabs (Perlu Verifikasi, Menunggu Pembayaran, Siap Dikemas), prescription viewer, dynamic price input per obat (`item_name`, `quantity`, `unit`, `unit_price`), button "Kirim Tagihan ke Pasien", and button "Paket Siap — Cari Pengantar Obat RS".

---

## 8. Do & Don't

**Do**
- Keep the same components and palette on every screen.
- Make the Emergency button the strongest visual element on Beranda.
- Show "Perlu resep dokter" clearly before the upload step.

**Don't**
- Don't use blue, neon, or dark-mode styling.
- Don't crowd screens; prefer one primary action per screen.
- Don't use English UI labels.
