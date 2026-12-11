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

interface SeedCategory {
  category_id: string;
  name: string;
  slug: string;
  required_staff_role: string;
  icon_url: string;
  is_active: boolean;
}

const SEED_CATEGORIES: SeedCategory[] = [
  {
    category_id: "keperawatan",
    name: "Home Care Keperawatan",
    slug: "keperawatan",
    required_staff_role: "nurse",
    icon_url: "",
    is_active: true,
  },
  {
    category_id: "fisioterapi",
    name: "Home Fisioterapi",
    slug: "fisioterapi",
    required_staff_role: "physiotherapist",
    icon_url: "",
    is_active: true,
  },
  {
    category_id: "farmasi",
    name: "Home Farmasi",
    slug: "farmasi",
    required_staff_role: "pharmacist",
    icon_url: "",
    is_active: true,
  },
  {
    category_id: "lab",
    name: "Home Lab",
    slug: "lab",
    required_staff_role: "lab_analyst",
    icon_url: "",
    is_active: true,
  },
];

interface SeedPackage {
  package_id: string;
  category_id: string;
  category_name: string;
  simrs_service_code: string;
  name: string;
  description: string;
  base_price: number;
  requires_prescription: boolean;
  is_active: boolean;
}

const SEED_PACKAGES: SeedPackage[] = [
  {
    package_id: "pkg-kep-01",
    category_id: "keperawatan",
    category_name: "Home Care Keperawatan",
    simrs_service_code: "SIMRS-KEP-001",
    name: "Perawatan Luka",
    description: "Kunjungan perawatan luka dan ganti balutan steril oleh perawat.",
    base_price: 100000,
    requires_prescription: false,
    is_active: true,
  },
  {
    package_id: "pkg-kep-02",
    category_id: "keperawatan",
    category_name: "Home Care Keperawatan",
    simrs_service_code: "SIMRS-KEP-002",
    name: "Pasang/Lepas NGT & Kateter",
    description: "Kunjungan pemasangan atau pelepasan NGT dan kateter sesuai instruksi dokter.",
    base_price: 120000,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-kep-03",
    category_id: "keperawatan",
    category_name: "Home Care Keperawatan",
    simrs_service_code: "SIMRS-KEP-003",
    name: "Pemberian Obat Injeksi IM/IV",
    description: "Pemberian obat injeksi intramuskular atau intravena oleh perawat sesuai resep dokter.",
    base_price: 80000,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-kep-04",
    category_id: "keperawatan",
    category_name: "Home Care Keperawatan",
    simrs_service_code: "SIMRS-KEP-004",
    name: "Pemberian Cairan Infus & Vitamin",
    description: "Kunjungan pemasangan dan pemantauan cairan infus atau vitamin sesuai resep dokter.",
    base_price: 150000,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-kep-05",
    category_id: "keperawatan",
    category_name: "Home Care Keperawatan",
    simrs_service_code: "SIMRS-KEP-005",
    name: "Pendampingan Ibu Pasca Melahirkan",
    description: "Pendampingan perawatan dan pemantauan kondisi ibu pasca persalinan di rumah.",
    base_price: 100000,
    requires_prescription: false,
    is_active: true,
  },
  {
    package_id: "pkg-kep-06",
    category_id: "keperawatan",
    category_name: "Home Care Keperawatan",
    simrs_service_code: "SIMRS-KEP-006",
    name: "Perawatan Bayi Baru Lahir",
    description: "Pendampingan perawatan tali pusat, memandikan, dan pemantauan bayi baru lahir.",
    base_price: 100000,
    requires_prescription: false,
    is_active: true,
  },
  {
    package_id: "pkg-kep-07",
    category_id: "keperawatan",
    category_name: "Home Care Keperawatan",
    simrs_service_code: "SIMRS-KEP-007",
    name: "Layanan Perawatan Jenazah",
    description: "Layanan perawatan dan pemulasaraan jenazah di rumah oleh tim keperawatan RS.",
    base_price: 150000,
    requires_prescription: false,
    is_active: true,
  },
  {
    package_id: "pkg-fis-01",
    category_id: "fisioterapi",
    category_name: "Home Fisioterapi",
    simrs_service_code: "SIMRS-FIS-001",
    name: "Rehabilitasi Pasca Stroke",
    description: "Kunjungan evaluasi dan latihan rehabilitasi motorik pasca stroke di rumah.",
    base_price: 130000,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-fis-02",
    category_id: "fisioterapi",
    category_name: "Home Fisioterapi",
    simrs_service_code: "SIMRS-FIS-002",
    name: "Fisioterapi Pasca Operasi",
    description: "Program pemulihan mobilitas dan kekuatan otot pasca tindakan operasi.",
    base_price: 130000,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-fis-03",
    category_id: "fisioterapi",
    category_name: "Home Fisioterapi",
    simrs_service_code: "SIMRS-FIS-003",
    name: "Cedera Otot & Sendi",
    description: "Penanganan fisioterapi untuk nyeri otot, keseleo, dan gangguan sendi.",
    base_price: 130000,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-fis-04",
    category_id: "fisioterapi",
    category_name: "Home Fisioterapi",
    simrs_service_code: "SIMRS-FIS-004",
    name: "Fisioterapi Lansia",
    description: "Latihan keseimbangan, mobilitas, dan kebugaran fungsional untuk pasien lansia.",
    base_price: 130000,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-fis-05",
    category_id: "fisioterapi",
    category_name: "Home Fisioterapi",
    simrs_service_code: "SIMRS-FIS-005",
    name: "Fisioterapi Anak",
    description: "Terapi fisik dan stimulasi motorik anak di rumah sesuai rujukan dokter.",
    base_price: 130000,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-far-otc",
    category_id: "farmasi",
    category_name: "Home Farmasi",
    simrs_service_code: "SIMRS-FAR-001",
    name: "Pembelian Obat & Alkes OTC",
    description: "Permintaan obat bebas dan alat kesehatan tanpa resep untuk ditinjau petugas farmasi.",
    base_price: 0,
    requires_prescription: false,
    is_active: true,
  },
  {
    package_id: "pkg-far-prb",
    category_id: "farmasi",
    category_name: "Home Farmasi",
    simrs_service_code: "SIMRS-FAR-002",
    name: "Pengiriman Obat Pasien PRB & Kronis",
    description: "Layanan pengantaran obat rutin pasien PRB dan penyakit kronis setelah verifikasi resep.",
    base_price: 0,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-far-umum",
    category_id: "farmasi",
    category_name: "Home Farmasi",
    simrs_service_code: "SIMRS-FAR-003",
    name: "Pengiriman Obat Pasien Umum/Asuransi/Perusahaan",
    description: "Pengantaran obat resep untuk pasien umum, asuransi, atau jaminan perusahaan.",
    base_price: 0,
    requires_prescription: true,
    is_active: true,
  },
  {
    package_id: "pkg-lab-01",
    category_id: "lab",
    category_name: "Home Lab",
    simrs_service_code: "SIMRS-LAB-001",
    name: "Pengambilan Sampel di Rumah",
    description: "Pengambilan sampel darah/urine di rumah pasien oleh analis laboratorium RS.",
    base_price: 100000,
    requires_prescription: true,
    is_active: true,
  },
];

async function seedServiceCategories(): Promise<void> {
  for (const cat of SEED_CATEGORIES) {
    await setDoc("service_categories", cat.category_id, {
      category_id: cat.category_id,
      name: cat.name,
      slug: cat.slug,
      required_staff_role: cat.required_staff_role,
      icon_url: cat.icon_url,
      is_active: cat.is_active,
    });
  }
  console.log(`Seeded ${SEED_CATEGORIES.length} service_categories`);
}

async function seedServicePackages(): Promise<void> {
  for (const pkg of SEED_PACKAGES) {
    await setDoc("service_packages", pkg.package_id, {
      package_id: pkg.package_id,
      category_id: pkg.category_id,
      category_name: pkg.category_name,
      simrs_service_code: pkg.simrs_service_code,
      name: pkg.name,
      description: pkg.description,
      base_price: pkg.base_price,
      requires_prescription: pkg.requires_prescription,
      is_active: pkg.is_active,
    });
  }
  console.log(`Seeded ${SEED_PACKAGES.length} service_packages`);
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
  await seedServiceCategories();
  await seedServicePackages();
  await seedUsersAndShifts();
  console.log("Seed completed successfully.");
  process.exit(0);
}

main().catch((err) => {
  console.error("Seed failed:", err);
  process.exit(1);
});
