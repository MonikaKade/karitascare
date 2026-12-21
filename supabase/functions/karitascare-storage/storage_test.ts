import { ConfigurationError, loadConfig } from "./config.ts";
import { createStorageHandler } from "./handler.ts";
import {
  type BookingRecord,
  MAX_FILE_SIZE_BYTES,
  parseStoragePath,
  type UserProfile,
} from "./storage_policy.ts";
import {
  createFirestoreRestClient,
  FirestorePermissionError,
  FirestoreUnavailableError,
} from "./firestore_client.ts";
import {
  createSupabaseStorageBackend,
  StorageBackendError,
  StorageObjectAlreadyExistsError,
} from "./supabase_storage.ts";
import type { FirebaseTokenPayload } from "./firebase_auth.ts";

const JPEG_BYTES = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x00, 0x10]);
const PNG_BYTES = new Uint8Array([
  0x89,
  0x50,
  0x4e,
  0x47,
  0x0d,
  0x0a,
  0x1a,
  0x0a,
  0x00,
]);
const PDF_BYTES = new Uint8Array([0x25, 0x50, 0x44, 0x46, 0x2d, 0x31, 0x2e]);

function assertEquals<T>(actual: T, expected: T, message?: string): void {
  if (actual !== expected) {
    throw new Error(
      `${message ?? "Assertion failed"}: expected ${String(expected)}, got ${
        String(actual)
      }`,
    );
  }
}

function assert(condition: unknown, message: string): void {
  if (!condition) {
    throw new Error(`Assertion failed: ${message}`);
  }
}

const USERS: Record<string, UserProfile> = {
  patientA: { uid: "patientA", role: "patient", is_active: true },
  patientB: { uid: "patientB", role: "patient", is_active: true },
  inactiveUser: { uid: "inactiveUser", role: "patient", is_active: false },
  admin1: { uid: "admin1", role: "admin", is_active: true },
  nurseAssigned: { uid: "nurseAssigned", role: "nurse", is_active: true },
  nurseOther: { uid: "nurseOther", role: "nurse", is_active: true },
  physioAssigned: {
    uid: "physioAssigned",
    role: "physiotherapist",
    is_active: true,
  },
  labAssigned: { uid: "labAssigned", role: "lab_analyst", is_active: true },
  labOther: { uid: "labOther", role: "lab_analyst", is_active: true },
  pharmacist1: { uid: "pharmacist1", role: "pharmacist", is_active: true },
  courierAssigned: {
    uid: "courierAssigned",
    role: "courier",
    is_active: true,
  },
  courierOther: { uid: "courierOther", role: "courier", is_active: true },
};

const BOOKINGS: Record<string, BookingRecord> = {
  bNurse: {
    id: "bNurse",
    patient_uid: "patientA",
    category_id: "keperawatan",
    assigned_staff_uid: "nurseAssigned",
  },
  bPhysio: {
    id: "bPhysio",
    patient_uid: "patientA",
    category_id: "fisioterapi",
    assigned_staff_uid: "physioAssigned",
  },
  bLab: {
    id: "bLab",
    patient_uid: "patientA",
    category_id: "lab",
    assigned_staff_uid: "labAssigned",
  },
  bFarmasi: {
    id: "bFarmasi",
    patient_uid: "patientA",
    category_id: "farmasi",
    courier_uid: "courierAssigned",
  },
};

function createTestEnv() {
  const uploaded: string[] = [];
  const signedRequests: string[] = [];

  const handler = createStorageHandler({
    allowedOrigins: ["https://app.karitascare.local"],
    defaultSignedUrlExpiresIn: 60,
    verifyToken: (token: string): Promise<FirebaseTokenPayload> => {
      if (token.startsWith("valid:")) {
        const uid = token.slice("valid:".length);
        const now = Math.floor(Date.now() / 1000);
        return Promise.resolve({
          sub: uid,
          user_id: uid,
          auth_time: now,
          iat: now,
          exp: now + 3600,
        });
      }
      return Promise.reject(new Error("Invalid token"));
    },
    firestore: {
      getUserProfile: (uid) => Promise.resolve(USERS[uid] ?? null),
      getBooking: (bookingId) => Promise.resolve(BOOKINGS[bookingId] ?? null),
    },
    storage: {
      uploadObject: ({ path }) => {
        uploaded.push(path);
        return Promise.resolve();
      },
      createSignedUrl: ({ path, expiresIn }) => {
        signedRequests.push(path);
        return Promise.resolve(
          `https://example.supabase.co/storage/v1/object/sign/private/${path}?token=test&exp=${expiresIn}`,
        );
      },
    },
  });

  return { handler, uploaded, signedRequests };
}

function makeUploadRequest(params: {
  token?: string;
  path: string;
  fileName: string;
  contentType: string;
  bytes: Uint8Array;
  origin?: string;
}): Request {
  const form = new FormData();
  form.set("path", params.path);
  form.set(
    "file",
    new File([new Uint8Array(params.bytes)], params.fileName, {
      type: params.contentType,
    }),
  );
  const headers = new Headers();
  if (params.token) {
    headers.set("Authorization", `Bearer ${params.token}`);
  }
  if (params.origin) {
    headers.set("Origin", params.origin);
  }
  return new Request("https://fn.local/karitascare-storage", {
    method: "POST",
    headers,
    body: form,
  });
}

function makeDownloadRequest(params: {
  token?: string;
  path: string;
  origin?: string;
  expiresIn?: number;
}): Request {
  const headers = new Headers({ "Content-Type": "application/json" });
  if (params.token) {
    headers.set("Authorization", `Bearer ${params.token}`);
  }
  if (params.origin) {
    headers.set("Origin", params.origin);
  }
  return new Request("https://fn.local/karitascare-storage", {
    method: "POST",
    headers,
    body: JSON.stringify({
      action: "signed_url",
      path: params.path,
      expiresIn: params.expiresIn,
    }),
  });
}

Deno.test("rejects missing token with 401", async () => {
  const { handler, signedRequests } = createTestEnv();
  const res = await handler(
    makeDownloadRequest({ path: "prescriptions/patientA/bNurse/resep.pdf" }),
  );
  assertEquals(res.status, 401);
  assertEquals(signedRequests.length, 0);
});

Deno.test("rejects HTTP methods other than POST with 405", async () => {
  const { handler, uploaded, signedRequests } = createTestEnv();
  const response = await handler(
    new Request("https://fn.local/karitascare-storage", { method: "GET" }),
  );
  assertEquals(response.status, 405);
  assertEquals(uploaded.length, 0);
  assertEquals(signedRequests.length, 0);
});

Deno.test("rejects invalid token with 401", async () => {
  const { handler, signedRequests } = createTestEnv();
  const res = await handler(
    makeDownloadRequest({
      token: "invalid-token",
      path: "prescriptions/patientA/bNurse/resep.pdf",
    }),
  );
  assertEquals(res.status, 401);
  assertEquals(signedRequests.length, 0);
});

Deno.test("rejects inactive user with 403", async () => {
  const { handler, uploaded, signedRequests } = createTestEnv();
  const upRes = await handler(
    makeUploadRequest({
      token: "valid:inactiveUser",
      path: "prescriptions/inactiveUser/bNurse/resep.pdf",
      fileName: "resep.pdf",
      contentType: "application/pdf",
      bytes: PDF_BYTES,
    }),
  );
  assertEquals(upRes.status, 403);
  assertEquals(uploaded.length, 0);

  const downRes = await handler(
    makeDownloadRequest({
      token: "valid:inactiveUser",
      path: "system_assets/qris.png",
    }),
  );
  assertEquals(downRes.status, 403);
  assertEquals(signedRequests.length, 0);
});

Deno.test("denies patient accessing another patient's booking", async () => {
  const { handler, uploaded, signedRequests } = createTestEnv();
  const upRes = await handler(
    makeUploadRequest({
      token: "valid:patientB",
      path: "prescriptions/patientA/bNurse/resep.jpg",
      fileName: "resep.jpg",
      contentType: "image/jpeg",
      bytes: JPEG_BYTES,
    }),
  );
  assertEquals(upRes.status, 403);
  assertEquals(uploaded.length, 0);

  const downRes = await handler(
    makeDownloadRequest({
      token: "valid:patientB",
      path: "payment_proofs/patientA/bNurse/bukti.png",
    }),
  );
  assertEquals(downRes.status, 403);
  assertEquals(signedRequests.length, 0);
});

Deno.test("denies cross-user booking download", async () => {
  const { handler, signedRequests } = createTestEnv();
  const response = await handler(
    makeDownloadRequest({
      token: "valid:patientB",
      path: "prescriptions/patientA/bNurse/resep.pdf",
    }),
  );
  assertEquals(response.status, 403);
  assertEquals(signedRequests.length, 0);
});

Deno.test("denies unassigned staff accessing booking files", async () => {
  const { handler, uploaded, signedRequests } = createTestEnv();

  const nurseRes = await handler(
    makeDownloadRequest({
      token: "valid:nurseOther",
      path: "prescriptions/patientA/bNurse/resep.pdf",
    }),
  );
  assertEquals(nurseRes.status, 403);

  const labUpRes = await handler(
    makeUploadRequest({
      token: "valid:labOther",
      path: "lab_results/patientA/bLab/hasil.pdf",
      fileName: "hasil.pdf",
      contentType: "application/pdf",
      bytes: PDF_BYTES,
    }),
  );
  assertEquals(labUpRes.status, 403);

  const courierRes = await handler(
    makeDownloadRequest({
      token: "valid:courierOther",
      path: "prescriptions/patientA/bFarmasi/resep.pdf",
    }),
  );
  assertEquals(courierRes.status, 403);

  assertEquals(uploaded.length, 0);
  assertEquals(signedRequests.length, 0);
});

Deno.test("denies wrong role uploading to restricted folders", async () => {
  const { handler, uploaded } = createTestEnv();

  const patientLab = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "lab_results/patientA/bLab/hasil.pdf",
      fileName: "hasil.pdf",
      contentType: "application/pdf",
      bytes: PDF_BYTES,
    }),
  );
  assertEquals(patientLab.status, 403);

  const nurseAsset = await handler(
    makeUploadRequest({
      token: "valid:nurseAssigned",
      path: "system_assets/qris.png",
      fileName: "qris.png",
      contentType: "image/png",
      bytes: PNG_BYTES,
    }),
  );
  assertEquals(nurseAsset.status, 403);

  const pharmacistProof = await handler(
    makeDownloadRequest({
      token: "valid:pharmacist1",
      path: "payment_proofs/patientA/bFarmasi/bukti.png",
    }),
  );
  assertEquals(pharmacistProof.status, 403);

  assertEquals(uploaded.length, 0);
});

Deno.test("rejects disallowed MIME type, extension mismatch, and spoofed bytes", async () => {
  const { handler, uploaded } = createTestEnv();

  // PDF not allowed in clinical_attachments
  const pdfClinical = await handler(
    makeUploadRequest({
      token: "valid:nurseAssigned",
      path: "clinical_attachments/patientA/bNurse/note.pdf",
      fileName: "note.pdf",
      contentType: "application/pdf",
      bytes: PDF_BYTES,
    }),
  );
  assertEquals(pdfClinical.status, 415);

  // Extension mismatch (.png with image/jpeg)
  const mismatch = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "prescriptions/patientA/bNurse/resep.png",
      fileName: "resep.png",
      contentType: "image/jpeg",
      bytes: JPEG_BYTES,
    }),
  );
  assertEquals(mismatch.status, 415);

  // Spoofed magic bytes (plain text claiming image/png)
  const spoofed = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "prescriptions/patientA/bNurse/resep.png",
      fileName: "resep.png",
      contentType: "image/png",
      bytes: new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8]),
    }),
  );
  assertEquals(spoofed.status, 415);

  assertEquals(uploaded.length, 0);
});

Deno.test("rejects empty file with 400 and >10MB file with 413", async () => {
  const { handler, uploaded } = createTestEnv();

  const emptyRes = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "prescriptions/patientA/bNurse/resep.jpg",
      fileName: "resep.jpg",
      contentType: "image/jpeg",
      bytes: new Uint8Array(0),
    }),
  );
  assertEquals(emptyRes.status, 400);

  const bigBytes = new Uint8Array(MAX_FILE_SIZE_BYTES + 1);
  bigBytes.set(JPEG_BYTES, 0);
  const bigRes = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "prescriptions/patientA/bNurse/resep.jpg",
      fileName: "resep.jpg",
      contentType: "image/jpeg",
      bytes: bigBytes,
    }),
  );
  assertEquals(bigRes.status, 413);
  assertEquals(uploaded.length, 0);
});

Deno.test("rejects path traversal and unsafe filenames", () => {
  const cases = [
    "prescriptions/patientA/../bNurse/resep.pdf",
    "prescriptions/patientA/bNurse/../../secret.pdf",
    "prescriptions/patientA/bNurse/resep%2e%2e.pdf",
    "/prescriptions/patientA/bNurse/resep.pdf",
    "prescriptions/patientA/bNurse/resep.pdf/",
    "prescriptions/patientA/bNurse/resep\\evil.pdf",
    "prescriptions/patientA/bNurse/resep..pdf",
    "unknown_folder/patientA/bNurse/resep.pdf",
    "system_assets/nested/file.png",
  ];
  for (const path of cases) {
    const result = parseStoragePath(path);
    assertEquals(result.ok, false, `Expected reject for ${path}`);
  }
});

Deno.test("allows authorized uploads and issues signed URL only after authz", async () => {
  const { handler, uploaded, signedRequests } = createTestEnv();

  const upRes = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "prescriptions/patientA/bNurse/resep.pdf",
      fileName: "resep.pdf",
      contentType: "application/pdf",
      bytes: PDF_BYTES,
    }),
  );
  assertEquals(upRes.status, 201);

  const labUp = await handler(
    makeUploadRequest({
      token: "valid:labAssigned",
      path: "lab_results/patientA/bLab/hasil.png",
      fileName: "hasil.png",
      contentType: "image/png",
      bytes: PNG_BYTES,
    }),
  );
  assertEquals(labUp.status, 201);

  const nurseClinicalUp = await handler(
    makeUploadRequest({
      token: "valid:nurseAssigned",
      path: "clinical_attachments/patientA/bNurse/luka.jpg",
      fileName: "luka.jpg",
      contentType: "image/jpeg",
      bytes: JPEG_BYTES,
    }),
  );
  assertEquals(nurseClinicalUp.status, 201);

  const adminAssetUp = await handler(
    makeUploadRequest({
      token: "valid:admin1",
      path: "system_assets/qris.png",
      fileName: "qris.png",
      contentType: "image/png",
      bytes: PNG_BYTES,
    }),
  );
  assertEquals(adminAssetUp.status, 201);

  // Authorized downloads
  const nurseDown = await handler(
    makeDownloadRequest({
      token: "valid:nurseAssigned",
      path: "prescriptions/patientA/bNurse/resep.pdf",
      expiresIn: 120,
    }),
  );
  assertEquals(nurseDown.status, 200);
  const body = (await nurseDown.json()) as {
    success: boolean;
    signedUrl: string;
    expiresIn: number;
  };
  assertEquals(body.success, true);
  assert(body.signedUrl.includes("/object/sign/"), "Must return signed URL");
  assertEquals(body.expiresIn, 120);

  const pharmacistDown = await handler(
    makeDownloadRequest({
      token: "valid:pharmacist1",
      path: "prescriptions/patientA/bFarmasi/resep.pdf",
    }),
  );
  assertEquals(pharmacistDown.status, 200);

  const courierDown = await handler(
    makeDownloadRequest({
      token: "valid:courierAssigned",
      path: "prescriptions/patientA/bFarmasi/resep.pdf",
    }),
  );
  assertEquals(courierDown.status, 200);

  assertEquals(uploaded.length, 4);
  assertEquals(signedRequests.length, 3);
});

Deno.test("handles CORS OPTIONS preflight strictly by allowed origins", async () => {
  const { handler } = createTestEnv();

  const allowedRes = await handler(
    new Request("https://fn.local/karitascare-storage", {
      method: "OPTIONS",
      headers: { Origin: "https://app.karitascare.local" },
    }),
  );
  assertEquals(allowedRes.status, 204);
  assertEquals(
    allowedRes.headers.get("Access-Control-Allow-Origin"),
    "https://app.karitascare.local",
  );

  const deniedRes = await handler(
    new Request("https://fn.local/karitascare-storage", {
      method: "OPTIONS",
      headers: { Origin: "https://evil.example" },
    }),
  );
  assertEquals(deniedRes.status, 403);
  assertEquals(deniedRes.headers.get("Access-Control-Allow-Origin"), null);
});

Deno.test("first upload succeeds and keeps x-upsert false", async () => {
  let capturedUpsertHeader: string | null = null;
  const backend = createSupabaseStorageBackend({
    supabaseUrl: "https://example.supabase.co",
    serviceKey: "service-role-test-key",
    bucket: "private",
    fetchFn: (_input, init) => {
      capturedUpsertHeader = new Headers(init?.headers).get("x-upsert");
      return Promise.resolve(new Response(null, { status: 201 }));
    },
  });

  await backend.uploadObject({
    path: "prescriptions/patientA/bNurse/resep.pdf",
    bytes: PDF_BYTES,
    contentType: "application/pdf",
  });
  assertEquals(capturedUpsertHeader, "false");
});

Deno.test("identical duplicate upload succeeds idempotently", async () => {
  const methods: string[] = [];
  const upsertHeaders: (string | null)[] = [];
  const backend = createSupabaseStorageBackend({
    supabaseUrl: "https://example.supabase.co",
    serviceKey: "service-role-test-key",
    bucket: "private",
    fetchFn: (input, init) => {
      const method = init?.method ?? "GET";
      methods.push(method);
      if (method === "POST") {
        upsertHeaders.push(new Headers(init?.headers).get("x-upsert"));
        return Promise.resolve(new Response(null, { status: 409 }));
      }
      const authHeaders = new Headers(init?.headers);
      assertEquals(
        authHeaders.get("Authorization"),
        "Bearer service-role-test-key",
      );
      assertEquals(authHeaders.get("apikey"), "service-role-test-key");
      assert(
        String(input).includes(
          "/storage/v1/object/authenticated/private/prescriptions/patientA/bNurse/resep.pdf",
        ),
        "Existing object must be read from the authenticated object endpoint",
      );
      return Promise.resolve(new Response(PDF_BYTES, { status: 200 }));
    },
  });

  await backend.uploadObject({
    path: "prescriptions/patientA/bNurse/resep.pdf",
    bytes: PDF_BYTES,
    contentType: "application/pdf",
  });

  const handler = createStorageHandler({
    allowedOrigins: ["https://app.karitascare.local"],
    defaultSignedUrlExpiresIn: 60,
    verifyToken: (token) => {
      const uid = token.slice("valid:".length);
      const now = Math.floor(Date.now() / 1000);
      return Promise.resolve({
        sub: uid,
        user_id: uid,
        auth_time: now,
        iat: now,
        exp: now + 3600,
      });
    },
    firestore: {
      getUserProfile: (uid) => Promise.resolve(USERS[uid] ?? null),
      getBooking: (bookingId) => Promise.resolve(BOOKINGS[bookingId] ?? null),
    },
    storage: backend,
  });
  const response = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "prescriptions/patientA/bNurse/resep.pdf",
      fileName: "resep.pdf",
      contentType: "application/pdf",
      bytes: PDF_BYTES,
    }),
  );
  const result = (await response.json()) as {
    success?: boolean;
    path?: string;
    size?: number;
  };
  assertEquals(response.status, 201);
  assertEquals(result.success, true);
  assertEquals(result.path, "prescriptions/patientA/bNurse/resep.pdf");
  assertEquals(result.size, PDF_BYTES.byteLength);

  assertEquals(methods.join(","), "POST,GET,POST,GET");
  assertEquals(upsertHeaders[0], "false");
  assertEquals(upsertHeaders[1], "false");
});

Deno.test("different duplicate bytes remain a 409 conflict", async () => {
  const backend = createSupabaseStorageBackend({
    supabaseUrl: "https://example.supabase.co",
    serviceKey: "service-role-test-key",
    bucket: "private",
    fetchFn: (_input, init) =>
      Promise.resolve(
        init?.method === "POST"
          ? new Response(null, { status: 409 })
          : new Response(new Uint8Array([0x25, 0x50, 0x44, 0x46, 0x2d, 0x32]), {
            status: 200,
          }),
      ),
  });

  let caught: unknown;
  try {
    await backend.uploadObject({
      path: "prescriptions/patientA/bNurse/resep.pdf",
      bytes: PDF_BYTES,
      contentType: "application/pdf",
    });
  } catch (error) {
    caught = error;
  }
  assert(
    caught instanceof StorageObjectAlreadyExistsError,
    "Different bytes must remain a duplicate conflict",
  );

  const handler = createStorageHandler({
    allowedOrigins: ["https://app.karitascare.local"],
    defaultSignedUrlExpiresIn: 60,
    verifyToken: (token) => {
      const uid = token.slice("valid:".length);
      const now = Math.floor(Date.now() / 1000);
      return Promise.resolve({
        sub: uid,
        user_id: uid,
        auth_time: now,
        iat: now,
        exp: now + 3600,
      });
    },
    firestore: {
      getUserProfile: (uid) => Promise.resolve(USERS[uid] ?? null),
      getBooking: (bookingId) => Promise.resolve(BOOKINGS[bookingId] ?? null),
    },
    storage: backend,
  });
  const response = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "prescriptions/patientA/bNurse/resep.pdf",
      fileName: "resep.pdf",
      contentType: "application/pdf",
      bytes: PDF_BYTES,
    }),
  );
  assertEquals(response.status, 409);
  assertEquals(
    (await response.json()).error,
    "File already exists",
  );
});

Deno.test("failure to read existing object returns generic 502 without leaks", async () => {
  const serviceKey = "mock-service-credential-never-return-this";
  const fileContents = new TextDecoder().decode(PDF_BYTES);
  const backend = createSupabaseStorageBackend({
    supabaseUrl: "https://example.supabase.co",
    serviceKey,
    bucket: "private",
    fetchFn: (_input, init) =>
      Promise.resolve(
        init?.method === "POST"
          ? new Response(null, { status: 409 })
          : new Response(`${serviceKey} ${fileContents}`, { status: 500 }),
      ),
  });
  const handler = createStorageHandler({
    allowedOrigins: ["https://app.karitascare.local"],
    defaultSignedUrlExpiresIn: 60,
    verifyToken: (token) => {
      const uid = token.slice("valid:".length);
      const now = Math.floor(Date.now() / 1000);
      return Promise.resolve({
        sub: uid,
        user_id: uid,
        auth_time: now,
        iat: now,
        exp: now + 3600,
      });
    },
    firestore: {
      getUserProfile: (uid) => Promise.resolve(USERS[uid] ?? null),
      getBooking: (bookingId) => Promise.resolve(BOOKINGS[bookingId] ?? null),
    },
    storage: backend,
  });

  const response = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "prescriptions/patientA/bNurse/resep.pdf",
      fileName: "resep.pdf",
      contentType: "application/pdf",
      bytes: PDF_BYTES,
    }),
  );
  const responseText = await response.text();
  assertEquals(response.status, 502);
  assertEquals(responseText, '{"error":"Storage service error"}');
  assert(!responseText.includes(serviceKey), "Credential must not be exposed");
  assert(!responseText.includes(fileContents), "File contents must not leak");
});

Deno.test("rejects oversized streaming upload without Content-Length and invalid Content-Length", async () => {
  const { handler, uploaded } = createTestEnv();

  // Invalid Content-Length header
  const invalidLenRes = await handler(
    new Request("https://fn.local/karitascare-storage", {
      method: "POST",
      headers: {
        Authorization: "Bearer valid:patientA",
        "Content-Type": "multipart/form-data; boundary=----test",
        "Content-Length": "abc",
      },
      body: "dummy",
    }),
  );
  assertEquals(invalidLenRes.status, 400);

  // Oversized streaming body WITHOUT Content-Length
  const chunkSize = 1024 * 1024;
  let emitted = 0;
  const maxToEmit = MAX_FILE_SIZE_BYTES + 2 * 1024 * 1024;
  const stream = new ReadableStream<Uint8Array>({
    pull(controller) {
      if (emitted >= maxToEmit) {
        controller.close();
        return;
      }
      controller.enqueue(new Uint8Array(chunkSize));
      emitted += chunkSize;
    },
  });

  const streamReq = new Request("https://fn.local/karitascare-storage", {
    method: "POST",
    headers: {
      Authorization: "Bearer valid:patientA",
      "Content-Type": "multipart/form-data; boundary=----test",
    },
    body: stream,
  });
  const streamRes = await handler(streamReq);
  assertEquals(streamRes.status, 413);
  assertEquals(uploaded.length, 0);
});

Deno.test("allows valid upload at exact 10 MB limit", async () => {
  const { handler, uploaded } = createTestEnv();
  const exactTenMb = new Uint8Array(MAX_FILE_SIZE_BYTES);
  exactTenMb.set(PDF_BYTES, 0);

  const res = await handler(
    makeUploadRequest({
      token: "valid:patientA",
      path: "prescriptions/patientA/bNurse/exact-10mb.pdf",
      fileName: "exact-10mb.pdf",
      contentType: "application/pdf",
      bytes: exactTenMb,
    }),
  );
  assertEquals(res.status, 201);
  assertEquals(uploaded.length, 1);
});

Deno.test("enforces JSON body size limit (413) and rejects invalid JSON (400)", async () => {
  const { handler, signedRequests } = createTestEnv();

  const oversizedJson = JSON.stringify({
    action: "signed_url",
    path: "prescriptions/patientA/bNurse/resep.pdf",
    padding: "a".repeat(20 * 1024),
  });
  const bigJsonRes = await handler(
    new Request("https://fn.local/karitascare-storage", {
      method: "POST",
      headers: {
        Authorization: "Bearer valid:patientA",
        "Content-Type": "application/json; charset=utf-8",
      },
      body: oversizedJson,
    }),
  );
  assertEquals(bigJsonRes.status, 413);

  const invalidJsonRes = await handler(
    new Request("https://fn.local/karitascare-storage", {
      method: "POST",
      headers: {
        Authorization: "Bearer valid:patientA",
        "Content-Type": "application/json",
      },
      body: "{not-json",
    }),
  );
  assertEquals(invalidJsonRes.status, 400);

  const validJsonRes = await handler(
    new Request("https://fn.local/karitascare-storage", {
      method: "POST",
      headers: {
        Authorization: "Bearer valid:patientA",
        "Content-Type": "application/json; charset=utf-8",
      },
      body: JSON.stringify({
        action: "signed_url",
        path: "prescriptions/patientA/bNurse/resep.pdf",
      }),
    }),
  );
  assertEquals(validJsonRes.status, 200);
  assertEquals(signedRequests.length, 1);
});

Deno.test("rejects unsupported Content-Type strictly with 415", async () => {
  const { handler } = createTestEnv();
  const res = await handler(
    new Request("https://fn.local/karitascare-storage", {
      method: "POST",
      headers: {
        Authorization: "Bearer valid:patientA",
        "Content-Type": "text/plain; note=application/json",
      },
      body: "{}",
    }),
  );
  assertEquals(res.status, 415);
});

Deno.test("rejects duplicate and extra multipart fields with 400", async () => {
  const { handler, uploaded } = createTestEnv();

  const dupForm = new FormData();
  dupForm.append("path", "prescriptions/patientA/bNurse/resep.pdf");
  dupForm.append("path", "prescriptions/patientA/bNurse/resep2.pdf");
  dupForm.append(
    "file",
    new File([new Uint8Array(PDF_BYTES)], "resep.pdf", {
      type: "application/pdf",
    }),
  );
  const dupRes = await handler(
    new Request("https://fn.local/karitascare-storage", {
      method: "POST",
      headers: { Authorization: "Bearer valid:patientA" },
      body: dupForm,
    }),
  );
  assertEquals(dupRes.status, 400);

  const extraForm = new FormData();
  extraForm.append("path", "prescriptions/patientA/bNurse/resep.pdf");
  extraForm.append(
    "file",
    new File([new Uint8Array(PDF_BYTES)], "resep.pdf", {
      type: "application/pdf",
    }),
  );
  extraForm.append("extra", "nope");
  const extraRes = await handler(
    new Request("https://fn.local/karitascare-storage", {
      method: "POST",
      headers: { Authorization: "Bearer valid:patientA" },
      body: extraForm,
    }),
  );
  assertEquals(extraRes.status, 400);
  assertEquals(uploaded.length, 0);
});

Deno.test("firestore_client validates JSON shape and preserves 404/403/timeout handling", async () => {
  const invalidShapeClient = createFirestoreRestClient({
    projectId: "karitascare",
    fetchFn: () =>
      Promise.resolve(
        new Response(JSON.stringify(["not-an-object"]), {
          status: 200,
          headers: { "Content-Type": "application/json" },
        }),
      ),
  });
  let invalidShapeErr: unknown = null;
  try {
    await invalidShapeClient.getUserProfile("u1", "tok");
  } catch (err) {
    invalidShapeErr = err;
  }
  assert(
    invalidShapeErr instanceof FirestoreUnavailableError,
    "Expected FirestoreUnavailableError for array JSON",
  );

  const invalidFieldsClient = createFirestoreRestClient({
    projectId: "karitascare",
    fetchFn: () =>
      Promise.resolve(
        new Response(JSON.stringify({ fields: "bad" }), {
          status: 200,
          headers: { "Content-Type": "application/json" },
        }),
      ),
  });
  let invalidFieldsErr: unknown = null;
  try {
    await invalidFieldsClient.getBooking("b1", "tok");
  } catch (err) {
    invalidFieldsErr = err;
  }
  assert(
    invalidFieldsErr instanceof FirestoreUnavailableError,
    "Expected FirestoreUnavailableError for invalid fields",
  );

  const notFoundClient = createFirestoreRestClient({
    projectId: "karitascare",
    fetchFn: () => Promise.resolve(new Response(null, { status: 404 })),
  });
  assertEquals(await notFoundClient.getUserProfile("missing", "tok"), null);

  const forbiddenClient = createFirestoreRestClient({
    projectId: "karitascare",
    fetchFn: () => Promise.resolve(new Response(null, { status: 403 })),
  });
  let forbiddenErr: unknown = null;
  try {
    await forbiddenClient.getUserProfile("u1", "tok");
  } catch (err) {
    forbiddenErr = err;
  }
  assert(
    forbiddenErr instanceof FirestorePermissionError,
    "Expected FirestorePermissionError for 403",
  );

  const timeoutClient = createFirestoreRestClient({
    projectId: "karitascare",
    fetchFn: () =>
      Promise.reject(new DOMException("Timed out", "TimeoutError")),
  });
  let timeoutErr: unknown = null;
  try {
    await timeoutClient.getUserProfile("u1", "tok");
  } catch (err) {
    timeoutErr = err;
  }
  assert(
    timeoutErr instanceof FirestoreUnavailableError,
    "Expected FirestoreUnavailableError for timeout",
  );
});

Deno.test("validates signed URL origin, scheme, and relative resolution", async () => {
  const makeBackend = (supabaseUrl: string, signedURL: string) =>
    createSupabaseStorageBackend({
      supabaseUrl,
      serviceKey: "service-role-test-key",
      bucket: "private",
      fetchFn: () =>
        Promise.resolve(
          new Response(JSON.stringify({ signedURL }), {
            status: 200,
            headers: { "Content-Type": "application/json" },
          }),
        ),
    });

  // Matching Supabase HTTPS origin
  const validAbs = await makeBackend(
    "https://proj.supabase.co",
    "https://proj.supabase.co/storage/v1/object/sign/private/a/b/c.pdf?token=ok",
  ).createSignedUrl({ path: "a/b/c.pdf", expiresIn: 60 });
  assertEquals(
    validAbs,
    "https://proj.supabase.co/storage/v1/object/sign/private/a/b/c.pdf?token=ok",
  );

  // Relative signed URL resolved against configured base URL
  const validRel = await makeBackend(
    "https://proj.supabase.co",
    "/object/sign/private/a/b/c.pdf?token=ok",
  ).createSignedUrl({ path: "a/b/c.pdf", expiresIn: 60 });
  assertEquals(
    validRel,
    "https://proj.supabase.co/storage/v1/object/sign/private/a/b/c.pdf?token=ok",
  );

  // External origin rejected
  let extErr: unknown = null;
  try {
    await makeBackend(
      "https://proj.supabase.co",
      "https://evil.example/storage/v1/object/sign/private/a/b/c.pdf?token=x",
    ).createSignedUrl({ path: "a/b/c.pdf", expiresIn: 60 });
  } catch (err) {
    extErr = err;
  }
  assert(
    extErr instanceof StorageBackendError,
    "Expected StorageBackendError for external origin",
  );
  assert(
    !(extErr as Error).message.includes("evil.example"),
    "Error message must not leak URL",
  );

  // HTTP in production rejected
  let httpProdErr: unknown = null;
  try {
    await makeBackend(
      "https://proj.supabase.co",
      "http://proj.supabase.co/storage/v1/object/sign/private/a/b/c.pdf?token=x",
    ).createSignedUrl({ path: "a/b/c.pdf", expiresIn: 60 });
  } catch (err) {
    httpProdErr = err;
  }
  assert(
    httpProdErr instanceof StorageBackendError,
    "Expected StorageBackendError for HTTP signed URL in production",
  );
});

Deno.test("loadConfig validates SUPABASE_URL without leaking secrets", () => {
  const makeEnv = (overrides: Record<string, string>) => ({
    get: (name: string) =>
      ({
        SUPABASE_URL: "https://proj.supabase.co",
        KARITAS_SUPABASE_SERVICE_ROLE_KEY: "super-secret-value",
        KARITAS_STORAGE_BUCKET: "private",
        ...overrides,
      })[name],
  });

  // Valid HTTPS URL
  const httpsCfg = loadConfig(makeEnv({}));
  assertEquals(httpsCfg.supabaseUrl, "https://proj.supabase.co");

  // Valid HTTP localhost URL
  const localCfg = loadConfig(
    makeEnv({ SUPABASE_URL: "http://127.0.0.1:54321" }),
  );
  assertEquals(localCfg.supabaseUrl, "http://127.0.0.1:54321");

  const invalidUrls = [
    "http://proj.supabase.co",
    "https://user:pass@proj.supabase.co",
    "https://proj.supabase.co?foo=bar",
    "https://proj.supabase.co#frag",
    "not-a-url",
  ];
  for (const url of invalidUrls) {
    let caught: unknown = null;
    try {
      loadConfig(makeEnv({ SUPABASE_URL: url }));
    } catch (err) {
      caught = err;
    }
    assert(
      caught instanceof ConfigurationError,
      `Expected ConfigurationError for ${url}`,
    );
    const msg = (caught as Error).message;
    assert(!msg.includes(url), "Error message must not leak URL");
    assert(
      !msg.includes("super-secret-value"),
      "Error message must not leak secret",
    );
  }
});
