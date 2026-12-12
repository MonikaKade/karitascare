import { getApps, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";

const projectId = process.env.GCLOUD_PROJECT || "karitascare";

if (getApps().length === 0) {
  initializeApp({ projectId });
}

const db = getFirestore();
const auth = getAuth();

function requireEmulator(): void {
  if (!process.env.FIRESTORE_EMULATOR_HOST) {
    throw new Error(
      "Set FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 and FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099."
    );
  }
}

async function signInExistingUser(
  emulatorHost: string,
  email: string
): Promise<{ localId: string; idToken: string }> {
  const response = await fetch(
    `http://${emulatorHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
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
  if (!response.ok) {
    throw new Error(`Existing user sign-in failed: ${await response.text()}`);
  }
  const body = (await response.json()) as {
    localId?: string;
    idToken?: string;
  };
  if (!body.idToken || !body.localId) {
    throw new Error("Existing user sign-in returned incomplete credentials.");
  }
  return { localId: body.localId, idToken: body.idToken };
}

async function signUpAdmin(): Promise<string> {
  const emulatorHost =
    process.env.FIREBASE_AUTH_EMULATOR_HOST || "127.0.0.1:9099";
  const email = "admin.integration@karitascare.id";
  const response = await fetch(
    `http://${emulatorHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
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
  if (!response.ok) {
    const errorBody = (await response.json()) as {
      error?: { message?: string };
    };
    if (errorBody.error?.message === "EMAIL_EXISTS") {
      const existing = await signInExistingUser(emulatorHost, email);
      await db.collection("users").doc(existing.localId).set({
        uid: existing.localId,
        role: "admin",
        full_name: "Integration Admin",
        phone_number: "+6281200000000",
        email,
        is_active: true,
      });
      return existing.idToken;
    }
    throw new Error(`Admin sign-up failed: ${await response.text()}`);
  }
  const body = (await response.json()) as {
    localId?: string;
    idToken?: string;
  };
  if (!body.idToken) throw new Error("Admin sign-in returned no idToken.");
  if (!body.localId) throw new Error("Admin sign-up returned no UID.");
  await db.collection("users").doc(body.localId).set({
    uid: body.localId,
    role: "admin",
    full_name: "Integration Admin",
    phone_number: "+6281200000000",
    email,
    is_active: true,
  });
  return body.idToken;
}

async function signUpPharmacist(): Promise<string> {
  const emulatorHost =
    process.env.FIREBASE_AUTH_EMULATOR_HOST || "127.0.0.1:9099";
  const email = "pharmacist.integration@karitascare.id";
  const response = await fetch(
    `http://${emulatorHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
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
  if (!response.ok) {
    const errorBody = (await response.json()) as {
      error?: { message?: string };
    };
    if (errorBody.error?.message !== "EMAIL_EXISTS") {
      throw new Error(`Pharmacist sign-up failed: ${JSON.stringify(errorBody)}`);
    }
    const existing = await signInExistingUser(emulatorHost, email);
    await db.collection("users").doc(existing.localId).set({
      uid: existing.localId,
      role: "pharmacist",
      full_name: "Integration Pharmacist",
      email,
      is_active: true,
    });
    return existing.idToken;
  }
  const body = (await response.json()) as { localId?: string; idToken?: string };
  if (!body.localId || !body.idToken) {
    throw new Error("Pharmacist sign-up returned incomplete credentials.");
  }
  await db.collection("users").doc(body.localId).set({
    uid: body.localId,
    role: "pharmacist",
    full_name: "Integration Pharmacist",
    email,
    is_active: true,
  });
  return body.idToken;
}

async function signUpPatient(): Promise<string> {
  const emulatorHost =
    process.env.FIREBASE_AUTH_EMULATOR_HOST || "127.0.0.1:9099";
  const email = "integration.promo.patient@karitascare.id";
  const response = await fetch(
    `http://${emulatorHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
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
  if (!response.ok) {
    const errorBody = (await response.json()) as {
      error?: { message?: string };
    };
    if (errorBody.error?.message === "EMAIL_EXISTS") {
      return (await signInExistingUser(emulatorHost, email)).idToken;
    }
    throw new Error(`Promo patient sign-up failed: ${await response.text()}`);
  }
  const body = (await response.json()) as {
    localId: string;
    idToken: string;
  };
  await db.collection("users").doc(body.localId).set({
    uid: body.localId,
    role: "patient",
    full_name: "Promo Integration Patient",
    phone_number: "+6281200000001",
    email,
    is_active: true,
  });
  return body.idToken;
}

async function callFunction(
  idToken: string,
  functionName: string,
  data: Record<string, unknown>
): Promise<Record<string, unknown>> {
  const response = await fetch(
    `http://127.0.0.1:5001/karitascare/asia-southeast2/${functionName}`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${idToken}`,
      },
      body: JSON.stringify({ data }),
    }
  );
  if (!response.ok) {
    throw new Error(`${functionName} failed: ${await response.text()}`);
  }
  const body = (await response.json()) as { result?: Record<string, unknown> };
  return body.result ?? {};
}

async function expectFunctionDenied(
  idToken: string,
  functionName: string,
  data: Record<string, unknown>
): Promise<void> {
  const response = await fetch(
    `http://127.0.0.1:5001/karitascare/asia-southeast2/${functionName}`,
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${idToken}`,
      },
      body: JSON.stringify({ data }),
    }
  );
  if (response.ok) {
    throw new Error(`${functionName} unexpectedly allowed.`);
  }
}

async function testStaffMatching(): Promise<void> {
  await db.collection("bookings").doc("integration-nurse-01").set({
    booking_number: "KHC-INTEGRATION-001",
    patient_uid: "seed-patient-01",
    category_id: "keperawatan",
    package_id: "pkg-kep-1",
    package_name: "Perawatan Luka",
    status: "searching_staff",
    scheduled_at: Timestamp.now(),
    created_at: FieldValue.serverTimestamp(),
    updated_at: FieldValue.serverTimestamp(),
    is_prescription_verified: true,
    is_exported_to_simrs: false,
  });

  let booking = await db
    .collection("bookings")
    .doc("integration-nurse-01")
    .get();
  for (let attempt = 0; attempt < 20; attempt++) {
    if (booking.get("status") === "assigned") break;
    await new Promise((resolve) => setTimeout(resolve, 750));
    booking = await db
      .collection("bookings")
      .doc("integration-nurse-01")
      .get();
  }
  if (booking.get("status") !== "assigned") {
    throw new Error("autoAssignStaff did not assign a nurse.");
  }
  if (!booking.get("assigned_staff_uid")) {
    throw new Error("autoAssignStaff returned no assigned_staff_uid.");
  }
  console.log("PASS autoAssignStaff");
}

async function testCourierMatching(idToken: string): Promise<void> {
  await db.collection("bookings").doc("integration-courier-01").set({
    booking_number: "KHC-INTEGRATION-002",
    patient_uid: "seed-patient-01",
    category_id: "farmasi",
    package_id: "pkg-farmasi-1",
    status: "searching_staff",
    scheduled_at: Timestamp.now(),
    created_at: FieldValue.serverTimestamp(),
    is_prescription_verified: true,
    is_exported_to_simrs: false,
  });

  const result = await callFunction(idToken, "autoAssignCourier", {
    bookingId: "integration-courier-01",
  });
  if (!result.courierUid) {
    throw new Error("autoAssignCourier returned no courierUid.");
  }

  const booking = await db
    .collection("bookings")
    .doc("integration-courier-01")
    .get();
  if (booking.get("courier_uid") !== result.courierUid) {
    throw new Error("Courier assignment was not persisted.");
  }
  console.log("PASS autoAssignCourier");
}

async function testCreateInternalUser(idToken: string): Promise<void> {
  const email = "integration.nurse@karitascare.id";
  try {
    const existing = await auth.getUserByEmail(email);
    await auth.deleteUser(existing.uid);
  } catch {
    // User did not exist; continue.
  }

  const result = await callFunction(idToken, "createInternalUser", {
    email,
    password: "Password123!",
    fullName: "Ns. Integration Test",
    phoneNumber: "+6281111111111",
    role: "nurse",
  });
  if (!result.uid) {
    throw new Error("createInternalUser returned no uid.");
  }
  const user = await db.collection("users").doc(result.uid as string).get();
  if (!user.exists || user.get("role") !== "nurse") {
    throw new Error("Internal user Firestore document was not created.");
  }
  console.log("PASS createInternalUser");
}

async function seedIntegrationStaff(): Promise<void> {
  const nurseUid = "integration-nurse";
  const courierUid = "integration-courier";
  await db.collection("users").doc(nurseUid).set({
    uid: nurseUid,
    role: "nurse",
    full_name: "Integration Nurse",
    phone_number: "+6281200000010",
    email: "integration.nurse.staff@karitascare.id",
    availability_status: "available",
    active_task_count_today: 0,
    is_active: true,
  });
  await db.collection("users").doc(courierUid).set({
    uid: courierUid,
    role: "courier",
    full_name: "Integration Courier",
    phone_number: "+6281200000011",
    email: "integration.courier.staff@karitascare.id",
    availability_status: "available",
    active_task_count_today: 0,
    is_active: true,
  });
  for (let day = 1; day <= 7; day++) {
    await db.collection("staff_shifts").doc(`integration-nurse-${day}`).set({
      staff_uid: nurseUid,
      staff_name: "Integration Nurse",
      staff_role: "nurse",
      day_of_week: day,
      start_time: "00:00",
      end_time: "23:59",
      is_active: true,
    });
    await db.collection("staff_shifts").doc(`integration-courier-${day}`).set({
      staff_uid: courierUid,
      staff_name: "Integration Courier",
      staff_role: "courier",
      day_of_week: day,
      start_time: "00:00",
      end_time: "23:59",
      is_active: true,
    });
  }
}

async function testPromoClaim(patientIdToken: string): Promise<void> {
  const now = Timestamp.now();
  await db.collection("promos").doc("promo-valid-percentage").set({
    code: "VALID10",
    title: "Promo Valid",
    is_active: true,
    discount_type: "percentage",
    discount_value: 10,
    max_discount_amount: 15000,
    min_transaction: 100000,
    applicable_categories: ["keperawatan", "fisioterapi"],
    quota: 5,
    used_count: 0,
    valid_from: Timestamp.fromMillis(now.toMillis() - 86400000),
    valid_until: Timestamp.fromMillis(now.toMillis() + 86400000),
  });
  await db.collection("promos").doc("promo-inactive").set({
    code: "INACTIVE",
    title: "Promo Tidak Aktif",
    is_active: false,
    discount_type: "fixed_amount",
    discount_value: 10000,
    min_transaction: 0,
    applicable_categories: ["all"],
    quota: 5,
    used_count: 0,
    valid_from: Timestamp.fromMillis(now.toMillis() - 86400000),
    valid_until: Timestamp.fromMillis(now.toMillis() + 86400000),
  });
  await db.collection("promos").doc("promo-exhausted").set({
    code: "EXHAUSTED",
    title: "Promo Habis",
    is_active: true,
    discount_type: "fixed_amount",
    discount_value: 10000,
    min_transaction: 0,
    applicable_categories: ["all"],
    quota: 1,
    used_count: 1,
    valid_from: Timestamp.fromMillis(now.toMillis() - 86400000),
    valid_until: Timestamp.fromMillis(now.toMillis() + 86400000),
  });
  await db.collection("promos").doc("promo-expired").set({
    code: "EXPIRED",
    title: "Promo Kedaluwarsa",
    is_active: true,
    discount_type: "fixed_amount",
    discount_value: 10000,
    min_transaction: 0,
    applicable_categories: ["all"],
    quota: 5,
    used_count: 0,
    valid_from: Timestamp.fromMillis(now.toMillis() - 172800000),
    valid_until: Timestamp.fromMillis(now.toMillis() - 86400000),
  });
  await db.collection("promos").doc("promo-valid-fixed").set({
    code: "VALIDFIXED",
    title: "Promo Nominal Valid",
    is_active: true,
    discount_type: "fixed_amount",
    discount_value: 20000,
    min_transaction: 80000,
    applicable_categories: ["all"],
    quota: 5,
    used_count: 0,
    valid_from: Timestamp.fromMillis(now.toMillis() - 86400000),
    valid_until: Timestamp.fromMillis(now.toMillis() + 86400000),
  });

  const valid = await callFunction(
    patientIdToken,
    "claimPromo",
    {
      promoId: "promo-valid-percentage",
      categoryId: "keperawatan",
      subtotal: 200000,
    }
  );
  if ((valid.discountAmount as number) !== 15000) {
    throw new Error("Valid percentage promo discount was incorrect.");
  }
  const fixed = await callFunction(
    patientIdToken,
    "claimPromo",
    {
      promoId: "promo-valid-fixed",
      categoryId: "lab",
      subtotal: 100000,
    }
  );
  if ((fixed.discountAmount as number) !== 20000) {
    throw new Error("Valid fixed promo discount was incorrect.");
  }

  await expectFunctionDenied(
    patientIdToken,
    "claimPromo",
    {
      promoId: "promo-inactive",
      categoryId: "keperawatan",
      subtotal: 200000,
    }
  );
  await expectFunctionDenied(
    patientIdToken,
    "claimPromo",
    {
      promoId: "promo-exhausted",
      categoryId: "keperawatan",
      subtotal: 200000,
    }
  );
  await expectFunctionDenied(
    patientIdToken,
    "claimPromo",
    {
      promoId: "promo-expired",
      categoryId: "keperawatan",
      subtotal: 200000,
    }
  );
  await expectFunctionDenied(
    patientIdToken,
    "claimPromo",
    {
      promoId: "promo-valid-percentage",
      categoryId: "lab",
      subtotal: 200000,
    }
  );
  await expectFunctionDenied(
    patientIdToken,
    "claimPromo",
    {
      promoId: "promo-valid-percentage",
      categoryId: "keperawatan",
      subtotal: 50000,
    }
  );

  console.log("PASS claimPromo percentage and validation rules");
}

async function main(): Promise<void> {
  requireEmulator();
  const idToken = await signUpAdmin();
  if (process.env.ONLY_CREATE_INTERNAL === "1") {
    await testCreateInternalUser(idToken);
    console.log("createInternalUser integration test completed successfully.");
    return;
  }
  const pharmacistIdToken = await signUpPharmacist();
  const patientIdToken = await signUpPatient();
  await seedIntegrationStaff();
  await testStaffMatching();
  await testCourierMatching(pharmacistIdToken);
  await testCreateInternalUser(idToken);
  await testPromoClaim(patientIdToken);
  console.log("Emulator integration tests completed successfully.");
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
