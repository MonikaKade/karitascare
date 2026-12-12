import { randomUUID } from "node:crypto";
import { initializeApp, getApps } from "firebase-admin/app";
import { getFirestore, FieldValue } from "firebase-admin/firestore";

const projectId = process.env.GCLOUD_PROJECT ?? "";
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST ?? "";
const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST ?? "";
const fnUrl = process.env.FUNCTIONS_EMULATOR_URL ?? "";

if (!projectId || !authHost || !firestoreHost || !fnUrl) {
  throw new Error(
    "Refusing to run without GCLOUD_PROJECT, FIREBASE_AUTH_EMULATOR_HOST, " +
    "FIRESTORE_EMULATOR_HOST, and FUNCTIONS_EMULATOR_URL."
  );
}

if (getApps().length === 0) initializeApp({ projectId });
const db = getFirestore();
const suffix = randomUUID();

type User = { uid: string; token: string };
type Result = { status: number; body: Record<string, unknown> };
type ErrorBody = { error?: { status?: string } };

type BookingState = {
  courier_uid?: unknown;
  courier_name?: unknown;
  status?: unknown;
};

async function readBooking(id: string): Promise<BookingState> {
  const snap = await db.collection("bookings").doc(id).get();
  return snap.data() as BookingState;
}

async function readCount(uid: string): Promise<unknown> {
  return (await db.collection("users").doc(uid).get()).get("active_task_count_today");
}

async function readJson(response: Response, context: string): Promise<Record<string, unknown>> {
  const raw = await response.text();
  try {
    const parsed: unknown = JSON.parse(raw);
    if (!parsed || typeof parsed !== "object") throw new Error("JSON body is not an object");
    return parsed as Record<string, unknown>;
  } catch {
    throw new Error(
      `${context}: expected JSON, got HTTP ${response.status} ${response.statusText}; raw response body: ${raw}`
    );
  }
}

async function signUp(role: string, active = true, label = role, createDoc = true): Promise<User> {
  const email = `${label}.${suffix}.${randomUUID()}@example.test`;
  const response = await fetch(
    `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-api-key`,
    { method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password: "Password123!", returnSecureToken: true }) }
  );
  const body = await readJson(response, "Auth emulator signup failed") as { localId?: string; idToken?: string; error?: unknown };
  if (!response.ok || !body.localId || !body.idToken) {
    throw new Error(`Auth emulator signup failed: ${JSON.stringify(body)}`);
  }
  if (createDoc) await db.collection("users").doc(body.localId).set({
    uid: body.localId, role, full_name: `${role} test`, email,
    is_active: active, availability_status: role === "courier" ? "available" : null,
    active_task_count_today: 0,
  });
  return { uid: body.localId, token: body.idToken };
}

async function call(token: string | undefined, data: unknown): Promise<Result> {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (token) headers.Authorization = `Bearer ${token}`;
  const response = await fetch(fnUrl, {
    method: "POST", headers, body: JSON.stringify({ data }),
  });
  return { status: response.status, body: await readJson(response, "Callable response") };
}

async function waitForFunctionReady(timeoutMs = 60_000): Promise<void> {
  const deadline = Date.now() + timeoutMs;
  let lastFailure = "no response";
  while (Date.now() < deadline) {
    try {
      const response = await fetch(fnUrl, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ data: {} }),
      });
      const body = await readJson(response, "Functions Emulator readiness check");
      const callableStatus = (body.error as { status?: unknown } | undefined)?.status;
      if (typeof callableStatus === "string") {
        console.log(`Functions Emulator ready: autoAssignCourier responded with ${callableStatus}`);
        return;
      }
      lastFailure = `HTTP ${response.status} ${response.statusText}, JSON: ${JSON.stringify(body)}`;
    } catch (error) {
      lastFailure = error instanceof Error ? error.message : String(error);
    }
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
  throw new Error(`Timed out after ${timeoutMs}ms waiting for Functions Emulator definition autoAssignCourier at ${fnUrl}. Last response: ${lastFailure}`);
}

function expect(actual: boolean, message: string): void {
  if (!actual) throw new Error(message);
}

function expectCode(result: Result, code: string, message: string): void {
  const body = result.body as ErrorBody;
  expect(body.error?.status === code, `${message}: ${JSON.stringify(result.body)}`);
}

async function shift(uid: string): Promise<void> {
  const day = new Date(Date.now() + 8 * 60 * 60 * 1000).getUTCDay() || 7;
  await db.collection("staff_shifts").doc(`test-${suffix}-${uid}`).set({
    staff_uid: uid, staff_role: "courier", day_of_week: day,
    start_time: "00:00", end_time: "23:59", is_active: true,
  });
}

async function booking(id: string, extra: Record<string, unknown> = {}): Promise<void> {
  await db.collection("bookings").doc(id).set({
    booking_number: `TEST-${suffix}-${id}`, patient_uid: `patient-${suffix}`,
    category_id: "farmasi", status: "searching_staff", courier_uid: null,
    ...extra, updated_at: FieldValue.serverTimestamp(),
  });
}

async function main(): Promise<void> {
  await waitForFunctionReady();
  const pharmacist = await signUp("pharmacist");
  const patient = await signUp("patient");
  const nurse = await signUp("nurse");
  const admin = await signUp("admin");
  const inactive = await signUp("pharmacist", false, "inactive-pharmacist");
  const noUserDoc = await signUp("patient", true, "no-user-doc", false);
  const courier = await signUp("courier");
  await shift(courier.uid);

  expectCode(await call(undefined, { bookingId: "missing" }), "UNAUTHENTICATED", "unauthenticated");
  for (const user of [patient, nurse, admin, inactive, noUserDoc]) {
    expectCode(await call(user.token, { bookingId: "missing" }), "PERMISSION_DENIED", "unauthorized caller");
  }
  expectCode(await call(pharmacist.token, {}), "INVALID_ARGUMENT", "invalid input");
  expectCode(await call(pharmacist.token, { bookingId: `missing-${suffix}` }), "NOT_FOUND", "missing booking");

  const wrongCategory = `wrong-category-${suffix}`;
  await booking(wrongCategory, { category_id: "keperawatan" });
  expectCode(await call(pharmacist.token, { bookingId: wrongCategory }), "FAILED_PRECONDITION", "wrong category");
  const wrongStatus = `wrong-status-${suffix}`;
  await booking(wrongStatus, { status: "ready_to_pack" });
  expectCode(await call(pharmacist.token, { bookingId: wrongStatus }), "FAILED_PRECONDITION", "wrong status");

  const existing = `existing-${suffix}`;
  await booking(existing, { courier_uid: courier.uid, courier_name: "Existing courier" });
  const existingBefore = await readBooking(existing);
  const before = await readCount(courier.uid);
  const existingResult = await call(pharmacist.token, { bookingId: existing });
  const existingAfter = await readBooking(existing);
  const after = await readCount(courier.uid);
  expect(existingResult.status === 200, "existing assignment response");
  expect((existingResult.body.result as Record<string, unknown>)?.courierUid === courier.uid, "existing assignment UID");
  expect(before === after && JSON.stringify(existingBefore) === JSON.stringify(existingAfter), "existing assignment changed booking or counter");

  await db.collection("users").doc(courier.uid).update({ availability_status: "busy" });
  const noCourier = `no-courier-${suffix}`;
  await booking(noCourier);
  const noCourierBefore = await readBooking(noCourier);
  const noCourierCountBefore = await readCount(courier.uid);
  expectCode(await call(pharmacist.token, { bookingId: noCourier }), "FAILED_PRECONDITION", "no courier");
  expect(JSON.stringify(noCourierBefore) === JSON.stringify(await readBooking(noCourier)), "no-courier booking changed");
  expect(noCourierCountBefore === await readCount(courier.uid), "no-courier counter changed");
  await db.collection("users").doc(courier.uid).update({ availability_status: "available" });

  const normal = `normal-${suffix}`;
  await booking(normal);
  const normalBefore = await readCount(courier.uid) as number;
  const normalResult = await call(pharmacist.token, { bookingId: normal });
  const normalAfter = await readCount(courier.uid) as number;
  const normalDoc = await readBooking(normal);
  expect(normalResult.status === 200, "normal assignment");
  expect(normalDoc.courier_uid === courier.uid && normalDoc.courier_name === `${"courier"} test`, "normal booking assignment");
  expect((normalResult.body.result as Record<string, unknown>)?.courierUid === courier.uid, "normal response UID");
  expect(normalAfter === normalBefore + 1, "normal counter increment");

  const same = `same-${suffix}`;
  await booking(same);
  const sameBefore = await readCount(courier.uid) as number;
  const sameResults = await Promise.all([
    call(pharmacist.token, { bookingId: same }), call(pharmacist.token, { bookingId: same }),
  ]);
  const sameDoc = await db.collection("bookings").doc(same).get();
  const sameAfter = await readCount(courier.uid) as number;
  expect(sameResults.every((r) => r.status === 200), "same booking concurrency responses");
  expect(sameResults.every((r) => (r.body.result as Record<string, unknown>)?.courierUid === courier.uid && (r.body.result as Record<string, unknown>)?.courierName === `${"courier"} test`), "same booking response assignment");
  expect(sameDoc.get("courier_uid") === courier.uid && sameDoc.get("courier_name") === `${"courier"} test`, "same booking single assignment");
  expect(sameAfter === sameBefore + 1, "same booking counter incremented more than once");

  const one = `one-${suffix}`;
  const two = `two-${suffix}`;
  await booking(one); await booking(two);
  const beforePair = (await db.collection("users").doc(courier.uid).get()).get("active_task_count_today") as number;
  const pairResults = await Promise.all([
    call(pharmacist.token, { bookingId: one }), call(pharmacist.token, { bookingId: two }),
  ]);
  const count = (await db.collection("users").doc(courier.uid).get()).get("active_task_count_today") as number;
  const oneDoc = await readBooking(one);
  const twoDoc = await readBooking(two);
  expect(pairResults.every((r) => r.status === 200), "two booking concurrency responses");
  for (const [result, bookingDoc, label] of [[pairResults[0], oneDoc, "one"], [pairResults[1], twoDoc, "two"]] as const) {
    const response = result.body.result as Record<string, unknown>;
    expect(typeof response?.courierUid === "string" && typeof response?.courierName === "string", `${label} response assignment valid`);
    expect(bookingDoc.courier_uid === response.courierUid && bookingDoc.courier_name === response.courierName, `${label} response does not match booking`);
    expect(bookingDoc.courier_uid === courier.uid && bookingDoc.courier_name === `${"courier"} test`, `${label} booking assignment valid`);
  }
  expect(count === beforePair + 2, "counter lost update");

  console.log("PASS autoAssignCourier authorization, validation, idempotency, and concurrency");
}

main().catch((error: unknown) => { console.error(error); process.exit(1); });
