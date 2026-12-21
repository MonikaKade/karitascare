import { NotificationMessage, processBookingChange } from "./notificationLogic.js";

async function main(): Promise<void> {
  const sent: NotificationMessage[] = []; const cleared: string[] = [];
  const deps = { send: async (m: NotificationMessage) => { if (m.token === "invalid") throw { code: "messaging/registration-token-not-registered" }; if (m.token === "transient-error") throw { code: "messaging/internal-error" }; sent.push(m); }, clearToken: async (uid: string) => { cleared.push(uid); } };
  const base = { beforeStatus: "pending", afterStatus: "assigned", bookingId: "booking-1", bookingNumber: "KHC-001", patientUid: "patient-1", staffUid: "staff-1", tokens: { "patient-1": "patient-token", "staff-1": "staff-token" } };
  const valid = await processBookingChange(base, deps); if (valid.sent.length !== 2) throw new Error("valid recipients failed");
  const patientMessage = sent.find((message) => message.token === "patient-token");
  if (patientMessage?.data.booking_id !== "booking-1" || patientMessage.data.patient_uid !== "patient-1") throw new Error("patient notification payload is missing booking ownership");
  const duplicate = await processBookingChange({ ...base, beforeStatus: "assigned" }, deps); if (duplicate.sent.length !== 0) throw new Error("duplicate status emitted notification");
  const invalid = await processBookingChange({ ...base, tokens: { "patient-1": "invalid", "staff-1": "transient-error" } }, deps); if (invalid.invalid.length !== 1 || cleared[0] !== "patient-1" || invalid.skipped.length !== 1) throw new Error("token error handling failed");
  const noToken = await processBookingChange({ ...base, tokens: { "staff-1": "staff-token" } }, deps); if (noToken.sent.length !== 1 || noToken.skipped.length !== 1) throw new Error("missing token handling failed");
  const unrelated = await processBookingChange({ ...base, afterStatus: "draft" }, deps); if (unrelated.sent.length !== 0) throw new Error("unrelated status emitted notification");
  console.log("FCM mock tests passed");
}
main().catch((error: unknown) => { console.error(error); process.exit(1); });
