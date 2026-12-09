import { getApps, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, GeoPoint, getFirestore } from "firebase-admin/firestore";

const projectId = process.env.GCLOUD_PROJECT || "karitascare";

if (getApps().length === 0) {
  initializeApp({ projectId });
}

const db = getFirestore();
const auth = getAuth();

type FirestoreRestValue =
  | { stringValue: string }
  | { integerValue: string }
  | { doubleValue: number }
  | { booleanValue: boolean }
  | { nullValue: null }
  | { timestampValue: string }
  | { geoPointValue: { latitude: number; longitude: number } };

function toRestFields(
  data: Record<string, unknown>
): Record<string, FirestoreRestValue> {
  const fields: Record<string, FirestoreRestValue> = {};
  for (const [key, value] of Object.entries(data)) {
    if (value === null || value === undefined) {
      fields[key] = { nullValue: null };
    } else if (typeof value === "string") {
      fields[key] = { stringValue: value };
    } else if (typeof value === "boolean") {
      fields[key] = { booleanValue: value };
    } else if (typeof value === "number") {
      fields[key] = Number.isInteger(value)
        ? { integerValue: String(value) }
        : { doubleValue: value };
    } else if (value instanceof GeoPoint) {
      fields[key] = {
        geoPointValue: { latitude: value.latitude, longitude: value.longitude },
      };
    } else if (value instanceof Date) {
      fields[key] = { timestampValue: value.toISOString() };
    } else {
      // FieldValue.serverTimestamp() or fallback
      fields[key] = { timestampValue: new Date().toISOString() };
    }
  }
  return fields;
}

async function setDoc(
  collection: string,
  docId: string,
  data: Record<string, unknown>
): Promise<void> {
  const emulatorHost = process.env.FIRESTORE_EMULATOR_HOST;
  if (emulatorHost) {
    const url = `http://${emulatorHost}/v1/projects/${projectId}/databases/(default)/documents/${collection}/${docId}`;
    const res = await fetch(url, {
      method: "PATCH",
      headers: {
        "Content-Type": "application/json",
        Authorization: "Bearer owner",
      },
      body: JSON.stringify({ fields: toRestFields(data) }),
    });
    if (!res.ok) {
      const text = await res.text();
      throw new Error(`Emulator REST write failed (${res.status}): ${text}`);
    }
    return;
  }

  await db.collection(collection).doc(docId).set(data, { merge: true });
}

interface SeedUser {
  uid: string;
  email: string;
  password: string;
  role:
    | "patient"
    | "admin"
    | "nurse"
    | "physiotherapist"
    | "lab_analyst"
    | "pharmacist"
    | "courier";
  full_name: string;
  phone_number: string;
  no_rm_rs: string | null;
  gender: "L" | "P" | null;
  str_sip_number: string | null;
  availability_status: "available" | "busy" | "offline" | null;
}

const SEED_USERS: SeedUser[] = [
  {
    uid: "seed-patient-01",
    email: "pasien.demo@karitascare.id",
    password: "Password123!",
    role: "patient",
    full_name: "Bapak Yohanes Umbu",
    phone_number: "+6281234567801",
    no_rm_rs: "RM-2026-0001",
    gender: "L",
    str_sip_number: null,
    availability_status: null,
  },
  {
    uid: "seed-admin-01",
    email: "admin@karitascare.id",
    password: "Password123!",
    role: "admin",
    full_name: "Sr. Maria Karitas",
    phone_number: "+6281234567802",
    no_rm_rs: null,
    gender: "P",
    str_sip_number: null,
    availability_status: null,
  },
  {
    uid: "seed-nurse-01",
    email: "perawat@karitascare.id",
    password: "Password123!",
    role: "nurse",
    full_name: "Ns. Elisabeth Dadi, S.Kep",
    phone_number: "+6281234567803",
    no_rm_rs: null,
    gender: "P",
    str_sip_number: "STR-1234567890",
    availability_status: "available",
  },
  {
    uid: "seed-physio-01",
    email: "fisioterapis@karitascare.id",
    password: "Password123!",
    role: "physiotherapist",
    full_name: "Ftr. Andreas Lede, S.Ft",
    phone_number: "+6281234567804",
    no_rm_rs: null,
    gender: "L",
    str_sip_number: "STR-2234567890",
    availability_status: "available",
  },
  {
    uid: "seed-lab-01",
    email: "analis@karitascare.id",
    password: "Password123!",
    role: "lab_analyst",
    full_name: "Yuliana Bili, A.Md.AK",
    phone_number: "+6281234567805",
    no_rm_rs: null,
    gender: "P",
    str_sip_number: "STR-3234567890",
    availability_status: "available",
  },
  {
    uid: "seed-pharmacist-01",
    email: "farmasi@karitascare.id",
    password: "Password123!",
    role: "pharmacist",
    full_name: "apt. Stefanus Kaka, S.Farm",
    phone_number: "+6281234567806",
    no_rm_rs: null,
    gender: "L",
    str_sip_number: "SIPA-4234567890",
    availability_status: "available",
  },
  {
    uid: "seed-courier-01",
    email: "kurir@karitascare.id",
    password: "Password123!",
    role: "courier",
    full_name: "Petrus Malo",
    phone_number: "+6281234567807",
    no_rm_rs: null,
    gender: "L",
    str_sip_number: null,
    availability_status: "available",
  },
];

async function seedGlobalConfig(): Promise<void> {
  await setDoc("system_settings", "global_config", {
    hospital_name: "RS Karitas Weetabula",
    hospital_address:
      "Jl. Bulgur No. 1 Kec. Tambolaka, Sumba Barat Daya, NTT",
    hospital_coordinates: new GeoPoint(-9.4281, 119.2403),
    max_service_radius_km: 15,
    pharmacy_rate_per_km: 3000,
    emergency_phone: "0821-9982-6890",
    info_phone: "0821-3271-4351",
    hospital_qris_image_url: "",
  });
  console.log("Seeded system_settings/global_config");
}

async function seedUsersAndShifts(): Promise<void> {
  const shiftRoles = new Set([
    "nurse",
    "physiotherapist",
    "lab_analyst",
    "pharmacist",
    "courier",
  ]);

  for (const user of SEED_USERS) {
    try {
      await auth.getUser(user.uid);
      await auth.updateUser(user.uid, {
        email: user.email,
        displayName: user.full_name,
        phoneNumber: user.phone_number,
      });
    } catch {
      await auth.createUser({
        uid: user.uid,
        email: user.email,
        password: user.password,
        displayName: user.full_name,
        phoneNumber: user.phone_number,
      });
    }

    await setDoc("users", user.uid, {
      uid: user.uid,
      role: user.role,
      full_name: user.full_name,
      phone_number: user.phone_number,
      email: user.email,
      no_rm_rs: user.no_rm_rs,
      birth_date: null,
      gender: user.gender,
      str_sip_number: user.str_sip_number,
      availability_status: user.availability_status,
      active_task_count_today: 0,
      fcm_token: "",
      is_active: true,
      created_at: FieldValue.serverTimestamp(),
    });

    if (shiftRoles.has(user.role)) {
      for (let day = 1; day <= 7; day++) {
        const shiftId = `${user.uid}-day-${day}`;
        await setDoc("staff_shifts", shiftId, {
          staff_uid: user.uid,
          staff_name: user.full_name,
          staff_role: user.role,
          day_of_week: day,
          start_time: "08:00",
          end_time: "20:00",
          is_active: true,
        });
      }
    }
  }
  console.log(`Seeded ${SEED_USERS.length} users and staff_shifts`);
}

async function main(): Promise<void> {
  console.log(
    `Starting seed (Firestore=${process.env.FIRESTORE_EMULATOR_HOST ?? "LIVE"}, Auth=${process.env.FIREBASE_AUTH_EMULATOR_HOST ?? "LIVE"})...`
  );
  await seedGlobalConfig();
  await seedUsersAndShifts();
  console.log("Seed completed successfully.");
  process.exit(0);
}

main().catch((err) => {
  console.error("Seed failed:", err);
  process.exit(1);
});
