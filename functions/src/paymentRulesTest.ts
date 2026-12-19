import { getApps, initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";

const projectId = "karitascare";
// Keep this harness local-only even when it is launched without shell env vars.
// Do not allow the Admin SDK to fall back to Application Default Credentials.
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST ?? "127.0.0.1:9099";
const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST ?? "127.0.0.1:8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST = authHost;
process.env.FIRESTORE_EMULATOR_HOST = firestoreHost;
process.env.GCLOUD_PROJECT ??= projectId;

if (getApps().length === 0) {
  initializeApp({ projectId });
}

const db = getFirestore();

interface AuthResult {
  uid: string;
  token: string;
}

async function signUp(email: string): Promise<AuthResult> {
  let response = await fetch(
    `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        email,
        password: "Password123!",
        returnSecureToken: true,
      }),
    }
  );
  let body = (await response.json()) as {
    localId: string;
    idToken: string;
    error?: { message?: string };
  };
  if (!response.ok && body.error?.message === "EMAIL_EXISTS") {
    response = await fetch(
      `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          email,
          password: "Password123!",
          returnSecureToken: true,
        }),
      }
    );
    body = (await response.json()) as typeof body;
  }
  if (!response.ok) throw new Error(JSON.stringify(body));
  return { uid: body.localId, token: body.idToken };
}

async function firestoreRequest(
  token: string,
  method: "GET" | "POST" | "PATCH" | "DELETE",
  path: string,
  fields?: Record<string, unknown>,
  updateMask?: string[]
): Promise<{ ok: boolean; status: number; body: unknown }> {
  const mask = updateMask?.map((field) => `updateMask.fieldPaths=${field}`).join("&");
  const url =
    `http://${firestoreHost}/v1/projects/${projectId}/databases/(default)/documents${path}` +
    (mask ? `?${mask}` : "");
  const response = await fetch(url, {
    method,
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: fields === undefined ? undefined : JSON.stringify({ fields }),
  });
  let data: unknown = null;
  try {
    data = await response.json();
  } catch {
    data = null;
  }
  return { ok: response.ok, status: response.status, body: data };
}

async function firestoreCommit(
  token: string,
  writes: Record<string, unknown>[]
): Promise<{ ok: boolean; status: number; body: unknown }> {
  const response = await fetch(
    `http://${firestoreHost}/v1/projects/${projectId}/databases/(default)/documents:commit`,
    {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({ writes }),
    }
  );
  let data: unknown = null;
  try {
    data = await response.json();
  } catch {
    data = null;
  }
  return { ok: response.ok, status: response.status, body: data };
}

function denyMessage(result: { ok: boolean; status: number; body: unknown }): string {
  if (result.ok) return "unexpectedly allowed";
  const body = result.body as { error?: { message?: string } } | null;
  return body?.error?.message || `HTTP ${result.status}`;
}

async function runCase(
  label: string,
  operation: () => Promise<{ ok: boolean; status: number; body: unknown }>,
  expected: "allow" | "deny"
): Promise<void> {
  const result = await operation();
  const passed =
    expected === "allow" ? result.ok : !result.ok;
  if (!passed) {
    throw new Error(
      `${label}: expected ${expected}, got HTTP ${result.status}: ${JSON.stringify(result.body)}`
    );
  }
  console.log(
    `${expected === "allow" ? "PASS ALLOW" : "PASS DENY"} | ${label} | HTTP ${result.status}` +
      (expected === "deny" ? ` | ${denyMessage(result)}` : "")
  );
}

async function main(): Promise<void> {
  const patient = await signUp("payment.patient@karitascare.id");
  const otherPatient = await signUp("payment.other@karitascare.id");
  const assignedStaff = await signUp("payment.staff@karitascare.id");
  const unassignedStaff = await signUp("payment.staff-other@karitascare.id");
  const unassignedCourier = await signUp("payment.courier-other@karitascare.id");
  const assignedCourier = await signUp("payment.courier-assigned@karitascare.id");
  const admin = await signUp("payment.admin@karitascare.id");
  const pharmacist = await signUp("payment.pharmacist@karitascare.id");

  await db.collection("users").doc(patient.uid).set({
    role: "patient",
    full_name: "Payment Patient",
    email: "payment.patient@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(otherPatient.uid).set({
    role: "patient",
    full_name: "Other Patient",
    email: "payment.other@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(assignedStaff.uid).set({
    role: "nurse",
    full_name: "Assigned Staff",
    email: "payment.staff@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(unassignedStaff.uid).set({
    role: "nurse",
    full_name: "Unassigned Staff",
    email: "payment.staff-other@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(unassignedCourier.uid).set({
    role: "courier",
    full_name: "Unassigned Courier",
    email: "payment.courier-other@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(assignedCourier.uid).set({
    role: "courier",
    full_name: "Assigned Courier",
    email: "payment.courier-assigned@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(admin.uid).set({
    role: "admin",
    full_name: "Payment Admin",
    email: "payment.admin@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(pharmacist.uid).set({
    role: "pharmacist",
    full_name: "Payment Pharmacist",
    email: "payment.pharmacist@karitascare.id",
    is_active: true,
  });

  await db.collection("bookings").doc("payment-own-cod").set({
    booking_number: "KHC-PAY-COD",
    patient_uid: patient.uid,
    category_id: "keperawatan",
    assigned_staff_uid: assignedStaff.uid,
    courier_uid: assignedCourier.uid,
    status: "assigned",
    pricing: { grand_total: 250000 },
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("payments").doc("payment-own-cod").set({
    booking_id: "payment-own-cod",
    patient_uid: patient.uid,
    method: "cod",
    amount: 250000,
    status: "unpaid",
    qris_proof_url: null,
    collected_by_uid: null,
    paid_at: null,
  });
  await db.collection("payments").doc("payment-own-cod-staff").set({
    booking_id: "payment-own-cod",
    patient_uid: patient.uid,
    method: "cod",
    amount: 250000,
    status: "unpaid",
    qris_proof_url: null,
    collected_by_uid: null,
    paid_at: null,
  });
  await db.collection("payments").doc("payment-own-cod-courier").set({
    booking_id: "payment-own-cod",
    patient_uid: patient.uid,
    method: "cod",
    amount: 250000,
    status: "unpaid",
    qris_proof_url: null,
    collected_by_uid: null,
    paid_at: null,
  });

  await db.collection("bookings").doc("payment-other").set({
    booking_number: "KHC-PAY-OTHER",
    patient_uid: otherPatient.uid,
    category_id: "keperawatan",
    status: "assigned",
    pricing: { grand_total: 300000 },
    payment_summary: { method: "qris", status: "pending_check" },
  });
  await db.collection("payments").doc("payment-other").set({
    booking_id: "payment-other",
    patient_uid: otherPatient.uid,
    method: "qris",
    amount: 300000,
    status: "pending_verification",
    qris_proof_url: "https://example.invalid/other-proof.jpg",
    collected_by_uid: null,
    paid_at: null,
  });

  await db.collection("bookings").doc("payment-own-qris-paid").set({
    booking_number: "KHC-PAY-QRIS-PAID",
    patient_uid: patient.uid,
    category_id: "lab",
    status: "completed",
    pricing: { grand_total: 190000 },
    payment_summary: { method: "qris", status: "paid" },
  });
  await db.collection("payments").doc("payment-own-qris-paid").set({
    booking_id: "payment-own-qris-paid",
    patient_uid: patient.uid,
    method: "qris",
    amount: 190000,
    status: "paid",
    qris_proof_url: "https://example.invalid/paid-proof.jpg",
    collected_by_uid: admin.uid,
    paid_at: "paid",
  });

  await db.collection("bookings").doc("payment-own-qris-unpaid").set({
    booking_number: "KHC-PAY-QRIS-PENDING",
    patient_uid: patient.uid,
    category_id: "lab",
    status: "waiting_payment",
    pricing: { grand_total: 180000 },
    payment_summary: { method: "qris", status: "pending_check" },
  });
  await db.collection("payments").doc("payment-own-qris-unpaid").set({
    booking_id: "payment-own-qris-unpaid",
    patient_uid: patient.uid,
    method: "qris",
    amount: 180000,
    status: "pending_verification",
    qris_proof_url: "https://example.invalid/pending-proof.jpg",
    collected_by_uid: null,
    paid_at: null,
  });

  await db.collection("bookings").doc("payment-cancelled").set({
    booking_number: "KHC-PAY-CANCELLED",
    patient_uid: patient.uid,
    category_id: "keperawatan",
    assigned_staff_uid: assignedStaff.uid,
    courier_uid: assignedCourier.uid,
    status: "cancelled",
    pricing: { grand_total: 160000 },
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("payments").doc("payment-cancelled").set({
    booking_id: "payment-cancelled",
    patient_uid: patient.uid,
    method: "cod",
    amount: 160000,
    status: "unpaid",
    qris_proof_url: null,
    collected_by_uid: null,
    paid_at: null,
  });

  await db.collection("payments").doc("payment-cancelled-qris").set({
    booking_id: "payment-cancelled",
    patient_uid: patient.uid,
    method: "qris",
    amount: 160000,
    status: "pending_verification",
    qris_proof_url: "https://example.invalid/cancelled-proof.jpg",
    collected_by_uid: null,
    paid_at: null,
  });

  await db.collection("bookings").doc("payment-searching-courier").set({
    booking_number: "KHC-PAY-SEARCHING",
    patient_uid: patient.uid,
    category_id: "farmasi",
    courier_uid: assignedCourier.uid,
    status: "searching_staff",
    pricing: { grand_total: 175000 },
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("payments").doc("payment-searching-courier").set({
    booking_id: "payment-searching-courier",
    patient_uid: patient.uid,
    method: "cod",
    amount: 175000,
    status: "unpaid",
    qris_proof_url: null,
    collected_by_uid: null,
    paid_at: null,
  });
  await db.collection("bookings").doc("payment-batch-cod").set({
    booking_number: "KHC-PAY-BATCH-COD",
    patient_uid: patient.uid,
    category_id: "keperawatan",
    assigned_staff_uid: assignedStaff.uid,
    status: "assigned",
    pricing: { grand_total: 205000 },
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("payments").doc("payment-batch-cod").set({
    booking_id: "payment-batch-cod",
    patient_uid: patient.uid,
    method: "cod",
    amount: 205000,
    status: "unpaid",
    qris_proof_url: null,
    collected_by_uid: null,
    paid_at: null,
  });
  await db.collection("bookings").doc("payment-batch-qris").set({
    booking_number: "KHC-PAY-BATCH-QRIS",
    patient_uid: patient.uid,
    category_id: "lab",
    status: "waiting_payment",
    pricing: { grand_total: 185000 },
    payment_summary: { method: "qris", status: "pending_check" },
  });
  await db.collection("payments").doc("payment-batch-qris").set({
    booking_id: "payment-batch-qris",
    patient_uid: patient.uid,
    method: "qris",
    amount: 185000,
    status: "pending_verification",
    qris_proof_url: "https://example.invalid/batch-proof.jpg",
    collected_by_uid: null,
    paid_at: null,
  });
  await db.collection("bookings").doc("payment-cod-courier-test").set({
    booking_number: "KHC-PAY-COURIER-TEST",
    patient_uid: patient.uid,
    category_id: "farmasi",
    courier_uid: assignedCourier.uid,
    status: "searching_staff",
    pricing: { grand_total: 195000 },
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("payments").doc("payment-cod-courier-test").set({
    booking_id: "payment-cod-courier-test",
    patient_uid: patient.uid,
    method: "cod",
    amount: 195000,
    status: "unpaid",
    qris_proof_url: null,
    collected_by_uid: null,
    paid_at: null,
  });
  await db.collection("bookings").doc("payment-summary-no-payment").set({
    booking_number: "KHC-PAY-NO-PAYMENT",
    patient_uid: patient.uid,
    category_id: "keperawatan",
    assigned_staff_uid: assignedStaff.uid,
    courier_uid: assignedCourier.uid,
    status: "assigned",
    pricing: { grand_total: 200000 },
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("bookings").doc("payment-searching-summary").set({
    booking_number: "KHC-PAY-SEARCHING-SUMMARY",
    patient_uid: patient.uid,
    category_id: "farmasi",
    courier_uid: assignedCourier.uid,
    status: "searching_staff",
    pricing: { grand_total: 180000 },
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("payments").doc("payment-searching-summary").set({
    booking_id: "payment-searching-summary",
    patient_uid: patient.uid,
    method: "cod",
    amount: 180000,
    status: "paid",
    qris_proof_url: null,
    collected_by_uid: assignedCourier.uid,
    paid_at: "2026-12-12T03:09:00Z",
  });
  await db.collection("bookings").doc("payment-pharmacy-unpaid").set({
    booking_number: "KHC-PAY-PHARMACY-UNPAID",
    patient_uid: patient.uid,
    category_id: "farmasi",
    status: "waiting_payment",
    pricing: {
      service_subtotal: 100000,
      delivery_fee: 10000,
      discount_amount: 0,
      grand_total: 110000,
    },
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("payments").doc("payment-pharmacy-unpaid").set({
    booking_id: "payment-pharmacy-unpaid",
    patient_uid: patient.uid,
    method: "cod",
    amount: 110000,
    status: "unpaid",
    qris_proof_url: null,
    collected_by_uid: null,
    paid_at: null,
  });
  await db.collection("bookings").doc("payment-pharmacy-paid").set({
    booking_number: "KHC-PAY-PHARMACY-PAID",
    patient_uid: patient.uid,
    category_id: "farmasi",
    status: "on_the_way",
    pricing: {
      service_subtotal: 120000,
      delivery_fee: 15000,
      discount_amount: 0,
      grand_total: 135000,
    },
    payment_summary: { method: "cod", status: "paid" },
  });
  await db.collection("payments").doc("payment-pharmacy-paid").set({
    booking_id: "payment-pharmacy-paid",
    patient_uid: patient.uid,
    method: "cod",
    amount: 135000,
    status: "paid",
    qris_proof_url: null,
    collected_by_uid: assignedCourier.uid,
    paid_at: "2026-12-12T03:20:00Z",
  });
  await db.collection("bookings").doc("courier-complete-paid").set({
    booking_number: "KHC-COURIER-COMPLETE-PAID",
    patient_uid: patient.uid,
    category_id: "farmasi",
    courier_uid: assignedCourier.uid,
    status: "on_the_way",
    payment_summary: { method: "cod", status: "paid" },
  });
  await db.collection("payments").doc("courier-complete-paid").set({
    booking_id: "courier-complete-paid",
    patient_uid: patient.uid,
    method: "cod",
    amount: 150000,
    status: "paid",
    qris_proof_url: null,
    collected_by_uid: assignedCourier.uid,
    paid_at: "2026-12-12T03:40:00Z",
  });
  await db.collection("bookings").doc("courier-complete-unpaid").set({
    booking_number: "KHC-COURIER-COMPLETE-UNPAID",
    patient_uid: patient.uid,
    category_id: "farmasi",
    courier_uid: assignedCourier.uid,
    status: "on_the_way",
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("payments").doc("courier-complete-unpaid").set({
    booking_id: "courier-complete-unpaid",
    patient_uid: patient.uid,
    method: "cod",
    amount: 150000,
    status: "unpaid",
    qris_proof_url: null,
    collected_by_uid: null,
    paid_at: null,
  });
  await db.collection("bookings").doc("courier-complete-missing").set({
    booking_number: "KHC-COURIER-COMPLETE-MISSING",
    patient_uid: patient.uid,
    category_id: "farmasi",
    courier_uid: assignedCourier.uid,
    status: "on_the_way",
    payment_summary: { method: "cod", status: "paid" },
  });
  await db.collection("bookings").doc("courier-complete-unassigned").set({
    booking_number: "KHC-COURIER-COMPLETE-UNASSIGNED",
    patient_uid: patient.uid,
    category_id: "farmasi",
    courier_uid: assignedCourier.uid,
    status: "on_the_way",
    payment_summary: { method: "cod", status: "paid" },
  });
  await db.collection("payments").doc("courier-complete-unassigned").set({
    booking_id: "courier-complete-unassigned",
    patient_uid: patient.uid,
    method: "cod",
    amount: 150000,
    status: "paid",
    qris_proof_url: null,
    collected_by_uid: assignedCourier.uid,
    paid_at: "2026-12-12T03:41:00Z",
  });
  await db.collection("bookings").doc("courier-complete-repeat").set({
    booking_number: "KHC-COURIER-COMPLETE-REPEAT",
    patient_uid: patient.uid,
    category_id: "farmasi",
    courier_uid: assignedCourier.uid,
    status: "completed",
    payment_summary: { method: "cod", status: "paid" },
  });
  await db.collection("payments").doc("courier-complete-repeat").set({
    booking_id: "courier-complete-repeat",
    patient_uid: patient.uid,
    method: "cod",
    amount: 150000,
    status: "paid",
    qris_proof_url: null,
    collected_by_uid: assignedCourier.uid,
    paid_at: "2026-12-12T03:42:00Z",
  });

  await db.collection("bookings").doc("payment-test-own-created").set({
    booking_number: "KHC-PAY-CREATE",
    patient_uid: patient.uid,
    category_id: "keperawatan",
    status: "waiting_payment",
    pricing: { grand_total: 250000 },
    payment_summary: { method: "cod", status: "unpaid" },
  });

  await runCase(
    "1. patient creates payment for own booking",
    () =>
      firestoreRequest(
        patient.token,
        "PATCH",
        "/payments/payment-test-own-created",
        {
          booking_id: { stringValue: "payment-test-own-created" },
          patient_uid: { stringValue: patient.uid },
          method: { stringValue: "cod" },
          amount: { integerValue: "250000" },
          status: { stringValue: "unpaid" },
          qris_proof_url: { nullValue: null },
          collected_by_uid: { nullValue: null },
          paid_at: { nullValue: null },
        }
      ),
    "allow"
  );

  await runCase(
    "2. patient reads own payment",
    () =>
      firestoreRequest(
        patient.token,
        "GET",
        "/payments/payment-own-cod"
      ),
    "allow"
  );

  await runCase(
    "3. patient changes own payment status to paid",
    () =>
      firestoreRequest(
        patient.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          status: { stringValue: "paid" },
        },
        ["status"]
      ),
    "deny"
  );

  await runCase(
    "4. patient changes own booking payment_summary status to paid",
    () =>
      firestoreRequest(
        patient.token,
        "PATCH",
        "/bookings/payment-own-cod",
        {
          payment_summary: {
            mapValue: {
              fields: {
                method: { stringValue: "cod" },
                status: { stringValue: "paid" },
              },
            },
          },
          updated_at: { nullValue: null },
        },
        ["payment_summary", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "5. patient changes own payment nominal",
    () =>
      firestoreRequest(
        patient.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          amount: { integerValue: "1" },
        },
        ["amount"]
      ),
    "deny"
  );

  await runCase(
    "6. patient changes QRIS proof after paid",
    () =>
      firestoreRequest(
        patient.token,
        "PATCH",
        "/payments/payment-own-qris-paid",
        {
          qris_proof_url: {
            stringValue: "https://example.invalid/replaced-after-paid.jpg",
          },
        },
        ["qris_proof_url"]
      ),
    "deny"
  );

  await runCase(
    "6b. patient uploads/replaces QRIS proof before paid",
    () =>
      firestoreRequest(
        patient.token,
        "PATCH",
        "/payments/payment-own-qris-unpaid",
        {
          qris_proof_url: {
            stringValue: "https://example.invalid/new-pending-proof.jpg",
          },
          status: { stringValue: "pending_verification" },
        },
        ["qris_proof_url", "status"]
      ),
    "allow"
  );

  await runCase(
    "7. patient reads payment of another patient",
    () =>
      firestoreRequest(
        patient.token,
        "GET",
        "/payments/payment-other"
      ),
    "deny"
  );

  await runCase(
    "8a. unassigned staff confirms COD",
    () =>
      firestoreRequest(
        unassignedStaff.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: unassignedStaff.uid },
          paid_at: { stringValue: "test-timestamp" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "8b. unassigned courier confirms COD",
    () =>
      firestoreRequest(
        unassignedCourier.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: unassignedCourier.uid },
          paid_at: { stringValue: "test-timestamp" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "8c. assigned staff confirms COD",
    () =>
      firestoreCommit(assignedStaff.token, [
        {
          update: {
            name: `projects/${projectId}/databases/(default)/documents/payments/payment-own-cod`,
            fields: {
              status: { stringValue: "paid" },
              collected_by_uid: { stringValue: assignedStaff.uid },
              paid_at: { timestampValue: "2026-12-12T03:00:00Z" },
            },
          },
          updateMask: { fieldPaths: ["status", "collected_by_uid", "paid_at"] },
        },
        {
          update: {
            name: `projects/${projectId}/databases/(default)/documents/bookings/payment-own-cod`,
            fields: {
              payment_summary: {
                mapValue: {
                  fields: {
                    method: { stringValue: "cod" },
                    status: { stringValue: "paid" },
                  },
                },
              },
              updated_at: { timestampValue: "2026-12-12T03:00:00Z" },
            },
          },
          updateMask: { fieldPaths: ["payment_summary", "updated_at"] },
        },
      ]),
    "allow"
  );

  await runCase(
    "8d. assigned courier confirms COD",
    () =>
      firestoreCommit(assignedCourier.token, [
        {
          update: {
            name: `projects/${projectId}/databases/(default)/documents/payments/payment-cod-courier-test`,
            fields: {
              status: { stringValue: "paid" },
              collected_by_uid: { stringValue: assignedCourier.uid },
              paid_at: { timestampValue: "2026-12-12T03:00:00Z" },
            },
          },
          updateMask: { fieldPaths: ["status", "collected_by_uid", "paid_at"] },
        },
        {
          update: {
            name: `projects/${projectId}/databases/(default)/documents/bookings/payment-cod-courier-test`,
            fields: {
              payment_summary: {
                mapValue: {
                  fields: {
                    method: { stringValue: "cod" },
                    status: { stringValue: "paid" },
                  },
                },
              },
              updated_at: { timestampValue: "2026-12-12T03:00:00Z" },
            },
          },
          updateMask: { fieldPaths: ["payment_summary", "updated_at"] },
        },
      ]),
    "allow"
  );

  await runCase(
    "12a. assigned courier can update payment_summary while booking searching_staff",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/bookings/payment-searching-summary",
        {
          payment_summary: {
            mapValue: {
              fields: {
                method: { stringValue: "cod" },
                status: { stringValue: "paid" },
              },
            },
          },
          updated_at: { timestampValue: "2026-12-12T03:10:00Z" },
        },
        ["payment_summary", "updated_at"]
      ),
    "allow"
  );

  await runCase(
    "12b. unassigned courier cannot update searching_staff payment_summary",
    () =>
      firestoreRequest(
        unassignedCourier.token,
        "PATCH",
        "/bookings/payment-searching-summary",
        {
          payment_summary: {
            mapValue: {
              fields: {
                method: { stringValue: "cod" },
                status: { stringValue: "paid" },
              },
            },
          },
          updated_at: { timestampValue: "2026-12-12T03:11:00Z" },
        },
        ["payment_summary", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "12c. assigned courier cannot change unrelated booking fields",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/bookings/payment-searching-summary",
        {
          courier_name: { stringValue: "Courier Tidak Sah" },
        },
        ["courier_name"]
      ),
    "deny"
  );

  await runCase(
    "12d. assigned courier cannot update cancelled booking payment_summary",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/bookings/payment-cancelled",
        {
          payment_summary: {
            mapValue: {
              fields: {
                method: { stringValue: "cod" },
                status: { stringValue: "paid" },
              },
            },
          },
          updated_at: { timestampValue: "2026-12-12T03:12:00Z" },
        },
        ["payment_summary", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "12e. assigned courier COD payment + payment_summary batch",
    () =>
      firestoreCommit(assignedCourier.token, [
        {
          update: {
            name:
              `projects/${projectId}/databases/(default)/documents/payments/payment-searching-courier`,
            fields: {
              status: { stringValue: "paid" },
              collected_by_uid: { stringValue: assignedCourier.uid },
              paid_at: { timestampValue: "2026-12-12T03:13:00Z" },
            },
          },
          updateMask: {
            fieldPaths: ["status", "collected_by_uid", "paid_at"],
          },
        },
        {
          update: {
            name:
              `projects/${projectId}/databases/(default)/documents/bookings/payment-searching-courier`,
            fields: {
              payment_summary: {
                mapValue: {
                  fields: {
                    method: { stringValue: "cod" },
                    status: { stringValue: "paid" },
                  },
                },
              },
              updated_at: { timestampValue: "2026-12-12T03:13:00Z" },
            },
          },
          updateMask: {
            fieldPaths: ["payment_summary", "updated_at"],
          },
        },
      ]),
    "allow"
  );

  await runCase(
    "12f. assigned courier cannot reconfirm payment already paid",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/payments/payment-searching-courier",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedCourier.uid },
          paid_at: { timestampValue: "2026-12-12T03:14:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "10a. assigned staff cannot confirm COD twice",
    () =>
      firestoreRequest(
        assignedStaff.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedStaff.uid },
          paid_at: { timestampValue: "2026-12-12T03:01:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "10b. assigned courier cannot confirm COD twice",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedCourier.uid },
          paid_at: { timestampValue: "2026-12-12T03:01:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "10c. staff cannot confirm payment on cancelled booking",
    () =>
      firestoreRequest(
        assignedStaff.token,
        "PATCH",
        "/payments/payment-cancelled",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedStaff.uid },
          paid_at: { timestampValue: "2026-12-12T03:02:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "10d. courier cannot confirm payment on cancelled booking",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/payments/payment-cancelled",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedCourier.uid },
          paid_at: { timestampValue: "2026-12-12T03:02:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "10e. staff cannot use another user's collected_by_uid",
    () =>
      firestoreRequest(
        assignedStaff.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedCourier.uid },
          paid_at: { timestampValue: "2026-12-12T03:03:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "10f. staff cannot set paid_at as string",
    () =>
      firestoreRequest(
        assignedStaff.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedStaff.uid },
          paid_at: { stringValue: "test-timestamp" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "10g. staff cannot change payment amount during confirmation",
    () =>
      firestoreRequest(
        assignedStaff.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedStaff.uid },
          paid_at: { timestampValue: "2026-12-12T03:04:00Z" },
          amount: { integerValue: "1" },
        },
        ["status", "collected_by_uid", "paid_at", "amount"]
      ),
    "deny"
  );

  await runCase(
    "10h. courier cannot change payment method during confirmation",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/payments/payment-own-cod",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedCourier.uid },
          paid_at: { timestampValue: "2026-12-12T03:05:00Z" },
          method: { stringValue: "qris" },
        },
        ["status", "collected_by_uid", "paid_at", "method"]
      ),
    "deny"
  );

  await runCase(
    "9. admin verifies QRIS payment",
    () =>
      firestoreCommit(admin.token, [
        {
          update: {
            name: `projects/${projectId}/databases/(default)/documents/payments/payment-other`,
            fields: {
              status: { stringValue: "paid" },
              collected_by_uid: { stringValue: admin.uid },
              paid_at: { timestampValue: "2026-12-12T03:00:00Z" },
            },
          },
          updateMask: { fieldPaths: ["status", "collected_by_uid", "paid_at"] },
        },
        {
          update: {
            name: `projects/${projectId}/databases/(default)/documents/bookings/payment-other`,
            fields: {
              payment_summary: {
                mapValue: {
                  fields: {
                    method: { stringValue: "qris" },
                    status: { stringValue: "paid" },
                  },
                },
              },
              updated_at: { timestampValue: "2026-12-12T03:00:00Z" },
            },
          },
          updateMask: { fieldPaths: ["payment_summary", "updated_at"] },
        },
      ]),
    "allow"
  );

  await runCase(
    "11a. admin cannot verify QRIS payment twice",
    () =>
      firestoreRequest(
        admin.token,
        "PATCH",
        "/payments/payment-other",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: admin.uid },
          paid_at: { timestampValue: "2026-12-12T03:06:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "11b. admin cannot verify QRIS on cancelled booking",
    () =>
      firestoreRequest(
        admin.token,
        "PATCH",
        "/payments/payment-cancelled-qris",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: admin.uid },
          paid_at: { timestampValue: "2026-12-12T03:07:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "11c. admin cannot set paid_at as string",
    () =>
      firestoreRequest(
        admin.token,
        "PATCH",
        "/payments/payment-own-qris-unpaid",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: admin.uid },
          paid_at: { stringValue: "test-timestamp" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "11d. admin cannot change irrelevant QRIS proof field",
    () =>
      firestoreRequest(
        admin.token,
        "PATCH",
        "/payments/payment-own-qris-unpaid",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: admin.uid },
          paid_at: { timestampValue: "2026-12-12T03:08:00Z" },
          qris_proof_url: { stringValue: "https://example.invalid/changed.jpg" },
        },
        ["status", "collected_by_uid", "paid_at", "qris_proof_url"]
      ),
    "deny"
  );

  await runCase(
    "11e. admin cannot use another UID for collected_by_uid",
    () =>
      firestoreRequest(
        admin.token,
        "PATCH",
        "/payments/payment-own-qris-unpaid",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedStaff.uid },
          paid_at: { timestampValue: "2026-12-12T03:09:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "13a. pharmacist can change pharmacy item before paid",
    () =>
      firestoreRequest(
        pharmacist.token,
        "PATCH",
        "/bookings/payment-pharmacy-unpaid/pharmacy_items/test-item",
        {
          item_name: { stringValue: "Metformin" },
          quantity: { integerValue: "2" },
          unit: { stringValue: "tablet" },
          unit_price: { integerValue: "50000" },
          subtotal: { integerValue: "100000" },
        }
      ),
    "allow"
  );

  await runCase(
    "13b. pharmacist can change grand_total before paid",
    () =>
      firestoreRequest(
        pharmacist.token,
        "PATCH",
        "/bookings/payment-pharmacy-unpaid",
        {
          pricing: {
            mapValue: {
              fields: {
                service_subtotal: { integerValue: "100000" },
                delivery_fee: { integerValue: "10000" },
                discount_amount: { integerValue: "0" },
                grand_total: { integerValue: "110000" },
              },
            },
          },
          updated_at: { timestampValue: "2026-12-12T03:21:00Z" },
        },
        ["pricing", "updated_at"]
      ),
    "allow"
  );

  await runCase(
    "13c. pharmacist cannot change pharmacy item after paid",
    () =>
      firestoreRequest(
        pharmacist.token,
        "PATCH",
        "/bookings/payment-pharmacy-paid/pharmacy_items/test-item",
        {
          item_name: { stringValue: "Metformin Changed" },
          quantity: { integerValue: "3" },
          unit: { stringValue: "tablet" },
          unit_price: { integerValue: "50000" },
          subtotal: { integerValue: "150000" },
        }
      ),
    "deny"
  );

  await runCase(
    "13d. pharmacist cannot change grand_total after paid",
    () =>
      firestoreRequest(
        pharmacist.token,
        "PATCH",
        "/bookings/payment-pharmacy-paid",
        {
          pricing: {
            mapValue: {
              fields: {
                service_subtotal: { integerValue: "150000" },
                delivery_fee: { integerValue: "15000" },
                discount_amount: { integerValue: "0" },
                grand_total: { integerValue: "165000" },
              },
            },
          },
          updated_at: { timestampValue: "2026-12-12T03:22:00Z" },
        },
        ["pricing", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "13e. patient cannot change pharmacy item",
    () =>
      firestoreRequest(
        patient.token,
        "PATCH",
        "/bookings/payment-pharmacy-unpaid/pharmacy_items/patient-item",
        {
          item_name: { stringValue: "Illegal Item" },
          quantity: { integerValue: "1" },
          unit: { stringValue: "tablet" },
          unit_price: { integerValue: "1" },
          subtotal: { integerValue: "1" },
        }
      ),
    "deny"
  );

  await runCase(
    "14a. staff COD payment + payment_summary batch",
    () =>
      firestoreCommit(assignedStaff.token, [
        {
          update: {
            name:
              `projects/${projectId}/databases/(default)/documents/payments/payment-batch-cod`,
            fields: {
              status: { stringValue: "paid" },
              collected_by_uid: { stringValue: assignedStaff.uid },
              paid_at: { timestampValue: "2026-12-12T03:30:00Z" },
            },
          },
          updateMask: {
            fieldPaths: ["status", "collected_by_uid", "paid_at"],
          },
        },
        {
          update: {
            name:
              `projects/${projectId}/databases/(default)/documents/bookings/payment-batch-cod`,
            fields: {
              payment_summary: {
                mapValue: {
                  fields: {
                    method: { stringValue: "cod" },
                    status: { stringValue: "paid" },
                  },
                },
              },
              updated_at: { timestampValue: "2026-12-12T03:30:00Z" },
            },
          },
          updateMask: {
            fieldPaths: ["payment_summary", "updated_at"],
          },
        },
      ]),
    "allow"
  );

  await runCase(
    "14b. admin QRIS payment + payment_summary batch",
    () =>
      firestoreCommit(admin.token, [
        {
          update: {
            name:
              `projects/${projectId}/databases/(default)/documents/payments/payment-batch-qris`,
            fields: {
              status: { stringValue: "paid" },
              collected_by_uid: { stringValue: admin.uid },
              paid_at: { timestampValue: "2026-12-12T03:31:00Z" },
            },
          },
          updateMask: {
            fieldPaths: ["status", "collected_by_uid", "paid_at"],
          },
        },
        {
          update: {
            name:
              `projects/${projectId}/databases/(default)/documents/bookings/payment-batch-qris`,
            fields: {
              payment_summary: {
                mapValue: {
                  fields: {
                    method: { stringValue: "qris" },
                    status: { stringValue: "paid" },
                  },
                },
              },
              updated_at: { timestampValue: "2026-12-12T03:31:00Z" },
            },
          },
          updateMask: {
            fieldPaths: ["payment_summary", "updated_at"],
          },
        },
      ]),
    "allow"
  );

  await runCase(
    "14c. payment and booking ID mismatch is denied",
    () =>
      firestoreRequest(
        assignedStaff.token,
        "PATCH",
        "/payments/payment-own-cod-staff",
        {
          status: { stringValue: "paid" },
          collected_by_uid: { stringValue: assignedStaff.uid },
          paid_at: { timestampValue: "2026-12-12T03:32:00Z" },
        },
        ["status", "collected_by_uid", "paid_at"]
      ),
    "deny"
  );

  await runCase(
    "14d. staff cannot set summary paid without payment",
    () =>
      firestoreRequest(
        assignedStaff.token,
        "PATCH",
        "/bookings/payment-summary-no-payment",
        {
          payment_summary: {
            mapValue: {
              fields: {
                method: { stringValue: "cod" },
                status: { stringValue: "paid" },
              },
            },
          },
          updated_at: { timestampValue: "2026-12-12T03:33:00Z" },
        },
        ["payment_summary", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "14e. courier cannot set summary paid without payment",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/bookings/payment-summary-no-payment",
        {
          payment_summary: {
            mapValue: {
              fields: {
                method: { stringValue: "cod" },
                status: { stringValue: "paid" },
              },
            },
          },
          updated_at: { timestampValue: "2026-12-12T03:34:00Z" },
        },
        ["payment_summary", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "14f. admin cannot set summary paid without payment",
    () =>
      firestoreRequest(
        admin.token,
        "PATCH",
        "/bookings/payment-summary-no-payment",
        {
          payment_summary: {
            mapValue: {
              fields: {
                method: { stringValue: "qris" },
                status: { stringValue: "paid" },
              },
            },
          },
          updated_at: { timestampValue: "2026-12-12T03:35:00Z" },
        },
        ["payment_summary", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "14g. summary paid cannot rollback to unpaid",
    () =>
      firestoreRequest(
        admin.token,
        "PATCH",
        "/bookings/payment-batch-cod",
        {
          payment_summary: {
            mapValue: {
              fields: {
                method: { stringValue: "cod" },
                status: { stringValue: "unpaid" },
              },
            },
          },
          updated_at: { timestampValue: "2026-12-12T03:36:00Z" },
        },
        ["payment_summary", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "14h. payment paid cannot rollback to unpaid",
    () =>
      firestoreRequest(
        assignedStaff.token,
        "PATCH",
        "/payments/payment-batch-cod",
        {
          status: { stringValue: "unpaid" },
        },
        ["status"]
      ),
    "deny"
  );

  await runCase(
    "15a. assigned courier can complete paid pharmacy delivery",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/bookings/courier-complete-paid",
        {
          status: { stringValue: "completed" },
          updated_at: { timestampValue: "2026-12-12T03:43:00Z" },
        },
        ["status", "updated_at"]
      ),
    "allow"
  );

  await runCase(
    "15b. assigned courier cannot complete unpaid pharmacy delivery",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/bookings/courier-complete-unpaid",
        {
          status: { stringValue: "completed" },
          updated_at: { timestampValue: "2026-12-12T03:44:00Z" },
        },
        ["status", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "15c. assigned courier cannot complete pharmacy delivery without payment",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/bookings/courier-complete-missing",
        {
          status: { stringValue: "completed" },
          updated_at: { timestampValue: "2026-12-12T03:45:00Z" },
        },
        ["status", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "15d. unassigned courier cannot complete pharmacy delivery",
    () =>
      firestoreRequest(
        unassignedCourier.token,
        "PATCH",
        "/bookings/courier-complete-unassigned",
        {
          status: { stringValue: "completed" },
          updated_at: { timestampValue: "2026-12-12T03:46:00Z" },
        },
        ["status", "updated_at"]
      ),
    "deny"
  );

  await runCase(
    "15e. courier cannot complete an already completed booking",
    () =>
      firestoreRequest(
        assignedCourier.token,
        "PATCH",
        "/bookings/courier-complete-repeat",
        {
          status: { stringValue: "completed" },
          updated_at: { timestampValue: "2026-12-12T03:47:00Z" },
        },
        ["status", "updated_at"]
      ),
    "deny"
  );

  console.log("Payment Security Rules emulator tests completed.");
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
