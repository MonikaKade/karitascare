import { Timestamp, getFirestore } from "firebase-admin/firestore";
import { getApps, initializeApp } from "firebase-admin/app";

const projectId = process.env.GCLOUD_PROJECT || "karitascare";
const suffix = `${Date.now()}-${Math.random().toString(36).slice(2)}`;
const bookingId = `fr10-latest-booking-${suffix}`;
const patientUid = `fr10-latest-patient-${suffix}`;

function requireEmulator(): void {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error("Set FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 before running this test.");
  }
}

async function main(): Promise<void> {
  requireEmulator();
  if (getApps().length === 0) initializeApp({ projectId });
  const db = getFirestore();
  const older = Timestamp.fromDate(new Date("2026-12-12T01:00:00.000Z"));
  const newer = Timestamp.fromDate(new Date("2026-12-12T02:00:00.000Z"));

  await Promise.all([
    db.collection("medical_records").doc(`fr10-old-${suffix}`).set({
      booking_id: bookingId,
      patient_uid: patientUid,
      created_at: older,
      clinical_notes: "older",
    }),
    db.collection("medical_records").doc(`fr10-new-${suffix}`).set({
      booking_id: bookingId,
      patient_uid: patientUid,
      created_at: newer,
      clinical_notes: "newer",
    }),
  ]);

  const snapshot = await db
    .collection("medical_records")
    .where("booking_id", "==", bookingId)
    .orderBy("created_at", "desc")
    .limit(1)
    .get();
  if (snapshot.docs.length !== 1 || snapshot.docs[0].data().clinical_notes !== "newer") {
    throw new Error("Admin medical record query did not return the newest record.");
  }
  console.log("PASS admin medical record query returns newest created_at record.");
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
