import { getFirestore } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import { logger } from "firebase-functions/v2";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { BookingChange, processBookingChange } from "./notificationLogic.js";

const db = getFirestore();
const messaging = getMessaging();

export const onBookingStatusChanged = onDocumentWritten("bookings/{bookingId}", async (event) => {
  const after = event.data?.after;
  if (!after?.exists) return;
  const before = event.data?.before;
  const patientUid = after.get("patient_uid") as string | undefined;
  const staffUid = after.get("assigned_staff_uid") as string | undefined;
  const courierUid = after.get("courier_uid") as string | undefined;
  const recipients = new Set<string>([patientUid, staffUid, courierUid].filter((uid): uid is string => Boolean(uid)));
  let adminUids: string[] = [];
  if (after.get("status") === "pending_verification") {
    const admins = await db.collection("users").where("role", "==", "admin").where("is_active", "==", true).get();
    adminUids = admins.docs.map((doc) => doc.id);
    adminUids.forEach((uid) => recipients.add(uid));
  }
  const tokenDocs = await Promise.all([...recipients].map(async (uid) => [uid, await db.collection("users").doc(uid).get()] as const));
  const tokens: Record<string, string | undefined> = {};
  for (const [uid, doc] of tokenDocs) tokens[uid] = doc.get("fcm_token") as string | undefined;
  const change: BookingChange = {
    beforeStatus: before?.get("status") as string | undefined,
    afterStatus: after.get("status") as string | undefined,
    beforeCourierUid: before?.get("courier_uid") as string | undefined,
    afterCourierUid: courierUid,
    bookingId: after.id,
    bookingNumber: (after.get("booking_number") as string) ?? after.id,
    patientUid, staffUid, courierUid,
    categoryId: after.get("category_id") as string | undefined,
    adminUids,
    tokens,
  };
  const result = await processBookingChange(change, {
    send: async (message) => { await messaging.send({ token: message.token, notification: { title: message.title, body: message.body }, data: message.data }); },
    clearToken: async (uid) => { await db.collection("users").doc(uid).update({ fcm_token: "" }); },
  });
  if (result.invalid.length || result.skipped.length) logger.warn("FCM delivery completed with skipped or invalid tokens", result);
});
