export interface NotificationMessage { token: string; title: string; body: string; data: Record<string, string>; }
export interface NotificationResult { sent: string[]; skipped: string[]; invalid: string[]; }
export interface NotificationDependencies { send(message: NotificationMessage): Promise<void>; clearToken(uid: string): Promise<void>; }
export interface BookingChange {
  beforeStatus?: string; afterStatus?: string; beforeCourierUid?: string; afterCourierUid?: string;
  bookingId: string; bookingNumber: string; patientUid?: string; staffUid?: string; courierUid?: string;
  categoryId?: string; adminUids?: string[]; tokens: Record<string, string | undefined>;
}

function messageFor(change: BookingChange, uid: string): NotificationMessage | null {
  const status = change.afterStatus;
  let title = ""; let body = "";
  if (status === "assigned" && uid === change.staffUid) { title = "Tugas Kunjungan Baru"; body = `Anda ditugaskan untuk pesanan ${change.bookingNumber}.`; }
  else if (status === "assigned" && uid === change.patientUid) { title = "Petugas Telah Ditugaskan"; body = `Petugas RS Karitas siap melayani pesanan ${change.bookingNumber}.`; }
  else if (status === "searching_staff" && change.categoryId === "farmasi" && uid === change.courierUid) { title = "Pengantaran Obat Baru"; body = `Paket obat ${change.bookingNumber} siap diantar ke pasien.`; }
  else if (status === "waiting_payment" && change.categoryId === "farmasi" && uid === change.patientUid) { title = "Tagihan Obat Siap Dibayar"; body = `Rincian obat untuk pesanan ${change.bookingNumber} sudah siap.`; }
  else if (status === "on_the_way" && uid === change.patientUid) { title = "Petugas Dalam Perjalanan"; body = `Petugas/Kurir RS Karitas sedang menuju lokasi Anda (${change.bookingNumber}).`; }
  else if (status === "in_progress" && uid === change.patientUid) { title = "Layanan Sedang Berlangsung"; body = `Tindakan layanan untuk pesanan ${change.bookingNumber} sedang berlangsung.`; }
  else if (status === "completed" && uid === change.patientUid) { title = "Layanan Selesai"; body = `Pesanan ${change.bookingNumber} telah selesai. Cek catatan medis/hasil lab Anda.`; }
  else if (status === "cancelled" && uid === change.patientUid) { title = "Pesanan Dibatalkan"; body = `Pesanan ${change.bookingNumber} dibatalkan. Silakan cek detail di aplikasi.`; }
  else if (status === "pending_verification" && change.adminUids?.includes(uid)) { title = "Pesanan Baru Perlu Verifikasi"; body = `Pesanan ${change.bookingNumber} menunggu verifikasi resep/dokumen.`; }
  else return null;
  const token = change.tokens[uid];
  return token ? {
    token,
    title,
    body,
    data: {
      booking_id: change.bookingId,
      ...(change.patientUid ? { patient_uid: change.patientUid } : {}),
    },
  } : null;
}

export async function processBookingChange(change: BookingChange, deps: NotificationDependencies): Promise<NotificationResult> {
  const result: NotificationResult = { sent: [], skipped: [], invalid: [] };
  if (!change.afterStatus || (change.beforeStatus === change.afterStatus && change.beforeCourierUid === change.afterCourierUid)) return result;
  const ids = new Set<string>([change.patientUid, change.staffUid, change.courierUid, ...(change.adminUids ?? [])].filter((uid): uid is string => Boolean(uid)));
  for (const uid of ids) {
    const message = messageFor(change, uid);
    if (!message) { result.skipped.push(uid); continue; }
    try { await deps.send(message); result.sent.push(uid); }
    catch (error) {
      const code = (error as { code?: string }).code;
      if (code === "messaging/registration-token-not-registered" || code === "messaging/invalid-registration-token") { await deps.clearToken(uid); result.invalid.push(uid); }
      else result.skipped.push(uid);
    }
  }
  return result;
}
