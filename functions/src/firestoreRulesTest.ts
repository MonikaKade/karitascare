import { getApps, initializeApp } from "firebase-admin/app";
import { Timestamp, getFirestore } from "firebase-admin/firestore";
import { deleteApp, initializeApp as initializeClientApp } from "firebase/app";
import { getAuth, connectAuthEmulator, signInWithEmailAndPassword } from "firebase/auth";
import {
  collection,
  connectFirestoreEmulator,
  getFirestore as getClientFirestore,
  getDocs,
  query,
  where,
} from "firebase/firestore";

const projectId = "karitascare";
const authHost =
  process.env.FIREBASE_AUTH_EMULATOR_HOST || "127.0.0.1:9099";
const firestoreHost =
  process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080";

if (getApps().length === 0) {
  initializeApp({ projectId });
}

const db = getFirestore();

async function signUp(email: string): Promise<{ uid: string; token: string }> {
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
  body?: unknown,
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
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  let data: unknown = null;
  try {
    data = await response.json();
  } catch {
    data = null;
  }
  return { ok: response.ok, status: response.status, body: data };
}

async function expectAllowed(
  label: string,
  result: { ok: boolean; status: number }
): Promise<void> {
  if (!result.ok) {
    throw new Error(`${label} unexpectedly denied (${result.status}).`);
  }
  console.log(`PASS ${label}`);
}

async function expectDenied(
  label: string,
  result: { ok: boolean; status: number }
): Promise<void> {
  if (result.ok) {
    throw new Error(`${label} unexpectedly allowed (${result.status}).`);
  }
  console.log(`PASS ${label}`);
}

async function queryMedicalRecords(
  email: string,
  patientUid: string
): Promise<{ ok: boolean; count: number; error?: string }> {
  const app = initializeClientApp(
    { apiKey: "fake-api-key", projectId },
    `rules-query-${email}`
  );
  const auth = getAuth(app);
  const [firestoreHostName, firestorePort] = firestoreHost.split(":");
  connectAuthEmulator(auth, `http://${authHost}`, { disableWarnings: true });
  const clientDb = getClientFirestore(app);
  connectFirestoreEmulator(clientDb, firestoreHostName, Number(firestorePort));

  try {
    await signInWithEmailAndPassword(auth, email, "Password123!");
    const snapshot = await getDocs(
      query(
        collection(clientDb, "medical_records"),
        where("patient_uid", "==", patientUid)
      )
    );
    return { ok: true, count: snapshot.size };
  } catch (error) {
    return { ok: false, count: 0, error: String(error) };
  } finally {
    await deleteApp(app);
  }
}

async function expectQueryAllowed(
  label: string,
  result: { ok: boolean; count: number; error?: string }
): Promise<void> {
  if (!result.ok) {
    throw new Error(`${label} unexpectedly denied: ${result.error}`);
  }
  console.log(`PASS ${label} (${result.count} record(s))`);
}

async function expectQueryDenied(
  label: string,
  result: { ok: boolean; count: number; error?: string }
): Promise<void> {
  if (result.ok) {
    throw new Error(`${label} unexpectedly allowed (${result.count} record(s)).`);
  }
  console.log(`PASS ${label}`);
}

async function main(): Promise<void> {
  const patient = await signUp("rules.patient@karitascare.id");
  const otherPatient = await signUp("rules.other@karitascare.id");
  const admin = await signUp("rules.admin@karitascare.id");
  const courier = await signUp("rules.courier@karitascare.id");
  const pharmacist = await signUp("rules.pharmacist@karitascare.id");
  const nurse = await signUp("rules.nurse@karitascare.id");
  const physiotherapist = await signUp("rules.physiotherapist@karitascare.id");
  const labAnalyst = await signUp("rules.lab@karitascare.id");
  const inactive = await signUp("rules.inactive@karitascare.id");

  // Keep repeated emulator runs idempotent without touching any live data.
  await Promise.all(
    [
      "rules-cancelled-record",
      "rules-reassigned-record",
      "rules-nurse-record",
      "rules-nurse-wrong-booking",
      "rules-nurse-wrong-patient",
      "rules-physio-record",
      "rules-lab-record",
      "rules-valid-attachment",
      "rules-wrong-attachment-patient",
      "rules-wrong-attachment-booking",
      "rules-download-url-attachment",
      "rules-inactive-record",
    ].map((recordId) => db.collection("medical_records").doc(recordId).delete())
  );

  await db.collection("users").doc(patient.uid).set({
    uid: patient.uid,
    role: "patient",
    full_name: "Rules Patient",
    phone_number: "+628111111111",
    email: "rules.patient@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(otherPatient.uid).set({
    uid: otherPatient.uid,
    role: "patient",
    full_name: "Rules Other",
    phone_number: "+628111111112",
    email: "rules.other@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(admin.uid).set({
    uid: admin.uid,
    role: "admin",
    full_name: "Rules Admin",
    phone_number: "+628111111113",
    email: "rules.admin@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(courier.uid).set({
    uid: courier.uid,
    role: "courier",
    full_name: "Rules Courier",
    phone_number: "+628111111114",
    email: "rules.courier@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(pharmacist.uid).set({
    uid: pharmacist.uid,
    role: "pharmacist",
    full_name: "Rules Pharmacist",
    phone_number: "+628111111115",
    email: "rules.pharmacist@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(nurse.uid).set({
    uid: nurse.uid,
    role: "nurse",
    full_name: "Rules Nurse",
    phone_number: "+628111111116",
    email: "rules.nurse@karitascare.id",
    availability_status: "available",
    is_active: true,
  });
  await db.collection("users").doc(physiotherapist.uid).set({
    uid: physiotherapist.uid,
    role: "physiotherapist",
    full_name: "Rules Physiotherapist",
    phone_number: "+628111111117",
    email: "rules.physiotherapist@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(labAnalyst.uid).set({
    uid: labAnalyst.uid,
    role: "lab_analyst",
    full_name: "Rules Lab Analyst",
    phone_number: "+628111111118",
    email: "rules.lab@karitascare.id",
    is_active: true,
  });
  await db.collection("users").doc(inactive.uid).set({
    uid: inactive.uid,
    role: "nurse",
    full_name: "Rules Inactive Nurse",
    phone_number: "+628111111119",
    email: "rules.inactive@karitascare.id",
    is_active: false,
  });

  await db.collection("service_categories").doc("keperawatan").set({
    name: "Home Care Keperawatan",
    is_active: true,
  });
  await db.collection("service_packages").doc("rules-package").set({
    package_id: "rules-package",
    category_id: "keperawatan",
    name: "Perawatan Luka",
    base_price: 100000,
    requires_prescription: true,
    is_active: true,
  });
  await db.collection("system_settings").doc("global_config").set({
    hospital_name: "RS Karitas Weetabula",
    max_service_radius_km: 15,
    pharmacy_rate_per_km: 3000,
  });
  await db.collection("staff_shifts").doc("rules-nurse-shift").set({
    staff_uid: nurse.uid,
    staff_name: "Rules Nurse",
    staff_role: "nurse",
    day_of_week: 1,
    start_time: "08:00",
    end_time: "16:00",
    is_active: true,
  });
  await db.collection("promos").doc("rules-promo-percentage").set({
    code: "SEHAT10",
    title: "Diskon Persentase",
    discount_type: "percentage",
    discount_value: 10,
    max_discount_amount: 15000,
    min_transaction: 100000,
    applicable_categories: ["keperawatan", "fisioterapi"],
    quota: 50,
    used_count: 5,
    valid_from: Timestamp.fromDate(new Date("2026-01-01T00:00:00Z")),
    valid_until: Timestamp.fromDate(new Date("2026-12-31T23:59:59Z")),
    is_active: true,
  });
  await db.collection("bookings").doc("rules-own-booking").set({
    booking_number: "KHC-RULES-001",
    patient_uid: patient.uid,
    category_id: "keperawatan",
    status: "assigned",
    assigned_staff_uid: nurse.uid,
  });
  await db.collection("bookings").doc("rules-courier-booking").set({
    booking_number: "KHC-RULES-002",
    patient_uid: otherPatient.uid,
    category_id: "farmasi",
    status: "on_the_way",
    courier_uid: courier.uid,
  });
  await db.collection("bookings").doc("rules-pharmacy-booking").set({
    booking_number: "KHC-RULES-003",
    patient_uid: patient.uid,
    category_id: "farmasi",
    status: "pending_verification",
    payment_summary: { method: "cod", status: "unpaid" },
  });
  await db.collection("bookings").doc("rules-physio-booking").set({
    booking_number: "KHC-RULES-004",
    patient_uid: patient.uid,
    category_id: "fisioterapi",
    status: "assigned",
    assigned_staff_uid: physiotherapist.uid,
  });
  await db.collection("bookings").doc("rules-lab-booking").set({
    booking_number: "KHC-RULES-005",
    patient_uid: patient.uid,
    category_id: "lab",
    status: "assigned",
    assigned_staff_uid: labAnalyst.uid,
  });
  await db.collection("bookings").doc("rules-cancelled-booking").set({
    booking_number: "KHC-RULES-006",
    patient_uid: patient.uid,
    category_id: "keperawatan",
    status: "cancelled",
    assigned_staff_uid: nurse.uid,
  });
  await db.collection("bookings").doc("rules-reassigned-booking").set({
    booking_number: "KHC-RULES-007",
    patient_uid: patient.uid,
    category_id: "keperawatan",
    status: "assigned",
    assigned_staff_uid: physiotherapist.uid,
  });
  await db.collection("medical_records").doc("rules-cancelled-record").set({
    booking_id: "rules-cancelled-booking",
    patient_uid: patient.uid,
    staff_uid: nurse.uid,
    record_type: "nursing_note",
    clinical_notes: "Record on cancelled booking",
    attachment_urls: [],
  });
  await db.collection("medical_records").doc("rules-reassigned-record").set({
    booking_id: "rules-reassigned-booking",
    patient_uid: patient.uid,
    staff_uid: nurse.uid,
    record_type: "nursing_note",
    clinical_notes: "Record after reassignment",
    attachment_urls: [],
  });

  await expectDenied(
    "anonymous cannot read service_categories",
    await firestoreRequest("", "GET", "/service_categories")
  );
  await expectAllowed(
    "patient can read service_categories",
    await firestoreRequest(patient.token, "GET", "/service_categories")
  );
  await expectAllowed(
    "patient can read own profile",
    await firestoreRequest(patient.token, "GET", `/users/${patient.uid}`)
  );
  await expectDenied(
    "patient cannot read another profile",
    await firestoreRequest(patient.token, "GET", `/users/${otherPatient.uid}`)
  );
  await expectAllowed(
    "patient can create own address",
    await firestoreRequest(
      patient.token,
      "PATCH",
      `/users/${patient.uid}/addresses/rules-address`,
      {
        fields: {
          label: { stringValue: "Rumah" },
          full_address: { stringValue: "Tambolaka" },
        },
      }
    )
  );
  await expectDenied(
    "patient cannot create address under another UID",
    await firestoreRequest(
      patient.token,
      "PATCH",
      `/users/${otherPatient.uid}/addresses/rules-address`,
      {
        fields: {
          label: { stringValue: "Rumah" },
          full_address: { stringValue: "Tambolaka" },
        },
      }
    )
  );
  await expectAllowed(
    "patient can read own booking",
    await firestoreRequest(
      patient.token,
      "GET",
      "/bookings/rules-own-booking"
    )
  );
  await expectDenied(
    "patient cannot read another booking",
    await firestoreRequest(
      patient.token,
      "GET",
      "/bookings/rules-courier-booking"
    )
  );
  await expectAllowed(
    "admin can read another booking",
    await firestoreRequest(
      admin.token,
      "GET",
      "/bookings/rules-courier-booking"
    )
  );
  await expectAllowed(
    "courier can read assigned booking",
    await firestoreRequest(
      courier.token,
      "GET",
      "/bookings/rules-courier-booking"
    )
  );
  await expectDenied(
    "courier cannot read unassigned booking",
    await firestoreRequest(
      courier.token,
      "GET",
      "/bookings/rules-own-booking"
    )
  );
  await expectAllowed(
    "pharmacist can update farmasi booking status",
    await firestoreRequest(
      pharmacist.token,
      "PATCH",
      "/bookings/rules-pharmacy-booking",
      {
        fields: {
          status: { stringValue: "waiting_payment" },
        },
      },
      ["status"]
    )
  );
  await expectAllowed(
    "pharmacist can write pharmacy item",
    await firestoreRequest(
      pharmacist.token,
      "PATCH",
      "/bookings/rules-pharmacy-booking/pharmacy_items/rules-item",
      {
        fields: {
          item_name: { stringValue: "Metformin" },
          quantity: { integerValue: "1" },
          unit_price: { integerValue: "15000" },
          subtotal: { integerValue: "15000" },
        },
      }
    )
  );
  await expectDenied(
    "patient cannot write pharmacy item",
    await firestoreRequest(
      patient.token,
      "PATCH",
      "/bookings/rules-pharmacy-booking/pharmacy_items/rules-patient-item",
      {
        fields: {
          item_name: { stringValue: "Illegal item" },
          quantity: { integerValue: "1" },
          unit_price: { integerValue: "1" },
          subtotal: { integerValue: "1" },
        },
      }
    )
  );
  await expectAllowed(
    "admin can create service category",
    await firestoreRequest(
      admin.token,
      "PATCH",
      "/service_categories/rules-category",
      {
        fields: {
          name: { stringValue: "Kategori Baru" },
          is_active: { booleanValue: true },
        },
      }
    )
  );
  await expectDenied(
    "patient cannot write service category",
    await firestoreRequest(
      patient.token,
      "PATCH",
      "/service_categories/rules-patient-category",
      {
        fields: {
          name: { stringValue: "Tidak Sah" },
          is_active: { booleanValue: true },
        },
      }
    )
  );
  await expectAllowed(
    "admin can update service package",
    await firestoreRequest(
      admin.token,
      "PATCH",
      "/service_packages/rules-package",
      {
        fields: {
          name: { stringValue: "Perawatan Luka Updated" },
          base_price: { integerValue: "125000" },
        },
      },
      ["name", "base_price"]
    )
  );
  await expectDenied(
    "patient cannot update service package",
    await firestoreRequest(
      patient.token,
      "PATCH",
      "/service_packages/rules-package",
      {
        fields: {
          base_price: { integerValue: "1" },
        },
      },
      ["base_price"]
    )
  );
  await expectAllowed(
    "admin can update system settings",
    await firestoreRequest(
      admin.token,
      "PATCH",
      "/system_settings/global_config",
      {
        fields: {
          max_service_radius_km: { integerValue: "20" },
          pharmacy_rate_per_km: { integerValue: "3500" },
        },
      },
      ["max_service_radius_km", "pharmacy_rate_per_km"]
    )
  );
  await expectDenied(
    "nurse cannot update system settings",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      "/system_settings/global_config",
      {
        fields: {
          pharmacy_rate_per_km: { integerValue: "1" },
        },
      },
      ["pharmacy_rate_per_km"]
    )
  );
  await expectAllowed(
    "admin can update staff shift",
    await firestoreRequest(
      admin.token,
      "PATCH",
      "/staff_shifts/rules-nurse-shift",
      {
        fields: {
          end_time: { stringValue: "20:00" },
        },
      },
      ["end_time"]
    )
  );
  await expectAllowed(
    "admin can create staff shift",
    await firestoreRequest(
      admin.token,
      "PATCH",
      "/staff_shifts/rules-admin-created-shift",
      {
        fields: {
          staff_uid: { stringValue: nurse.uid },
          staff_name: { stringValue: "Rules Nurse" },
          staff_role: { stringValue: "nurse" },
          day_of_week: { integerValue: "2" },
          start_time: { stringValue: "08:00" },
          end_time: { stringValue: "16:00" },
          is_active: { booleanValue: true },
        },
      }
    )
  );
  await expectDenied(
    "patient cannot update staff shift",
    await firestoreRequest(
      patient.token,
      "PATCH",
      "/staff_shifts/rules-nurse-shift",
      {
        fields: {
          is_active: { booleanValue: false },
        },
      },
      ["is_active"]
    )
  );
  await expectAllowed(
    "nurse can read own shift",
    await firestoreRequest(
      nurse.token,
      "GET",
      "/staff_shifts/rules-nurse-shift"
    )
  );
  await expectDenied(
    "patient cannot read staff shift",
    await firestoreRequest(
      patient.token,
      "GET",
      "/staff_shifts/rules-nurse-shift"
    )
  );
  await expectAllowed(
    "nurse can update own availability",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      `/users/${nurse.uid}`,
      {
        fields: {
          availability_status: { stringValue: "busy" },
        },
      },
      ["availability_status"]
    )
  );
  await expectDenied(
    "nurse cannot set invalid availability",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      `/users/${nurse.uid}`,
      {
        fields: {
          availability_status: { stringValue: "unknown" },
        },
      },
      ["availability_status"]
    )
  );
  await expectDenied(
    "nurse cannot update availability for another user",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      `/users/${patient.uid}`,
      {
        fields: {
          availability_status: { stringValue: "busy" },
        },
      },
      ["availability_status"]
    )
  );
  await expectAllowed(
    "admin can create percentage promo",
    await firestoreRequest(
      admin.token,
      "PATCH",
      "/promos/rules-admin-percentage",
      {
        fields: {
          code: { stringValue: "PERSEN20" },
          title: { stringValue: "Diskon Persentase" },
          discount_type: { stringValue: "percentage" },
          discount_value: { integerValue: "20" },
          min_transaction: { integerValue: "100000" },
          applicable_categories: {
            arrayValue: {
              values: [
                { stringValue: "keperawatan" },
                { stringValue: "fisioterapi" },
              ],
            },
          },
          quota: { integerValue: "20" },
          used_count: { integerValue: "0" },
          valid_from: { timestampValue: "2026-01-01T00:00:00Z" },
          valid_until: { timestampValue: "2026-12-31T23:59:59Z" },
          is_active: { booleanValue: true },
        },
      }
    )
  );
  await expectAllowed(
    "admin can create fixed nominal promo",
    await firestoreRequest(
      admin.token,
      "PATCH",
      "/promos/rules-admin-fixed",
      {
        fields: {
          code: { stringValue: "HEMAT20K" },
          title: { stringValue: "Potongan Nominal" },
          discount_type: { stringValue: "fixed_amount" },
          discount_value: { integerValue: "20000" },
          min_transaction: { integerValue: "80000" },
          applicable_categories: {
            arrayValue: { values: [{ stringValue: "all" }] },
          },
          quota: { integerValue: "30" },
          used_count: { integerValue: "0" },
          valid_from: { timestampValue: "2026-01-01T00:00:00Z" },
          valid_until: { timestampValue: "2026-12-31T23:59:59Z" },
          is_active: { booleanValue: true },
        },
      }
    )
  );
  await expectDenied(
    "patient cannot create promo",
    await firestoreRequest(
      patient.token,
      "PATCH",
      "/promos/rules-patient-promo",
      {
        fields: {
          code: { stringValue: "ILLEGAL" },
          is_active: { booleanValue: true },
        },
      }
    )
  );
  await expectDenied(
    "patient cannot update promo",
    await firestoreRequest(
      patient.token,
      "PATCH",
      "/promos/rules-promo-percentage",
      {
        fields: {
          used_count: { integerValue: "999" },
        },
      },
      ["used_count"]
    )
  );

  await expectAllowed(
    "assigned nurse can create nursing medical record",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      "/medical_records/rules-nurse-record",
      {
        fields: {
          booking_id: { stringValue: "rules-own-booking" },
          patient_uid: { stringValue: patient.uid },
          staff_uid: { stringValue: nurse.uid },
          staff_name: { stringValue: "Rules Nurse" },
          record_type: { stringValue: "nursing_note" },
          clinical_notes: { stringValue: "Catatan asuhan emulator" },
          attachment_urls: { arrayValue: { values: [] } },
          created_at: { timestampValue: "2026-12-12T00:00:00Z" },
        },
      }
    )
  );
  await expectDenied(
    "nurse cannot create record for another booking",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      "/medical_records/rules-nurse-wrong-booking",
      {
        fields: {
          booking_id: { stringValue: "rules-physio-booking" },
          patient_uid: { stringValue: patient.uid },
          staff_uid: { stringValue: nurse.uid },
          staff_name: { stringValue: "Rules Nurse" },
          record_type: { stringValue: "nursing_note" },
          clinical_notes: { stringValue: "Tidak sah" },
          attachment_urls: { arrayValue: { values: [] } },
        },
      }
    )
  );
  await expectDenied(
    "nurse cannot create record for another patient",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      "/medical_records/rules-nurse-wrong-patient",
      {
        fields: {
          booking_id: { stringValue: "rules-own-booking" },
          patient_uid: { stringValue: otherPatient.uid },
          staff_uid: { stringValue: nurse.uid },
          record_type: { stringValue: "nursing_note" },
          clinical_notes: { stringValue: "Tidak sah" },
          attachment_urls: { arrayValue: { values: [] } },
        },
      }
    )
  );
  await expectAllowed(
    "assigned physiotherapist can create physiotherapy record",
    await firestoreRequest(
      physiotherapist.token,
      "PATCH",
      "/medical_records/rules-physio-record",
      {
        fields: {
          booking_id: { stringValue: "rules-physio-booking" },
          patient_uid: { stringValue: patient.uid },
          staff_uid: { stringValue: physiotherapist.uid },
          record_type: { stringValue: "physiotherapy_note" },
          clinical_notes: { stringValue: "Evaluasi fisioterapi emulator" },
          attachment_urls: { arrayValue: { values: [] } },
        },
      }
    )
  );
  await expectAllowed(
    "assigned lab analyst can create lab record",
    await firestoreRequest(
      labAnalyst.token,
      "PATCH",
      "/medical_records/rules-lab-record",
      {
        fields: {
          booking_id: { stringValue: "rules-lab-booking" },
          patient_uid: { stringValue: patient.uid },
          staff_uid: { stringValue: labAnalyst.uid },
          record_type: { stringValue: "lab_result" },
          clinical_notes: { stringValue: "Hasil lab emulator" },
          attachment_urls: { arrayValue: { values: [] } },
        },
      }
    )
  );

  await expectAllowed(
    "patient can read own medical record",
    await firestoreRequest(
      patient.token,
      "GET",
      "/medical_records/rules-nurse-record"
    )
  );
  await expectDenied(
    "patient cannot read another patient's medical record",
    await firestoreRequest(
      otherPatient.token,
      "GET",
      "/medical_records/rules-nurse-record"
    )
  );
  await expectAllowed(
    "assigned staff can read medical record",
    await firestoreRequest(
      nurse.token,
      "GET",
      "/medical_records/rules-nurse-record"
    )
  );
  await expectDenied(
    "staff without current assignment cannot read medical record",
    await firestoreRequest(
      nurse.token,
      "GET",
      "/medical_records/rules-reassigned-record"
    )
  );
  await expectDenied(
    "staff cannot read record from cancelled booking",
    await firestoreRequest(
      nurse.token,
      "GET",
      "/medical_records/rules-cancelled-record"
    )
  );
  await expectDenied(
    "staff with mismatched booking category cannot read medical record",
    await firestoreRequest(
      physiotherapist.token,
      "GET",
      "/medical_records/rules-nurse-record"
    )
  );
  await expectDenied(
    "pharmacist cannot read clinical medical record",
    await firestoreRequest(
      pharmacist.token,
      "GET",
      "/medical_records/rules-nurse-record"
    )
  );
  await expectDenied(
    "courier cannot read clinical medical record",
    await firestoreRequest(
      courier.token,
      "GET",
      "/medical_records/rules-nurse-record"
    )
  );
  await expectAllowed(
    "admin can read medical record",
    await firestoreRequest(
      admin.token,
      "GET",
      "/medical_records/rules-nurse-record"
    )
  );

  const ownPatientQuery = await queryMedicalRecords(
    "rules.patient@karitascare.id",
    patient.uid
  );
  await expectQueryAllowed("patient collection query returns own medical records", ownPatientQuery);
  if (ownPatientQuery.count < 1) {
    throw new Error("patient collection query returned no own medical records.");
  }

  const otherPatientQuery = await queryMedicalRecords(
    "rules.other@karitascare.id",
    patient.uid
  );
  await expectQueryDenied("patient collection query cannot read another patient's records", otherPatientQuery);

  const staffQuery = await queryMedicalRecords(
    "rules.nurse@karitascare.id",
    patient.uid
  );
  await expectQueryDenied("staff collection query is not a patient query", staffQuery);

  await expectAllowed(
    "assigned nurse can create record with matching attachment path",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      "/medical_records/rules-valid-attachment",
      {
        fields: {
          booking_id: { stringValue: "rules-own-booking" },
          patient_uid: { stringValue: patient.uid },
          staff_uid: { stringValue: nurse.uid },
          record_type: { stringValue: "nursing_note" },
          clinical_notes: { stringValue: "Attachment path valid" },
          attachment_urls: {
            arrayValue: {
              values: [
                { stringValue: `clinical_attachments/${patient.uid}/rules-own-booking/wound.png` },
              ],
            },
          },
        },
      }
    )
  );
  await expectDenied(
    "attachment path for another patient is denied",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      "/medical_records/rules-wrong-attachment-patient",
      {
        fields: {
          booking_id: { stringValue: "rules-own-booking" },
          patient_uid: { stringValue: patient.uid },
          staff_uid: { stringValue: nurse.uid },
          record_type: { stringValue: "nursing_note" },
          clinical_notes: { stringValue: "Invalid attachment" },
          attachment_urls: {
            arrayValue: {
              values: [
                { stringValue: `clinical_attachments/${otherPatient.uid}/rules-own-booking/wound.png` },
              ],
            },
          },
        },
      }
    )
  );
  await expectDenied(
    "attachment path for another booking is denied",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      "/medical_records/rules-wrong-attachment-booking",
      {
        fields: {
          booking_id: { stringValue: "rules-own-booking" },
          patient_uid: { stringValue: patient.uid },
          staff_uid: { stringValue: nurse.uid },
          record_type: { stringValue: "nursing_note" },
          clinical_notes: { stringValue: "Invalid attachment" },
          attachment_urls: {
            arrayValue: {
              values: [
                { stringValue: `clinical_attachments/${patient.uid}/rules-physio-booking/wound.png` },
              ],
            },
          },
        },
      }
    )
  );
  await expectDenied(
    "download URL attachment is denied",
    await firestoreRequest(
      nurse.token,
      "PATCH",
      "/medical_records/rules-download-url-attachment",
      {
        fields: {
          booking_id: { stringValue: "rules-own-booking" },
          patient_uid: { stringValue: patient.uid },
          staff_uid: { stringValue: nurse.uid },
          record_type: { stringValue: "nursing_note" },
          clinical_notes: { stringValue: "Invalid URL attachment" },
          attachment_urls: {
            arrayValue: {
              values: [
                { stringValue: "https://firebasestorage.googleapis.com/v0/b/example/o/clinical_attachments%2Fpatient%2Fbooking%2Fwound.png?token=fake" },
              ],
            },
          },
        },
      }
    )
  );
  await expectDenied(
    "inactive staff cannot create medical record",
    await firestoreRequest(
      inactive.token,
      "PATCH",
      "/medical_records/rules-inactive-record",
      {
        fields: {
          booking_id: { stringValue: "rules-own-booking" },
          patient_uid: { stringValue: patient.uid },
          staff_uid: { stringValue: inactive.uid },
          record_type: { stringValue: "nursing_note" },
          clinical_notes: { stringValue: "Tidak sah" },
          attachment_urls: { arrayValue: { values: [] } },
        },
      }
    )
  );

  console.log("Firestore rules emulator tests completed successfully.");
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
