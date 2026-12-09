import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { logger } from "firebase-functions/v2";
import { onDocumentWritten } from "firebase-functions/v2/firestore";

const db = getFirestore();
const messaging = getMessaging();

async function sendToUser(
  uid: string | null | undefined,
  title: string,
  body: string,
  bookingId: string
): Promise<void> {
  if (!uid) return;
  const userDoc = await db.collection("users").doc(uid).get();
  const token = userDoc.get("fcm_token") as string | undefined;
  if (!token) return;

  try {
    await messaging.send({
      token,
      notification: { title, body },
      data: { booking_id: bookingId },
    });
  } catch (err) {
    logger.warn(`Failed sending FCM to user ${uid}`, err);
  }
}

async function sendToAdmins(
  title: string,
  body: string,
  bookingId: string
): Promise<void> {
  const adminsSnap = await db
    .collection("users")
    .where("role", "==", "admin")
    .where("is_active", "==", true)
    .get();

  const tokens = adminsSnap.docs
    .map((d) => d.get("fcm_token") as string | undefined)
    .filter((t): t is string => Boolean(t && t.length > 0));

  if (tokens.length === 0) return;

  try {
    await messaging.sendEachForMulticast({
      tokens,
      notification: { title, body },
      data: { booking_id: bookingId },
    });
  } catch (err) {
    logger.warn("Failed sending FCM to admins", err);
  }
}

export const onBookingStatusChanged = onDocumentWritten(
  "bookings/{bookingId}",
  async (event) => {
    const after = event.data?.after;
    if (!after?.exists) return;

    const beforeStatus = event.data?.before?.get("status") as string | undefined;
    const afterStatus = after.get("status") as string | undefined;
    if (!afterStatus || beforeStatus === afterStatus) return;

    const bookingNumber = (after.get("booking_number") as string) ?? after.id;
    const patientUid = after.get("patient_uid") as string | undefined;
    const staffUid = after.get("assigned_staff_uid") as string | undefined;
    const courierUid = after.get("courier_uid") as string | undefined;
    const categoryId = after.get("category_id") as string | undefined;

    if (afterStatus === "pending_verification") {
      await sendToAdmins(
        "Pesanan Baru Perlu Verifikasi",
        `Pesanan ${bookingNumber} menunggu verifikasi resep/dokumen.`,
        after.id
      );
      return;
    }

    if (afterStatus === "waiting_payment" && categoryId === "farmasi") {
      await sendToUser(
        patientUid,
        "Tagihan Obat Siap Dibayar",
        `Rincian obat untuk pesanan ${bookingNumber} sudah siap.`,
        after.id
      );
      return;
    }

    if (afterStatus === "assigned") {
      await sendToUser(
        staffUid,
        "Tugas Kunjungan Baru",
        `Anda ditugaskan untuk pesanan ${bookingNumber}.`,
        after.id
      );
      await sendToUser(
        patientUid,
        "Petugas Telah Ditugaskan",
        `Petugas RS Karitas siap melayani pesanan ${bookingNumber}.`,
        after.id
      );
      return;
    }

    if (afterStatus === "searching_staff" && categoryId === "farmasi") {
      await sendToUser(
        courierUid,
        "Pengantaran Obat Baru",
        `Paket obat ${bookingNumber} siap diantar ke pasien.`,
        after.id
      );
      return;
    }

    if (afterStatus === "on_the_way") {
      await sendToUser(
        patientUid,
        "Petugas Dalam Perjalanan",
        `Petugas/Kurir RS Karitas sedang menuju lokasi Anda (${bookingNumber}).`,
        after.id
      );
      return;
    }

    if (afterStatus === "in_progress") {
      await sendToUser(
        patientUid,
        "Layanan Sedang Berlangsung",
        `Tindakan layanan untuk pesanan ${bookingNumber} sedang berlangsung.`,
        after.id
      );
      return;
    }

    if (afterStatus === "completed") {
      await sendToUser(
        patientUid,
        "Layanan Selesai",
        `Pesanan ${bookingNumber} telah selesai. Cek catatan medis/hasil lab Anda.`,
        after.id
      );
      return;
    }

    if (afterStatus === "cancelled") {
      await sendToUser(
        patientUid,
        "Pesanan Dibatalkan",
        `Pesanan ${bookingNumber} dibatalkan. Silakan cek detail di aplikasi.`,
        after.id
      );
    }
  }
);
