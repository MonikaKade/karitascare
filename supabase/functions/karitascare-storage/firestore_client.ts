import type { BookingRecord, UserProfile } from "./storage_policy.ts";

const FIRESTORE_TIMEOUT_MS = 10_000;

interface FirestoreValue {
  stringValue?: string;
  booleanValue?: boolean;
  nullValue?: null;
  integerValue?: string;
  doubleValue?: number;
}

interface FirestoreDocument {
  name?: string;
  fields?: Record<string, FirestoreValue>;
}

export class FirestorePermissionError extends Error {
  constructor() {
    super("Firestore access denied");
    this.name = "FirestorePermissionError";
  }
}

export class FirestoreUnavailableError extends Error {
  constructor() {
    super("Firestore service is temporarily unavailable");
    this.name = "FirestoreUnavailableError";
  }
}

export interface FirestoreClient {
  getUserProfile(uid: string, idToken: string): Promise<UserProfile | null>;
  getBooking(bookingId: string, idToken: string): Promise<BookingRecord | null>;
}

function readString(
  fields: Record<string, FirestoreValue>,
  key: string,
): string | null {
  const value = fields[key]?.stringValue;
  return typeof value === "string" ? value : null;
}

function readBoolean(
  fields: Record<string, FirestoreValue>,
  key: string,
): boolean | null {
  const value = fields[key]?.booleanValue;
  return typeof value === "boolean" ? value : null;
}

export function createFirestoreRestClient(config: {
  projectId: string;
  webApiKey?: string;
  fetchFn?: typeof fetch;
}): FirestoreClient {
  const fetchFn = config.fetchFn ?? fetch;

  async function getDocument(
    collection: string,
    documentId: string,
    idToken: string,
  ): Promise<FirestoreDocument | null> {
    const baseUrl =
      `https://firestore.googleapis.com/v1/projects/${
        encodeURIComponent(config.projectId)
      }` +
      `/databases/(default)/documents/${encodeURIComponent(collection)}` +
      `/${encodeURIComponent(documentId)}`;
    const url = config.webApiKey
      ? `${baseUrl}?key=${encodeURIComponent(config.webApiKey)}`
      : baseUrl;

    let response: Response;
    try {
      response = await fetchFn(url, {
        method: "GET",
        headers: {
          Authorization: `Bearer ${idToken}`,
          Accept: "application/json",
        },
        signal: AbortSignal.timeout(FIRESTORE_TIMEOUT_MS),
      });
    } catch {
      throw new FirestoreUnavailableError();
    }

    if (response.status === 404) {
      return null;
    }

    if (response.status === 403 || response.status === 401) {
      throw new FirestorePermissionError();
    }

    if (!response.ok) {
      throw new FirestoreUnavailableError();
    }

    let parsed: unknown;
    try {
      parsed = await response.json();
    } catch {
      throw new FirestoreUnavailableError();
    }

    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      throw new FirestoreUnavailableError();
    }

    const doc = parsed as Record<string, unknown>;
    if (
      doc.fields !== undefined &&
      (!doc.fields ||
        typeof doc.fields !== "object" ||
        Array.isArray(doc.fields))
    ) {
      throw new FirestoreUnavailableError();
    }

    return doc as FirestoreDocument;
  }

  return {
    async getUserProfile(
      uid: string,
      idToken: string,
    ): Promise<UserProfile | null> {
      const doc = await getDocument("users", uid, idToken);
      if (!doc?.fields) {
        return null;
      }

      const role = readString(doc.fields, "role");
      const isActive = readBoolean(doc.fields, "is_active");
      if (!role || isActive === null) {
        return null;
      }

      return {
        uid,
        role,
        is_active: isActive,
      };
    },

    async getBooking(
      bookingId: string,
      idToken: string,
    ): Promise<BookingRecord | null> {
      const doc = await getDocument("bookings", bookingId, idToken);
      if (!doc?.fields) {
        return null;
      }

      const patientUid = readString(doc.fields, "patient_uid");
      const categoryId = readString(doc.fields, "category_id");
      if (!patientUid || !categoryId) {
        return null;
      }

      return {
        id: bookingId,
        patient_uid: patientUid,
        category_id: categoryId,
        assigned_staff_uid: readString(doc.fields, "assigned_staff_uid"),
        courier_uid: readString(doc.fields, "courier_uid"),
      };
    },
  };
}
