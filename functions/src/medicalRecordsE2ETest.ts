import fs from "node:fs";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from "@firebase/rules-unit-testing";

const projectId = "karitascare";
const firestoreRules = fs.readFileSync("../firestore.rules", "utf8");
const storageRules = fs.readFileSync("../storage.rules", "utf8");
const suffix = Date.now().toString(36);
const patientUid = `mr-patient-${suffix}`;
const otherPatientUid = `mr-other-${suffix}`;
const nurseUid = `mr-nurse-${suffix}`;
const reassignedNurseUid = `mr-reassigned-${suffix}`;
const labUid = `mr-lab-${suffix}`;
const pharmacistUid = `mr-pharmacist-${suffix}`;
const courierUid = `mr-courier-${suffix}`;
const bookingId = `mr-booking-${suffix}`;
const recordId = `mr-record-${suffix}`;
const clinicalPath = `clinical_attachments/${patientUid}/${bookingId}/wound.png`;

async function main(): Promise<void> {
  const env = await initializeTestEnvironment({
    projectId,
    firestore: { host: "127.0.0.1", port: 8080, rules: firestoreRules },
    storage: { host: "127.0.0.1", port: 9199, rules: storageRules },
  });

  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    const users = [
      [patientUid, "patient"],
      [otherPatientUid, "patient"],
      [nurseUid, "nurse"],
      [reassignedNurseUid, "nurse"],
      [labUid, "lab_analyst"],
      [pharmacistUid, "pharmacist"],
      [courierUid, "courier"],
    ] as const;
    await Promise.all(
      users.map(([uid, role]) =>
        db.collection("users").doc(uid).set({ uid, role, is_active: true })
      )
    );
    await db.collection("bookings").doc(bookingId).set({
      patient_uid: patientUid,
      category_id: "keperawatan",
      assigned_staff_uid: nurseUid,
      status: "assigned",
    });
  });

  const patient = env.authenticatedContext(patientUid);
  const otherPatient = env.authenticatedContext(otherPatientUid);
  const nurse = env.authenticatedContext(nurseUid);
  const lab = env.authenticatedContext(labUid);
  const pharmacist = env.authenticatedContext(pharmacistUid);
  const courier = env.authenticatedContext(courierUid);
  const record = {
    booking_id: bookingId,
    patient_uid: patientUid,
    staff_uid: nurseUid,
    staff_name: "Emulator Nurse",
    record_type: "nursing_note",
    clinical_notes: "Dummy clinical note for emulator E2E.",
    attachment_urls: [clinicalPath],
  };

  await assertSucceeds(
    nurse.storage().ref(clinicalPath).put(new Uint8Array([137, 80, 78, 71]), {
      contentType: "image/png",
    }).then(() => undefined)
  );
  console.log("PASS assigned staff uploads the clinical file");

  await assertSucceeds(nurse.firestore().collection("medical_records").doc(recordId).set(record));
  console.log("PASS assigned staff writes consistent medical metadata");

  const patientRecord = await assertSucceeds(
    patient.firestore().collection("medical_records").doc(recordId).get()
  );
  if (!patientRecord.exists || patientRecord.data()?.attachment_urls?.[0] !== clinicalPath) {
    throw new Error("Patient metadata did not preserve the Storage path.");
  }
  console.log("PASS patient reads metadata with matching patient/booking/path");
  await assertSucceeds(patient.storage().ref(clinicalPath).getDownloadURL());
  console.log("PASS patient reads the uploaded clinical file");

  await assertFails(otherPatient.firestore().collection("medical_records").doc(recordId).get());
  console.log("PASS another patient cannot read metadata");
  await assertFails(otherPatient.storage().ref(clinicalPath).getDownloadURL());
  console.log("PASS another patient cannot read the file");

  await assertFails(lab.firestore().collection("medical_records").doc(recordId).get());
  await assertFails(pharmacist.storage().ref(clinicalPath).getDownloadURL());
  await assertFails(courier.storage().ref(clinicalPath).getDownloadURL());
  console.log("PASS pharmacist, courier, and unrelated clinical role are denied");

  await assertFails(
    nurse.firestore().collection("medical_records").doc(`${recordId}-bad-path`).set({
      ...record,
      attachment_urls: [`clinical_attachments/${patientUid}/wrong-booking/wound.png`],
    })
  );
  console.log("PASS inconsistent metadata path is denied");

  const oversizedFile = new Uint8Array(10 * 1024 * 1024 + 1);
  await assertFails(
    nurse.storage().ref(`clinical_attachments/${patientUid}/${bookingId}/oversized.png`)
      .put(oversizedFile, { contentType: "image/png" })
      .then(() => undefined)
  );
  console.log("PASS oversized clinical file is denied");

  await env.withSecurityRulesDisabled(async (context) => {
    await context.firestore().collection("bookings").doc(bookingId).update({
      assigned_staff_uid: reassignedNurseUid,
    });
  });
  await assertFails(nurse.firestore().collection("medical_records").doc(recordId).get());
  await assertFails(nurse.storage().ref(clinicalPath).getDownloadURL());
  console.log("PASS revoked staff loses Firestore and Storage access");

  await env.cleanup();
  console.log("Medical records emulator E2E completed successfully.");
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
