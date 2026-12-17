# Product Requirements Document (PRD)

**Nama Produk:** Karitas Home Care (Aplikasi Layanan Kesehatan Rumah RS Karitas Weetabula)  
**Institusi:** Rumah Sakit Karitas Weetabula (Jl. Bulgur No. 1, Kec. Tambolaka, Sumba Barat Daya, NTT)  
**Platform & Tech Stack:** Mobile App (Android/iOS) dan Flutter Web & Backend-as-a-Service (Firebase: Auth, Cloud Firestore, Cloud Storage, Cloud Functions, FCM)  
**Status Dokumen:** v1.0 (MVP / Tahap Uji Coba)  

---

## 1. Latar Belakang & Tujuan Produk
RS Karitas Weetabula menyediakan empat pilar layanan kesehatan di rumah (*Home Care*), yaitu **Home Care Keperawatan**, **Home Fisioterapi**, **Home Farmasi**, dan **Home Lab**, yang mencakup wilayah sekitar Kecamatan Kota Tambolaka.

Saat ini, pemesanan masih dilakukan secara konvensional melalui kontak telepon/WhatsApp. Aplikasi mobile ini bertujuan untuk:
1. Memudahkan pasien dan keluarga dalam memesan layanan kunjungan rumah, mengunggah resep/pengantar dokter, memantau status kedatangan petugas, serta mengakses hasil lab dan catatan medis secara digital.
2. Mengotomatiskan penjadwalan dan pencocokan (*auto-matching*) petugas medis internal rumah sakit berdasarkan shift, spesialisasi, dan ketersediaan secara *real-time*.
3. Mendigitalkan pengelolaan ongkos kirim farmasi berbasis jarak (per km) dengan armada pengantar internal rumah sakit serta pengelolaan promo layanan.
4. Menyediakan fondasi data yang siap diintegrasikan dengan SIMRS (Sistem Informasi Manajemen Rumah Sakit) di tahap implementasi penuh.

---

## 2. Ruang Lingkup & Aktor Pengguna (User Roles)
Aplikasi menggunakan pendekatan *Multi-Role Single App* (pemisahan antarmuka otomatis berdasarkan `role` saat login) untuk **7 aktor internal & eksternal**:

1. **Pasien / Keluarga Pasien (`patient`)**
   * Mendaftar akun, melengkapi profil pasien (termasuk opsional Nomor RM RS), dan menyimpan titik koordinat/alamat rumah.
   * Memilih paket layanan Home Care, mengunggah foto resep/surat pengantar dokter (jika diwajibkan), mengklaim voucher diskon/promo, dan melakukan pembayaran (COD / QRIS).
   * Memantau status pesanan secara *real-time*, melihat/mengunduh hasil lab & catatan tindakan medis, serta menggunakan tombol darurat *Emergency 24 Jam*.
2. **Admin / Koordinator Home Care RS (`admin`)**
   * Mengelola master data katalog paket layanan, tarif dasar, zona/radius layanan sekitar Tambolaka, serta tarif ongkir farmasi per kilometer (`tarif_per_km`).
   * Membuat dan mengatur kuota/periode promo & voucher diskon.
   * Memverifikasi dokumen medis (resep dokter/surat pengantar) dan memverifikasi status pembayaran jika diperlukan.
   * Mengatur jadwal shift petugas lapangan, memantau operasional harian, serta mengekspor laporan rekap tindakan & hasil lab (CSV/PDF) untuk kebutuhan input SIMRS.
3. **Perawat (`nurse`)**
   * Menerima penugasan otomatis untuk layanan *Home Care Keperawatan*.
   * Memperbarui status perjalanan/kunjungan (*Menuju Lokasi*, *Tiba*, *Tindakan Selesai*) dan menginput catatan asuhan keperawatan/tindakan medis setelah selesai.
4. **Fisioterapis (`physiotherapist`)**
   * Menerima penugasan otomatis untuk layanan *Home Fisioterapi*.
   * Memperbarui status kunjungan dan menginput catatan evaluasi & progres terapi pasien.
5. **Analis Laboratorium (`lab_analyst`)**
   * Menerima penugasan otomatis untuk layanan *Home Lab* (pengambilan sampel di rumah).
   * Memperbarui status pengambilan sampel (*Sampel Diambil*, *Diproses di Lab RS*, *Hasil Terbit*) dan mengunggah file PDF/gambar hasil pemeriksaan laboratorium.
6. **Petugas Farmasi (`pharmacist`)**
   * Memverifikasi pesanan *Home Farmasi* (obat/alkes OTC, obat pasien PRB & kronis, serta pasien umum/asuransi/perusahaan) beserta resep dokter.
   * Menyiapkan paket obat dan memicu penugasan otomatis ke Pengantar Obat RS.
7. **Pengantar Obat Internal RS (`courier`)**
   * Kurir internal resmi dari RS Karitas Weetabula (bukan pihak ketiga/ojol).
   * Menerima tugas pengantaran obat yang sudah disiapkan farmasi, memperbarui status pengantaran (*Dalam Perjalanan*, *Obat Diterima*), dan mengonfirmasi pembayaran tunai (COD) bila pasien memilih metode tunai.

---

## 3. Katalog Layanan & Aturan Bisnis

### 3.1. Daftar Layanan Resmi RS Karitas Weetabula

| Kategori Layanan | Daftar Paket / Jenis Layanan | Wajib Resep / Pengantar Dokter? | Petugas Terkait |
| :--- | :--- | :---: | :--- |
| **Home Care Keperawatan** | • Perawatan Luka<br>• Pasang dan Lepas NGT, Kateter<br>• Pemberian Obat Injeksi IM/IV<br>• Pemberian Cairan Infus dan Vitamin<br>• Pendampingan Ibu Pasca Melahirkan<br>• Perawatan Bayi Baru Lahir<br>• Layanan Perawatan Jenazah | Ya (untuk tindakan invasif/obat seperti NGT, Kateter, Injeksi IM/IV, Infus)<br>Tidak (untuk perawatan non-invasif/jenazah) | Perawat (`nurse`) |
| **Home Fisioterapi** | • Rehabilitasi Pasca Stroke<br>• Fisioterapi Pasca Operasi<br>• Cedera Otot dan Sendi<br>• Fisioterapi Lansia<br>• Fisioterapi Anak | Ya (Surat Rujukan/Pengantar Fisioterapi) | Fisioterapis (`physiotherapist`) |
| **Home Farmasi** | • Pembelian Obat dan Alkes OTC<br>• Pengiriman Obat Pasien PRB dan Kronis<br>• Pengiriman Obat Pasien Umum, Asuransi, dan Perusahaan | Ya (kecuali Obat & Alkes OTC) | Petugas Farmasi (`pharmacist`) & Pengantar Obat RS (`courier`) |
| **Home Lab** | • Pengambilan Sampel di Rumah / Lokasi Pasien | Ya (Formulir Permintaan Lab / Pengantar Dokter) | Analis Lab (`lab_analyst`) |

### 3.2. Fitur Panggilan Darurat (*Emergency 24 Jam*)
* Pada halaman utama (*Home Screen*) aplikasi pasien tersedia tombol **Emergency 24 Jam** yang mencolok.
* Fitur ini **tidak melalui alur booking standar**, melainkan langsung membuka aksi cepat (*Direct Call* telepon seluler atau *Deep Link* WhatsApp) ke nomor darurat resmi RS Karitas Weetabula: **`0821-9982-6890`**.

### 3.3. Cakupan Lokasi & Kalkulasi Ongkos Kirim Farmasi
* **Validasi Wilayah:** Layanan hanya berlaku untuk radius sekitar **Kecamatan Kota Tambolaka** dari titik koordinat RS Karitas Weetabula (`Jl. Bulgur No. 1`). Sistem menghitung jarak menggunakan koordinat GPS pasien (`GeoPoint`). Jika melebihi batas radius maksimum yang ditetapkan admin, sistem menampilkan peringatan di luar area jangkauan.
* **Ongkos Kirim Home Farmasi:** Dihitung otomatis dengan rumus:
  $$\text{Total Ongkir} = \lceil \text{Jarak (km)} \rceil \times \text{Tarif per Km}$$
  Nilai $\text{Tarif per Km}$ dapat diubah sewaktu-waktu oleh Admin Home Care melalui pengaturan sistem.

### 3.4. Mekanisme Auto-Matching Petugas
* Ketika pesanan terkonfirmasi (setelah pembayaran/verifikasi resep selesai), *Cloud Functions* secara otomatis mencari petugas dengan kriteria:
  1. `role` sesuai dengan kategori layanan yang dipesan.
  2. Memiliki jadwal `shift` aktif pada hari dan jam kunjungan yang dipilih pasien.
  3. Status ketersediaan saat ini adalah `available` (tidak sedang menangani kunjungan lain di slot waktu yang sama).
* Jika terdapat lebih dari satu petugas yang memenuhi syarat, sistem memilih petugas dengan jumlah penugasan paling sedikit pada hari tersebut (*round-robin / least-loaded*).

### 3.5. Promo & Diskon
* Admin membuat daftar promo (contoh: *Promo Bulan Maret - Diskon 5%*), mengatur persentase/nominal potongan, minimum transaksi, kuota, dan masa berlaku.
* Pasien dapat melihat daftar promo aktif pada halaman *Checkout* dan memilih/mengklaim satu voucher promo untuk diterapkan pada total tagihan.

### 3.6. Metode Pembayaran
* **Tunai di Tempat (COD):** Pembayaran dibayarkan langsung kepada petugas lapangan (Perawat/Fisioterapis/Analis/Kurir RS) saat tiba di lokasi pasien. Petugas wajib menekan tombol konfirmasi terima tunai di aplikasi.
* **QRIS:** Sistem menghasilkan kode QRIS dinamis/statis RS Karitas Weetabula beserta nominal tagihan. Pembayaran diverifikasi otomatis (via *payment gateway* jika terintegrasi) atau verifikasi bukti bayar oleh Admin.

---

## 4. Alur Pengguna Utama (*User Flows*)

### Alur A: Pemesanan Layanan Kunjungan (Keperawatan, Fisioterapi, Home Lab)
1. Pasien memilih kategori layanan & paket tindakan, lalu menentukan alamat/pin peta dan jadwal kunjungan.
2. Sistem memvalidasi jarak alamat pasien terhadap radius layanan Kec. Kota Tambolaka.
3. Jika layanan mewajibkan resep/pengantar dokter, pasien mengunggah foto dokumen medis.
4. Pasien memilih voucher promo (opsional) dan metode pembayaran (**COD** atau **QRIS**).
5. Admin memverifikasi kelayakan dokumen medis (bila ada).
6. Sistem menjalankan **Auto-Matching** untuk menugaskan petugas yang `available` sesuai shift, lalu mengirim notifikasi push (FCM) ke petugas dan pasien.
7. Petugas menuju lokasi, memperbarui status tahapan (*Menuju Lokasi* $\rightarrow$ *Tiba* $\rightarrow$ *Selesai*), mengonfirmasi pembayaran (jika COD), serta menginput catatan medis/mengunggah hasil lab.
8. Pasien menerima notifikasi bahwa rekam tindakan/hasil lab sudah tersedia untuk dilihat dan diunduh.

### Alur B: Pemesanan Home Farmasi
1. Pasien memilih jenis layanan farmasi (OTC / PRB & Kronis / Umum, Asuransi, Perusahaan) dan mengunggah foto resep dokter (untuk non-OTC) atau daftar kebutuhan obat OTC.
2. Sistem menghitung jarak rumah pasien ke RS Karitas Weetabula untuk menentukan ongkos kirim otomatis ($\text{Jarak} \times \text{Tarif per Km}$).
3. Petugas Farmasi meninjau resep/pesanan, menginput rincian harga obat ke dalam tagihan, dan mengonfirmasi ketersediaan stok.
4. Pasien mengklaim promo (opsional) dan menyelesaikan konfirmasi pembayaran (**COD** atau **QRIS**).
5. Petugas Farmasi menyiapkan paket obat $\rightarrow$ Sistem melakukan **Auto-Matching** ke Pengantar Obat RS (`courier`) yang sedang `available`.
6. Pengantar Obat RS mengantar obat ke alamat pasien, mengonfirmasi penerimaan obat & pembayaran COD (jika tunai).

---

## 5. Spesifikasi Kebutuhan Fungsional (Functional Requirements)

| ID | Modul | Deskripsi Fitur | Prioritas |
| :--- | :--- | :--- | :---: |
| **FR-01** | Autentikasi & Profil | Registrasi/Login (Email/Password & No. HP OTP), manajemen profil pasien, penyimpanan multiple alamat dengan pin koordinat GPS, serta field opsional `no_rm_rs`. | High |
| **FR-02** | Emergency Call | Tombol akses cepat 1-klik untuk telepon langsung atau chat WhatsApp ke nomor darurat RS (`0821-9982-6890`). | High |
| **FR-03** | Katalog & Booking | Tampilan 4 kategori layanan beserta paket tindakan, pemilihan jadwal tanggal & jam, validasi radius Tambolaka, serta form unggah resep/surat pengantar. | High |
| **FR-04** | Kalkulator Ongkir | Perhitungan otomatis jarak rute/garis lurus dari RS Karitas Weetabula ke titik pasien untuk layanan Home Farmasi berdasarkan `tarif_per_km` dari admin. | High |
| **FR-05** | Promo & Klaim Voucher | Manajemen voucher promo oleh Admin serta antarmuka pemilihan/klaim promo oleh Pasien sebelum pembayaran. | Medium |
| **FR-06** | Pembayaran COD & QRIS | Pemrosesan transaksi menggunakan metode Tunai di Tempat (COD) dan QRIS, termasuk pencatatan status lunas. | High |
| **FR-07** | Manajemen Shift & Auto-Matching | Pengaturan jadwal shift petugas oleh Admin, toggle status `available/busy/off` oleh petugas, dan penugasan otomatis berbasis *Cloud Functions*. | High |
| **FR-08** | Pelacakan Status Real-Time | Timeline status pesanan yang terbarui secara langsung (*real-time stream* Firestore) disertai notifikasi FCM di setiap perubahan tahap. | High |
| **FR-09** | Rekam Tindakan & Hasil Lab | Form input catatan asuhan medis oleh Perawat/Fisioterapis dan fitur unggah file PDF/gambar hasil pemeriksaan oleh Analis Lab yang dapat diunduh Pasien. | High |
| **FR-10** | Export Data (SIMRS-Ready) | Fitur ekspor rekapitulasi kunjungan, tindakan medis, dan hasil lab ke format CSV/PDF oleh Admin untuk input ke SIMRS. | Medium |

---

## 6. Spesifikasi Kebutuhan Non-Fungsional
* **Performa & Real-Time:** Perubahan status pesanan dan penugasan petugas harus tersinkronisasi maksimal dalam waktu $< 2$ detik menggunakan *Firestore Snapshot Listeners*.
* **Keamanan Data Medis:** Seluruh file resep, surat pengantar, dan hasil lab di *Firebase Storage* wajib dilindungi dengan *Security Rules* sehingga hanya pasien pemilik data, petugas yang ditugaskan pada transaksi tersebut, dan admin RS yang dapat mengaksesnya.
* **Kesiapan Integrasi SIMRS (Decoupled Architecture):** Pada fase uji coba ini, database berdiri mandiri di Firebase, namun setiap entitas utama wajib menyimpan atribut standar (`no_rm_rs`, `service_code`, `icd_notes`, dan `is_exported_to_simrs`) agar siap dihubungkan ke API SIMRS RS Karitas Weetabula di fase berikutnya tanpa migrasi struktur ulang.