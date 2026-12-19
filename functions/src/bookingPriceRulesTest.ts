import { getApps, initializeApp } from "firebase-admin/app";
import { getFirestore } from "firebase-admin/firestore";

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
  const response = await fetch(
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
  if (!response.ok) {
    const signInResponse = await fetch(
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
    if (!signInResponse.ok) throw new Error(await signInResponse.text());
    const signInBody = (await signInResponse.json()) as {
      localId: string;
      idToken: string;
    };
    return { uid: signInBody.localId, token: signInBody.idToken };
  }
  const body = (await response.json()) as {
    localId: string;
    idToken: string;
  };
  return { uid: body.localId, token: body.idToken };
}

async function createBooking(
  token: string,
  bookingId: string,
  uid: string,
  packageId: string,
  categoryId: string,
  subtotal: number,
  deliveryFee: number,
  discountAmount: number,
  grandTotal: number,
  status = "searching_staff"
): Promise<{ ok: boolean; status: number; body: unknown }> {
  const response = await fetch(
    `http://${firestoreHost}/v1/projects/${projectId}/databases/(default)/documents/bookings/${bookingId}`,
    {
      method: "PATCH",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        fields: {
          booking_number: { stringValue: `KHC-PRICE-${bookingId}` },
          patient_uid: { stringValue: uid },
          category_id: { stringValue: categoryId },
          package_id: { stringValue: packageId },
          is_prescription_verified: { booleanValue: false },
          is_exported_to_simrs: { booleanValue: false },
          status: { stringValue: status },
          pricing: {
            mapValue: {
              fields: {
                service_subtotal: { integerValue: String(subtotal) },
                delivery_fee: { integerValue: String(deliveryFee) },
                discount_amount: { integerValue: String(discountAmount) },
                grand_total: { integerValue: String(grandTotal) },
              },
            },
          },
          payment_summary: {
            mapValue: {
              fields: {
                method: { stringValue: "cod" },
                status: { stringValue: "unpaid" },
              },
            },
          },
        },
      }),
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

async function runCase(
  label: string,
  operation: () => Promise<{ ok: boolean; status: number; body: unknown }>,
  expected: "allow" | "deny"
): Promise<void> {
  const result = await operation();
  const passed = expected === "allow" ? result.ok : !result.ok;
  if (!passed) {
    throw new Error(
      `${label}: expected ${expected}, got HTTP ${result.status}: ${JSON.stringify(result.body)}`
    );
  }
  console.log(
    `${expected === "allow" ? "PASS ALLOW" : "PASS DENY"} | ${label} | HTTP ${result.status}`
  );
}

async function main(): Promise<void> {
  const patient = await signUp("booking.price.patient@karitascare.id");

  await db.collection("users").doc(patient.uid).set({
    role: "patient",
    full_name: "Booking Price Patient",
    email: "booking.price.patient@karitascare.id",
    is_active: true,
  });

  await db.collection("service_packages").doc("pkg-price-active").set({
    package_id: "pkg-price-active",
    category_id: "keperawatan",
    name: "Perawatan Luka Harga Uji",
    base_price: 100000,
    is_active: true,
  });
  await db.collection("service_packages").doc("pkg-price-inactive").set({
    package_id: "pkg-price-inactive",
    category_id: "keperawatan",
    name: "Perawatan Luka Tidak Aktif",
    base_price: 100000,
    is_active: false,
  });
  await db.collection("service_packages").doc("pkg-price-farmasi").set({
    package_id: "pkg-price-farmasi",
    category_id: "farmasi",
    name: "Paket Farmasi Uji",
    base_price: 0,
    is_active: true,
  });

  await runCase(
    "active package with matching price",
    () =>
      createBooking(
        patient.token,
        "price-active",
        patient.uid,
        "pkg-price-active",
        "keperawatan",
        100000,
        0,
        0,
        100000,
        "searching_staff"
      ),
    "allow"
  );

  await runCase(
    "active package pending_verification status remains allowed",
    () =>
      createBooking(
        patient.token,
        "price-pending-verification",
        patient.uid,
        "pkg-price-active",
        "keperawatan",
        100000,
        0,
        0,
        100000,
        "pending_verification"
      ),
    "allow"
  );

  await runCase(
    "active package waiting_payment status remains allowed",
    () =>
      createBooking(
        patient.token,
        "price-waiting-payment",
        patient.uid,
        "pkg-price-active",
        "keperawatan",
        100000,
        0,
        0,
        100000,
        "waiting_payment"
      ),
    "allow"
  );

  await runCase(
    "missing package",
    () =>
      createBooking(
        patient.token,
        "price-missing",
        patient.uid,
        "pkg-price-missing",
        "keperawatan",
        100000,
        0,
        0,
        100000
      ),
    "deny"
  );

  await runCase(
    "inactive package",
    () =>
      createBooking(
        patient.token,
        "price-inactive",
        patient.uid,
        "pkg-price-inactive",
        "keperawatan",
        100000,
        0,
        0,
        100000
      ),
    "deny"
  );

  await runCase(
    "category does not match package",
    () =>
      createBooking(
        patient.token,
        "price-category-mismatch",
        patient.uid,
        "pkg-price-active",
        "fisioterapi",
        100000,
        0,
        0,
        100000
      ),
    "deny"
  );

  await runCase(
    "subtotal lower than base_price",
    () =>
      createBooking(
        patient.token,
        "price-subtotal-low",
        patient.uid,
        "pkg-price-active",
        "keperawatan",
        90000,
        0,
        0,
        90000
      ),
    "deny"
  );

  await runCase(
    "subtotal higher than base_price",
    () =>
      createBooking(
        patient.token,
        "price-subtotal-high",
        patient.uid,
        "pkg-price-active",
        "keperawatan",
        110000,
        0,
        0,
        110000
      ),
    "deny"
  );

  await runCase(
    "nonzero delivery_fee",
    () =>
      createBooking(
        patient.token,
        "price-delivery",
        patient.uid,
        "pkg-price-active",
        "keperawatan",
        100000,
        5000,
        0,
        105000
      ),
    "deny"
  );

  await runCase(
    "nonzero discount_amount",
    () =>
      createBooking(
        patient.token,
        "price-discount",
        patient.uid,
        "pkg-price-active",
        "keperawatan",
        100000,
        0,
        10000,
        90000
      ),
    "deny"
  );

  await runCase(
    "wrong grand_total",
    () =>
      createBooking(
        patient.token,
        "price-grand-total",
        patient.uid,
        "pkg-price-active",
        "keperawatan",
        100000,
        0,
        0,
        95000
      ),
    "deny"
  );

  await runCase(
    "farmasi package through non-farmasi rule",
    () =>
      createBooking(
        patient.token,
        "price-farmasi",
        patient.uid,
        "pkg-price-active",
        "farmasi",
        0,
        0,
        0,
        0,
        "pending_verification"
      ),
    "deny"
  );

  await runCase(
    "valid farmasi package remains allowed",
    () =>
      createBooking(
        patient.token,
        "price-farmasi-valid",
        patient.uid,
        "pkg-price-farmasi",
        "farmasi",
        0,
        0,
        0,
        0,
        "pending_verification"
      ),
    "allow"
  );

  console.log("Non-farmasi booking price Rules emulator tests completed.");
}

main().catch((error: unknown) => {
  console.error(error);
  process.exit(1);
});
