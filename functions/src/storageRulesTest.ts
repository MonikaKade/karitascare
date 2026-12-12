import fs from "node:fs";
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
  RulesTestEnvironment,
} from "@firebase/rules-unit-testing";

const projectId = "karitascare";
const storageRules = fs.readFileSync("../storage.rules", "utf8");
const emptyFile = new Uint8Array(0);
const oversizedFile = new Uint8Array(10 * 1024 * 1024 + 1);

async function runCase(
  label: string,
  operation: () => Promise<unknown>,
  expected: "allow" | "deny"
): Promise<void> {
  if (expected === "allow") {
    await assertSucceeds(operation());
    console.log(`PASS ALLOW | ${label}`);
  } else {
    await assertFails(operation());
    console.log(`PASS DENY | ${label}`);
  }
}

async function seedData(env: RulesTestEnvironment): Promise<void> {
  await env.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await db.collection("users").doc("patient-1").set({
      role: "patient",
      is_active: true,
    });
    await db.collection("users").doc("patient-2").set({
      role: "patient",
      is_active: true,
    });
    await db.collection("users").doc("nurse-1").set({
      role: "nurse",
      is_active: true,
    });
    await db.collection("users").doc("nurse-2").set({
      role: "nurse",
      is_active: true,
    });
    await db.collection("users").doc("lab-1").set({
      role: "lab_analyst",
      is_active: true,
    });
    await db.collection("users").doc("lab-2").set({
      role: "lab_analyst",
      is_active: true,
    });
    await db.collection("users").doc("physio-1").set({
      role: "physiotherapist",
      is_active: true,
    });
    await db.collection("users").doc("pharmacist-1").set({
      role: "pharmacist",
      is_active: true,
    });
    await db.collection("users").doc("courier-1").set({
      role: "courier",
      is_active: true,
    });
    await db.collection("users").doc("admin-1").set({
      role: "admin",
      is_active: true,
    });
    await db.collection("users").doc("inactive-1").set({
      role: "nurse",
      is_active: false,
    });

    await db.collection("bookings").doc("nurse-booking").set({
      patient_uid: "patient-1",
      category_id: "keperawatan",
      assigned_staff_uid: "nurse-1",
    });
    await db.collection("bookings").doc("lab-booking").set({
      patient_uid: "patient-1",
      category_id: "lab",
      assigned_staff_uid: "lab-1",
    });
    await db.collection("bookings").doc("physio-booking").set({
      patient_uid: "patient-1",
      category_id: "fisioterapi",
      assigned_staff_uid: "physio-1",
    });
    await db.collection("bookings").doc("pharmacy-booking").set({
      patient_uid: "patient-1",
      category_id: "farmasi",
      courier_uid: "courier-1",
    });
  });
}

async function main(): Promise<void> {
  const env = await initializeTestEnvironment({
    projectId,
    firestore: { host: "127.0.0.1", port: 8080 },
    storage: { host: "127.0.0.1", port: 9199, rules: storageRules },
  });

  await seedData(env);


  const patient = env.authenticatedContext("patient-1");
  const otherPatient = env.authenticatedContext("patient-2");
  const nurse = env.authenticatedContext("nurse-1");
  const lab = env.authenticatedContext("lab-1");
  const otherLab = env.authenticatedContext("lab-2");
  const physiotherapist = env.authenticatedContext("physio-1");
  const pharmacist = env.authenticatedContext("pharmacist-1");
  const courier = env.authenticatedContext("courier-1");
  const admin = env.authenticatedContext("admin-1");
  const inactive = env.authenticatedContext("inactive-1");
  const anonymous = env.unauthenticatedContext();

  await runCase(
    "patient uploads own prescription",
    () => patient.storage().ref("prescriptions/patient-1/nurse-booking/resep.pdf")
      .put(new Uint8Array([37]), { contentType: "application/pdf" }).then(() => undefined),
    "allow"
  );
  await runCase(
    "patient cannot access another patient's prescription",
    () => otherPatient.storage().ref("prescriptions/patient-1/nurse-booking/resep.pdf").getDownloadURL(),
    "deny"
  );
  await runCase(
    "assigned nurse uploads clinical attachment",
    () => nurse.storage().ref("clinical_attachments/patient-1/nurse-booking/catatan.png")
      .put(new Uint8Array([137, 80, 78, 71]), { contentType: "image/png" }).then(() => undefined),
    "allow"
  );
  await runCase(
    "assigned nurse reads clinical attachment",
    () => nurse.storage().ref("clinical_attachments/patient-1/nurse-booking/catatan.png").getDownloadURL(),
    "allow"
  );
  await runCase(
    "unassigned nurse cannot upload clinical attachment",
    () => env.authenticatedContext("nurse-2").storage()
      .ref("clinical_attachments/patient-1/nurse-booking/catatan.png")
      .put(new Uint8Array([137, 80, 78, 71]), { contentType: "image/png" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "assigned lab analyst uploads lab result",
    () => lab.storage().ref("lab_results/patient-1/lab-booking/hasil.pdf")
      .put(new Uint8Array([37]), { contentType: "application/pdf" }).then(() => undefined),
    "allow"
  );
  await runCase(
    "unassigned lab analyst cannot upload lab result",
    () => otherLab.storage().ref("lab_results/patient-1/lab-booking/hasil.pdf")
      .put(new Uint8Array([37]), { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "physiotherapist cannot upload lab result",
    () => physiotherapist.storage().ref("lab_results/patient-1/lab-booking/hasil.pdf")
      .put(new Uint8Array([37]), { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "pharmacist cannot access lab result",
    () => pharmacist.storage().ref("lab_results/patient-1/lab-booking/hasil.pdf").getDownloadURL(),
    "deny"
  );
  await runCase(
    "courier cannot access clinical attachment",
    () => courier.storage().ref("clinical_attachments/patient-1/nurse-booking/catatan.png").getDownloadURL(),
    "deny"
  );
  await runCase(
    "admin reads lab result",
    () => admin.storage().ref("lab_results/patient-1/lab-booking/hasil.pdf").getDownloadURL(),
    "allow"
  );
  await runCase(
    "anonymous cannot read prescription",
    () => anonymous.storage().ref("prescriptions/patient-1/nurse-booking/resep.pdf").getDownloadURL(),
    "deny"
  );
  await runCase(
    "inactive user cannot upload prescription",
    () => inactive.storage().ref("prescriptions/patient-1/nurse-booking/resep.pdf")
      .put(new Uint8Array([37]), { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "invalid MIME type is denied",
    () => patient.storage().ref("prescriptions/patient-1/nurse-booking/resep.exe")
      .put(new Uint8Array([77]), { contentType: "application/octet-stream" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "patient and booking mismatch is denied",
    () => patient.storage().ref("prescriptions/patient-2/pharmacy-booking/resep.pdf")
      .put(new Uint8Array([37]), { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "empty prescription is denied",
    () => patient.storage().ref("prescriptions/patient-1/nurse-booking/empty.pdf")
      .put(emptyFile, { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "oversized prescription is denied",
    () => patient.storage().ref("prescriptions/patient-1/nurse-booking/oversized.pdf")
      .put(oversizedFile, { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "empty payment proof is denied",
    () => patient.storage().ref("payment_proofs/patient-1/pharmacy-booking/empty.pdf")
      .put(emptyFile, { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "oversized payment proof is denied",
    () => patient.storage().ref("payment_proofs/patient-1/pharmacy-booking/oversized.pdf")
      .put(oversizedFile, { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "empty lab result is denied",
    () => lab.storage().ref("lab_results/patient-1/lab-booking/empty.pdf")
      .put(emptyFile, { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "oversized lab result is denied",
    () => lab.storage().ref("lab_results/patient-1/lab-booking/oversized.pdf")
      .put(oversizedFile, { contentType: "application/pdf" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "empty clinical attachment is denied",
    () => nurse.storage().ref("clinical_attachments/patient-1/nurse-booking/empty.png")
      .put(emptyFile, { contentType: "image/png" }).then(() => undefined),
    "deny"
  );
  await runCase(
    "oversized clinical attachment is denied",
    () => nurse.storage().ref("clinical_attachments/patient-1/nurse-booking/oversized.png")
      .put(oversizedFile, { contentType: "image/png" }).then(() => undefined),
    "deny"
  );


  await env.cleanup();
  console.log("Storage rules emulator tests completed successfully.");
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
