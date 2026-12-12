import { FieldValue, Timestamp, getFirestore } from "firebase-admin/firestore";
import { getAuth } from "firebase-admin/auth";
import { logger } from "firebase-functions/v2";
import { onDocumentWritten } from "firebase-functions/v2/firestore";
import { HttpsError, onCall } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";

const db = getFirestore();

/**
 * Converts a Date to WITA (UTC+8, Tambolaka / NTT) day_of_week (1=Mon..7=Sun)
 * and HH:mm 24-hour string.
 */
function toWitaDayAndTime(date: Date): { dayOfWeek: number; timeStr: string } {
  const witaMs = date.getTime() + 8 * 60 * 60 * 1000;
  const wita = new Date(witaMs);
  const jsDay = wita.getUTCDay(); // 0=Sun..6=Sat
  const dayOfWeek = jsDay === 0 ? 7 : jsDay;
  const hh = String(wita.getUTCHours()).padStart(2, "0");
  const mm = String(wita.getUTCMinutes()).padStart(2, "0");
  return { dayOfWeek, timeStr: `${hh}:${mm}` };
}

async function findLeastLoadedAvailableStaff(
  staffRole: string,
  targetDate: Date,
  tx?: FirebaseFirestore.Transaction
): Promise<{ uid: string; fullName: string } | null> {
  const { dayOfWeek, timeStr } = toWitaDayAndTime(targetDate);

  const shiftsQuery = db
    .collection("staff_shifts")
    .where("staff_role", "==", staffRole)
    .where("day_of_week", "==", dayOfWeek)
    .where("is_active", "==", true);
  const shiftsSnap = tx ? await tx.get(shiftsQuery) : await shiftsQuery.get();

  const onShiftUids = new Set<string>();
  for (const doc of shiftsSnap.docs) {
    const start = (doc.get("start_time") as string) ?? "00:00";
    const end = (doc.get("end_time") as string) ?? "23:59";
    if (timeStr >= start && timeStr <= end) {
      const uid = doc.get("staff_uid") as string | undefined;
      if (uid) onShiftUids.add(uid);
    }
  }

  if (onShiftUids.size === 0) {
    return null;
  }

  const usersQuery = db
    .collection("users")
    .where("role", "==", staffRole)
    .where("availability_status", "==", "available")
    .where("is_active", "==", true)
    .orderBy("active_task_count_today", "asc");
  const usersSnap = tx ? await tx.get(usersQuery) : await usersQuery.get();

  for (const userDoc of usersSnap.docs) {
    if (onShiftUids.has(userDoc.id)) {
      return {
        uid: userDoc.id,
        fullName: (userDoc.get("full_name") as string) ?? "Petugas RS",
      };
    }
  }

  return null;
}

export const autoAssignStaff = onDocumentWritten(
  "bookings/{bookingId}",
  async (event) => {
    const after = event.data?.after;
    if (!after?.exists) return;

    const beforeStatus = event.data?.before?.get("status") as string | undefined;
    const afterStatus = after.get("status") as string | undefined;
    const categoryId = after.get("category_id") as string | undefined;
    const alreadyAssigned = after.get("assigned_staff_uid") as string | null;

    if (
      afterStatus !== "searching_staff" ||
      beforeStatus === "searching_staff" ||
      categoryId === "farmasi" ||
      alreadyAssigned
    ) {
      return;
    }

    if (!categoryId) return;

    const catDoc = await db
      .collection("service_categories")
      .doc(categoryId)
      .get();
    const requiredRole =
      (catDoc.get("required_staff_role") as string | undefined) ??
      (categoryId === "fisioterapi"
        ? "physiotherapist"
        : categoryId === "lab"
          ? "lab_analyst"
          : "nurse");

    const scheduledRaw = after.get("scheduled_at");
    const targetDate =
      scheduledRaw instanceof Timestamp ? scheduledRaw.toDate() : new Date();

    const candidate = await findLeastLoadedAvailableStaff(
      requiredRole,
      targetDate
    );

    if (!candidate) {
      logger.warn(
        `No available staff with active shift for booking ${after.id} (role=${requiredRole})`
      );
      return;
    }

    await db.runTransaction(async (tx) => {
      const bookingSnap = await tx.get(after.ref);
      if (bookingSnap.get("assigned_staff_uid")) return;

      tx.update(after.ref, {
        assigned_staff_uid: candidate.uid,
        assigned_staff_name: candidate.fullName,
        status: "assigned",
        updated_at: FieldValue.serverTimestamp(),
      });
      tx.update(db.collection("users").doc(candidate.uid), {
        active_task_count_today: FieldValue.increment(1),
      });
    });

    logger.info(
      `Assigned ${candidate.fullName} (${candidate.uid}) to booking ${after.id}`
    );
  }
);

export const autoAssignCourier = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Login diperlukan.");
  }

  const bookingId = request.data?.bookingId;
  if (typeof bookingId !== "string" || bookingId.trim().length === 0) {
    throw new HttpsError("invalid-argument", "bookingId wajib diisi.");
  }

  const bookingRef = db.collection("bookings").doc(bookingId);
  const callerRef = db.collection("users").doc(request.auth.uid);
  let assignment: { courierUid: string; courierName: string } | null = null;

  await db.runTransaction(async (tx) => {
    const callerSnap = await tx.get(callerRef);
    if (
      !callerSnap.exists ||
      callerSnap.get("role") !== "pharmacist" ||
      callerSnap.get("is_active") !== true
    ) {
      throw new HttpsError(
        "permission-denied",
        "Hanya pharmacist aktif yang dapat mencari kurir."
      );
    }

    const bookingSnap = await tx.get(bookingRef);
    if (!bookingSnap.exists) {
      throw new HttpsError("not-found", "Pesanan tidak ditemukan.");
    }

    const categoryId = bookingSnap.get("category_id");
    const status = bookingSnap.get("status");
    const existingUid = bookingSnap.get("courier_uid") as string | null;
    const existingName = bookingSnap.get("courier_name") as string | null;

    if (categoryId !== "farmasi" || status !== "searching_staff") {
      throw new HttpsError(
        "failed-precondition",
        "Pesanan farmasi harus berstatus searching_staff."
      );
    }

    if (existingUid) {
      assignment = {
        courierUid: existingUid,
        courierName: existingName ?? "Kurir RS",
      };
      return;
    }

    const candidate = await findLeastLoadedAvailableStaff(
      "courier",
      new Date(),
      tx
    );
    if (!candidate) {
      throw new HttpsError(
        "failed-precondition",
        "Tidak ada kurir RS yang sedang bertugas dan tersedia saat ini."
      );
    }

    const candidateRef = db.collection("users").doc(candidate.uid);
    const candidateSnap = await tx.get(candidateRef);
    if (
      !candidateSnap.exists ||
      candidateSnap.get("role") !== "courier" ||
      candidateSnap.get("is_active") !== true ||
      candidateSnap.get("availability_status") !== "available"
    ) {
      throw new HttpsError(
        "failed-precondition",
        "Kurir yang dipilih tidak lagi memenuhi syarat."
      );
    }

    tx.update(bookingRef, {
      courier_uid: candidate.uid,
      courier_name: candidate.fullName,
      status: "searching_staff",
      updated_at: FieldValue.serverTimestamp(),
    });
    tx.update(candidateRef, {
      active_task_count_today: FieldValue.increment(1),
    });
    assignment = { courierUid: candidate.uid, courierName: candidate.fullName };
  });

  if (!assignment) {
    throw new HttpsError("internal", "Assignment courier tidak selesai.");
  }

  return assignment;
});

export const resetDailyTaskCounts = onSchedule(
  {
    schedule: "0 0 * * *",
    timeZone: "Asia/Makassar",
  },
  async () => {
    const staffRoles = [
      "nurse",
      "physiotherapist",
      "lab_analyst",
      "pharmacist",
      "courier",
    ];
    const snap = await db
      .collection("users")
      .where("role", "in", staffRoles)
      .get();

    if (snap.empty) return;

    const batch = db.batch();
    for (const doc of snap.docs) {
      batch.update(doc.ref, { active_task_count_today: 0 });
    }
    await batch.commit();
    logger.info(`Reset active_task_count_today for ${snap.size} staff users.`);
  }
);

export const createInternalUser = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Login diperlukan.");
  }

  const caller = await getAuth().getUser(request.auth.uid);
  const callerDoc = await db.collection("users").doc(request.auth.uid).get();
  if (
    callerDoc.get("role") !== "admin" ||
    callerDoc.get("is_active") !== true
  ) {
    throw new HttpsError(
      "permission-denied",
      "Hanya admin aktif yang dapat membuat akun petugas."
    );
  }

  const email = (request.data?.email as string | undefined)?.trim();
  const password = request.data?.password as string | undefined;
  const fullName = (request.data?.fullName as string | undefined)?.trim();
  const phoneNumber =
    (request.data?.phoneNumber as string | undefined)?.trim() ?? "";
  const role = request.data?.role as string | undefined;
  const allowedRoles = [
    "nurse",
    "physiotherapist",
    "lab_analyst",
    "pharmacist",
    "courier",
  ];

  if (!email || !password || !fullName || !role || !allowedRoles.includes(role)) {
    throw new HttpsError(
      "invalid-argument",
      "Email, password, nama, dan role petugas wajib diisi."
    );
  }
  if (password.length < 6) {
    throw new HttpsError(
      "invalid-argument",
      "Password minimal 6 karakter."
    );
  }

  const existing = await getAuth().getUserByEmail(email).catch(() => null);
  if (existing) {
    throw new HttpsError("already-exists", "Email petugas sudah terdaftar.");
  }

  const user = await getAuth().createUser({
    email,
    password,
    displayName: fullName,
  });
  await db.collection("users").doc(user.uid).set({
    uid: user.uid,
    role,
    full_name: fullName,
    phone_number: phoneNumber,
    email,
    no_rm_rs: null,
    birth_date: null,
    gender: null,
    str_sip_number: null,
    availability_status: "available",
    active_task_count_today: 0,
    fcm_token: "",
    is_active: true,
    created_at: FieldValue.serverTimestamp(),
  });

  logger.info(`Admin ${caller.uid} created internal user ${user.uid}`);
  return { uid: user.uid };
});
