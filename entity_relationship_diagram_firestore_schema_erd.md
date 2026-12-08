# Entity Relationship Diagram (ERD) & Skema Database Firebase

**Proyek:** Karitas Home Care — RS Karitas Weetabula  
**Database Engine:** Google Cloud Firestore (NoSQL Document-Oriented) & Firebase Storage  
**Arsitektur:** Standalone MVP dengan Skema *SIMRS-Ready*  

---

## 1. Diagram Relasi Entitas (Conceptual ERD)

Meskipun Cloud Firestore bersifat NoSQL (*document-based*), relasi antar-koleksi dirancang secara terstruktur menggunakan referensi ID dokumen (`documentId`) agar integritas data medis, penjadwalan shift, transaksi, dan kesiapan ekspor SIMRS tetap terjaga.

```mermaid
erDiagram
    USERS ||--o{ PATIENT_ADDRESSES : "memiliki"
    USERS ||--o{ STAFF_SHIFTS : "memiliki jadwal"
    USERS ||--o{ BOOKINGS : "memesan (sebagai pasien)"
    USERS ||--o{ BOOKINGS : "ditugaskan (sebagai petugas)"
    SERVICE_CATEGORIES ||--|{ SERVICE_PACKAGES : "memiliki paket"
    SERVICE_PACKAGES ||--o{ BOOKINGS : "dipilih dalam"
    PROMOS ||--o{ BOOKINGS : "diklaim pada"
    BOOKINGS ||--|| PAYMENTS : "memiliki pembayaran"
    BOOKINGS ||--o| MEDICAL_RECORDS : "menghasilkan rekam/hasil lab"
    BOOKINGS ||--o{ PHARMACY_ITEMS : "memuat rincian obat"
    SYSTEM_SETTINGS ||--o{ BOOKINGS : "mengatur ongkir & radius"

    USERS {
        string uid PK
        string role
        string full_name
        string phone_number
        string email
        string no_rm_rs
        string str_sip_number
        string availability_status
        boolean is_active
        timestamp created_at
    }

    PATIENT_ADDRESSES {
        string address_id PK
        string patient_uid FK
        string label
        string full_address
        string district
        geopoint coordinates
        float distance_from_rs_km
        boolean is_primary
    }

    STAFF_SHIFTS {
        string shift_id PK
        string staff_uid FK
        string staff_role
        string day_of_week
        string start_time
        string end_time
        boolean is_active
    }

    SERVICE_CATEGORIES {
        string category_id PK
        string name
        string slug
        string required_staff_role
        boolean is_active
    }

    SERVICE_PACKAGES {
        string package_id PK
        string category_id FK
        string simrs_service_code
        string package_name
        string description
        number base_price
        boolean requires_prescription
        boolean is_active
    }

    PROMOS {
        string promo_id PK
        string code
        string title
        string discount_type
        number discount_value
        number min_transaction
        int quota
        int used_count
        timestamp valid_from
        timestamp valid_until
        boolean is_active
    }

    BOOKINGS {
        string booking_id PK
        string booking_number
        string patient_uid FK
        string assigned_staff_uid FK
        string courier_uid FK
        string category_id FK
        string package_id FK
        string promo_id FK
        string address_id FK
        string status
        timestamp scheduled_at
        string prescription_url
        boolean is_prescription_verified
        number service_subtotal
        number delivery_fee
        number discount_amount
        number grand_total
        boolean is_exported_to_simrs
        timestamp created_at
    }

    PHARMACY_ITEMS {
        string item_id PK
        string booking_id FK
        string item_name
        string item_type
        int quantity
        number unit_price
        number subtotal
    }

    PAYMENTS {
        string payment_id PK
        string booking_id FK
        string method
        string status
        number amount_paid
        string qris_payload_or_proof_url
        string confirmed_by_uid FK
        timestamp paid_at
    }

    MEDICAL_RECORDS {
        string record_id PK
        string booking_id FK
        string patient_uid FK
        string staff_uid FK
        string record_type
        string clinical_notes
        string vital_signs_json
        array attachment_urls
        timestamp recorded_at
    }

    SYSTEM_SETTINGS {
        string setting_id PK
        geopoint hospital_coordinates
        float max_service_radius_km
        number pharmacy_rate_per_km
        string emergency_phone
        string hospital_qris_image_url
    }
```

---

## 2. Struktur Koleksi Cloud Firestore (Detail Skema)

### 2.1. Koleksi `users`
Menyimpan seluruh akun pengguna (Pasien, Admin, Perawat, Fisioterapis, Analis Lab, Petugas Farmasi, dan Pengantar Obat RS).
* **Document ID:** `{uid}` (dari Firebase Authentication)
* **Atribut:**
  * `uid` (`string`): ID unik pengguna.
  * `role` (`string`): Enum `["patient", "admin", "nurse", "physiotherapist", "lab_analyst", "pharmacist", "courier"]`.
  * `full_name` (`string`): Nama lengkap pengguna/nakes.
  * `phone_number` (`string`): Nomor telepon/WhatsApp aktif.
  * `email` (`string`): Alamat email.
  * `no_rm_rs` (`string | null`): *(Khusus Pasien — Opsional)* Nomor Rekam Medis RS Karitas Weetabula untuk persiapan sinkronisasi SIMRS.
  * `birth_date` (`timestamp | null`): Tanggal lahir pasien.
  * `gender` (`string | null`): `"L"` atau `"P"`.
  * `str_sip_number` (`string | null`): *(Khusus Nakes)* Nomor STR/SIP petugas medis.
  * `availability_status` (`string | null`): *(Khusus Petugas Lapangan)* Enum `["available", "busy", "offline"]` untuk logika *auto-matching*.
  * `active_task_count_today` (`number`): Jumlah tugas hari ini untuk penyeimbang beban kerja (*load balancing*).
  * `fcm_token` (`string`): Token *Firebase Cloud Messaging* untuk notifikasi push.
  * `is_active` (`boolean`): Status aktif akun.
  * `created_at` (`timestamp`): Waktu pembuatan akun.

#### Sub-koleksi: `users/{uid}/addresses`
Menyimpan daftar alamat rumah pasien beserta koordinat GPS.
* **Document ID:** `{address_id}`
* **Atribut:**
  * `label` (`string`): Contoh: `"Rumah Utama"`, `"Rumah Orang Tua"`.
  * `full_address` (`string`): Alamat lengkap detail jalan/patokan.
  * `district` (`string`): Kecamatan (validasi utama sekitar Kec. Kota Tambolaka).
  * `coordinates` (`geopoint`): Titik `latitude` & `longitude` rumah pasien.
  * `distance_from_rs_km` (`number`): Jarak terhitung dari RS Karitas Weetabula (dalam km).
  * `is_primary` (`boolean`): Penanda alamat utama.

---

### 2.2. Koleksi `staff_shifts`
Menyimpan jadwal kerja petugas medis dan kurir obat internal RS agar sistem *auto-matching* hanya menugaskan petugas yang sedang berdinas.
* **Document ID:** `{shift_id}`
* **Atribut:**
  * `staff_uid` (`string`): Referensi ke `users/{uid}`.
  * `staff_name` (`string`): Denormalisasi nama petugas untuk mempercepat pembacaan.
  * `staff_role` (`string`): Enum `["nurse", "physiotherapist", "lab_analyst", "pharmacist", "courier"]`.
  * `day_of_week` (`number`): `1` (Senin) sampai `7` (Minggu).
  * `start_time` (`string`): Format 24 jam, contoh `"08:00"`.
  * `end_time` (`string`): Format 24 jam, contoh `"16:00"`.
  * `is_active` (`boolean`): Status aktif jadwal shift.

---

### 2.3. Koleksi `service_categories`
Menyimpan 4 pilar utama layanan Home Care RS Karitas Weetabula.
* **Document ID:** `{category_id}` (Contoh: `"keperawatan"`, `"fisioterapi"`, `"farmasi"`, `"lab"`)
* **Atribut:**
  * `name` (`string`): Nama kategori (misal: `"Home Care Keperawatan"`).
  * `required_staff_role` (`string`): Role petugas yang menangani (`"nurse"`, `"physiotherapist"`, `"pharmacist"`, `"lab_analyst"`).
  * `icon_url` (`string`): URL ikon kategori.
  * `is_active` (`boolean`): Status tampil di aplikasi.

---

### 2.4. Koleksi `service_packages`
Menyimpan daftar paket tindakan di dalam masing-masing kategori layanan.
* **Document ID:** `{package_id}`
* **Atribut:**
  * `category_id` (`string`): Referensi ke `service_categories/{category_id}`.
  * `simrs_service_code` (`string`): Kode tarif/tindakan standar RS (untuk persiapan integrasi SIMRS).
  * `package_name` (`string`): Contoh: `"Perawatan Luka"`, `"Rehabilitasi Pasca Stroke"`, `"Pengambilan Sampel Lab di Rumah"`.
  * `description` (`string`): Penjelasan cakupan tindakan.
  * `base_price` (`number`): Tarif dasar layanan dalam Rupiah (untuk Farmasi bisa bernilai `0` sebelum harga obat diinput farmasi).
  * `requires_prescription` (`boolean`): `true` jika wajib unggah resep/pengantar dokter.
  * `is_active` (`boolean`): Status aktif paket.

---

### 2.5. Koleksi `promos`
Menyimpan data diskon dan voucher promo yang diatur oleh Admin Home Care.
* **Document ID:** `{promo_id}`
* **Atribut:**
  * `code` (`string`): Kode promo unik (misal: `"MARETSEHAT5"`).
  * `title` (`string`): Judul promo (misal: `"Promo Bulan Maret - Diskon 5%"`).
  * `discount_type` (`string`): Enum `["percentage", "fixed_amount"]`.
  * `discount_value` (`number`): Nilai diskon (misal: `5` untuk 5% atau `15000` untuk potongan nominal).
  * `max_discount_amount` (`number | null`): Batas maksimal potongan jika bertipe persentase.
  * `min_transaction` (`number`): Minimal total transaksi agar voucher dapat diklaim.
  * `applicable_categories` (`array<string>`): Daftar `category_id` yang berlaku (atau `["all"]`).
  * `quota` (`number`): Total kuota voucher tersedia.
  * `used_count` (`number`): Jumlah voucher yang sudah diklaim.
  * `valid_from` (`timestamp`): Tanggal mulai berlaku.
  * `valid_until` (`timestamp`): Tanggal berakhir.
  * `is_active` (`boolean`): Status aktif promo.

---

### 2.6. Koleksi `bookings`
Koleksi transaksi utama yang mencatat seluruh siklus pemesanan, verifikasi, penugasan petugas, hingga status selesai.
* **Document ID:** `{booking_id}`
* **Atribut:**
  * `booking_number` (`string`): Nomor pesanan ramah pengguna (misal: `"KHC-20260315-001"`).
  * `patient_uid` (`string`): Referensi ke `users/{uid}` (pasien).
  * `patient_snapshot` (`map`): `{ full_name, phone_number, no_rm_rs }`.
  * `address_snapshot` (`map`): `{ full_address, district, coordinates, distance_from_rs_km }`.
  * `category_id` (`string`): Referensi kategori layanan.
  * `package_id` (`string`): Referensi paket layanan.
  * `package_name` (`string`): Nama paket layanan saat dipesan.
  * `scheduled_at` (`timestamp`): Tanggal dan jam kunjungan/pengiriman yang diminta.
  * `patient_notes` (`string | null`): Keluhan atau catatan tambahan dari pasien.
  * `prescription_url` (`string | null`): URL file foto resep/pengantar dokter di Firebase Storage.
  * `is_prescription_verified` (`boolean`): Status verifikasi resep oleh Admin/Farmasi.
  * `verified_by_uid` (`string | null`): UID Admin/Farmasi yang memverifikasi.
  * `assigned_staff_uid` (`string | null`): UID petugas utama hasil *auto-matching* (Perawat/Fisioterapis/Analis Lab/Farmasi).
  * `assigned_staff_name` (`string | null`): Nama petugas utama.
  * `courier_uid` (`string | null`): *(Khusus Home Farmasi)* UID Pengantar Obat internal RS hasil *auto-matching*.
  * `courier_name` (`string | null`): Nama Pengantar Obat RS.
  * `pharmacy_patient_type` (`string | null`): *(Khusus Home Farmasi)* Enum `["otc", "prb_kronis", "umum", "asuransi", "perusahaan"]`.
  * `status` (`string`): Enum alur status pesanan:
    * `"pending_verification"` (Menunggu verifikasi resep/input harga obat farmasi)
    * `"waiting_payment"` (Menunggu konfirmasi/pembayaran)
    * `"searching_staff"` (Sistem mencari petugas available)
    * `"assigned"` (Petugas ditugaskan)
    * `"on_the_way"` (Petugas/Kurir dalam perjalanan ke rumah pasien)
    * `"in_progress"` (Tindakan medis berlangsung / sampel diambil & diproses di lab)
    * `"completed"` (Selesai, catatan medis/hasil lab terbit, pembayaran lunas)
    * `"cancelled"` (Dibatalkan)
  * `promo_id` (`string | null`): Referensi voucher promo yang diklaim pasien.
  * `pricing` (`map`):
    * `service_subtotal` (`number`): Harga paket layanan atau total harga item obat.
    * `delivery_fee` (`number`): Ongkos kirim farmasi ($\lceil \text{distance\_from\_rs\_km} \rceil \times \text{tarif\_per\_km}$), `0` untuk non-farmasi.
    * `discount_amount` (`number`): Nominal potongan promo.
    * `grand_total` (`number`): Total akhir yang dibayar pasien.
  * `payment_summary` (`map`): `{ method: "cod" | "qris", status: "unpaid" | "pending_check" | "paid" }`.
  * `is_exported_to_simrs` (`boolean`): Penanda apakah data transaksi & tindakan sudah diekspor Admin ke SIMRS.
  * `created_at` (`timestamp`): Waktu pemesanan dibuat.
  * `updated_at` (`timestamp`): Waktu pembaruan status terakhir.

#### Sub-koleksi: `bookings/{booking_id}/pharmacy_items`
*(Khusus kategori Home Farmasi)* Menyimpan daftar obat/alkes yang diinput oleh Petugas Farmasi sesuai resep atau permintaan OTC pasien.
* **Document ID:** `{item_id}`
* **Atribut:**
  * `item_name` (`string`): Nama obat atau alat kesehatan.
  * `quantity` (`number`): Jumlah satuan.
  * `unit` (`string`): Satuan (misal: `"Strip"`, `"Botol"`, `"Box"`).
  * `unit_price` (`number`): Harga satuan.
  * `subtotal` (`number`): `quantity * unit_price`.

---

### 2.7. Koleksi `payments`
Mencatat detail pembayaran setiap pesanan (COD maupun QRIS).
* **Document ID:** `{payment_id}`
* **Atribut:**
  * `booking_id` (`string`): Referensi ke `bookings/{booking_id}`.
  * `patient_uid` (`string`): Referensi ke `users/{uid}`.
  * `method` (`string`): Enum `["cod", "qris"]`.
  * `amount` (`number`): Nominal yang harus dibayar (`grand_total`).
  * `status` (`string`): Enum `["unpaid", "pending_verification", "paid", "failed"]`.
  * `qris_proof_url` (`string | null`): URL bukti transfer/scan QRIS jika diunggah pasien.
  * `collected_by_uid` (`string | null`): UID petugas lapangan/kurir yang menerima uang tunai (COD) atau Admin yang memverifikasi QRIS.
  * `paid_at` (`timestamp | null`): Waktu pelunasan dikonfirmasi.

---

### 2.8. Koleksi `medical_records`
Menyimpan catatan asuhan keperawatan, progres fisioterapi, dan file hasil pemeriksaan laboratorium yang dapat dilihat/diunduh oleh pasien.
* **Document ID:** `{record_id}`
* **Atribut:**
  * `booking_id` (`string`): Referensi ke `bookings/{booking_id}`.
  * `patient_uid` (`string`): Referensi ke `users/{uid}` (pasien).
  * `no_rm_rs` (`string | null`): Nomor RM RS pasien (untuk pencocokan saat impor ke SIMRS).
  * `staff_uid` (`string`): UID nakes yang mengisi catatan/hasil.
  * `staff_name` (`string`): Nama & gelar nakes.
  * `record_type` (`string`): Enum `["nursing_note", "physiotherapy_note", "lab_result"]`.
  * `vital_signs` (`map | null`): `{ blood_pressure, heart_rate, temperature, respiratory_rate, spo2 }`.
  * `clinical_notes` (`string`): Catatan tindakan medis, evaluasi terapi, atau keterangan hasil lab.
  * `attachment_urls` (`array<string>`): Daftar URL file PDF/gambar hasil laboratorium atau dokumentasi luka di Firebase Storage.
  * `created_at` (`timestamp`): Waktu penerbitan catatan/hasil lab.

---

### 2.9. Koleksi `system_settings`
Menyimpan konfigurasi operasional global aplikasi yang dikelola oleh Admin Home Care RS Karitas Weetabula.
* **Document ID:** `"global_config"`
* **Atribut:**
  * `hospital_name` (`string`): `"RS Karitas Weetabula"`.
  * `hospital_address` (`string`): `"Jl. Bulgur No. 1 Kec. Tambolaka, Sumba Barat Daya, NTT"`.
  * `hospital_coordinates` (`geopoint`): Titik koordinat RS Karitas Weetabula sebagai pusat kalkulasi jarak.
  * `max_service_radius_km` (`number`): Batas radius maksimal cakupan wilayah sekitar Kec. Kota Tambolaka (misal: `15` km).
  * `pharmacy_rate_per_km` (`number`): Tarif ongkos kirim obat per kilometer yang ditentukan Admin (misal: `3000`).
  * `emergency_phone` (`string`): `"0821-9982-6890"`.
  * `info_phone` (`string`): `"0821-3271-4351"`.
  * `hospital_qris_image_url` (`string`): URL gambar kode QRIS resmi RS Karitas Weetabula.

---

## 3. Struktur Direktori Firebase Storage

Untuk memisahkan file unggahan medis agar aman dan mudah dikelola:
```text
/prescriptions/{patient_uid}/{booking_id}/{filename}      # Foto resep dokter / surat pengantar
/payment_proofs/{patient_uid}/{booking_id}/{filename}     # Bukti bayar QRIS (jika manual)
/lab_results/{patient_uid}/{booking_id}/{filename}        # Hasil lab PDF/JPG dari Analis Lab
/clinical_attachments/{patient_uid}/{booking_id}/{file}   # Dokumentasi medis tindakan (misal foto perawatan luka)
/system_assets/{filename}                                 # Gambar QRIS RS & ikon layanan
```

---

## 4. Indeks Komposit Firestore (*Composite Indexes*) yang Dibutuhkan
Agar query *auto-matching* dan riwayat pesanan berjalan cepat tanpa *latency* di Flutter, indeks berikut wajib dibuat di Firebase Console:
1. **Query Auto-Matching Shift:** Koleksi `staff_shifts` $\rightarrow$ `staff_role (ASC)`, `day_of_week (ASC)`, `is_active (ASC)`.
2. **Query Auto-Matching Petugas Available:** Koleksi `users` $\rightarrow$ `role (ASC)`, `availability_status (ASC)`, `is_active (ASC)`, `active_task_count_today (ASC)`.
3. **Query Riwayat Pesanan Pasien:** Koleksi `bookings` $\rightarrow$ `patient_uid (ASC)`, `created_at (DESC)`.
4. **Query Daftar Tugas Petugas:** Koleksi `bookings` $\rightarrow$ `assigned_staff_uid (ASC)`, `status (ASC)`, `scheduled_at (ASC)`.
5. **Query Daftar Pengantaran Kurir RS:** Koleksi `bookings` $\rightarrow$ `courier_uid (ASC)`, `status (ASC)`, `scheduled_at (ASC)`.