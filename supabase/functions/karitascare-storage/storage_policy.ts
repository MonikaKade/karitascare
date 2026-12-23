export const MAX_FILE_SIZE_BYTES = 10 * 1024 * 1024;
export const DEFAULT_SIGNED_URL_EXPIRES_IN = 60;
export const MIN_SIGNED_URL_EXPIRES_IN = 30;
export const MAX_SIGNED_URL_EXPIRES_IN = 600;

export type StorageFolder =
  | "prescriptions"
  | "payment_proofs"
  | "lab_results"
  | "clinical_attachments"
  | "system_assets";

export type StorageAction = "upload" | "download";

export type UserRole =
  | "patient"
  | "admin"
  | "nurse"
  | "physiotherapist"
  | "lab_analyst"
  | "pharmacist"
  | "courier";

export interface UserProfile {
  uid: string;
  role: string;
  is_active: boolean;
}

export interface BookingRecord {
  id: string;
  patient_uid: string;
  category_id: string;
  assigned_staff_uid?: string | null;
  courier_uid?: string | null;
}

export type ParsedStorageTarget =
  | {
    folder:
      | "prescriptions"
      | "payment_proofs"
      | "lab_results"
      | "clinical_attachments";
    patientUid: string;
    bookingId: string;
    fileName: string;
    normalizedPath: string;
    requiresBooking: true;
  }
  | {
    folder: "system_assets";
    fileName: string;
    normalizedPath: string;
    requiresBooking: false;
  };

const SAFE_ID_REGEX = /^[A-Za-z0-9_-]{1,128}$/;
const SAFE_FILENAME_REGEX = /^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$/;

const MIME_TO_EXTENSIONS: Record<string, readonly string[]> = {
  "image/jpeg": ["jpg", "jpeg"],
  "image/png": ["png"],
  "application/pdf": ["pdf"],
};

const FOLDER_ALLOWED_MIME_TYPES: Record<StorageFolder, readonly string[]> = {
  prescriptions: ["image/jpeg", "image/png", "application/pdf"],
  payment_proofs: ["image/jpeg", "image/png", "application/pdf"],
  lab_results: ["image/jpeg", "image/png", "application/pdf"],
  clinical_attachments: ["image/jpeg", "image/png"],
  system_assets: ["image/jpeg", "image/png", "application/pdf"],
};

function hasControlChars(value: string): boolean {
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code < 0x20 || code === 0x7f) {
      return true;
    }
  }
  return false;
}

function isSafeFileName(fileName: string): boolean {
  if (!SAFE_FILENAME_REGEX.test(fileName)) {
    return false;
  }
  if (fileName.includes("..") || fileName.endsWith(".")) {
    return false;
  }
  const dotIndex = fileName.lastIndexOf(".");
  if (dotIndex <= 0 || dotIndex === fileName.length - 1) {
    return false;
  }
  return true;
}

export function getFileExtension(fileName: string): string | null {
  const dotIndex = fileName.lastIndexOf(".");
  if (dotIndex <= 0 || dotIndex === fileName.length - 1) {
    return null;
  }
  return fileName.slice(dotIndex + 1).toLowerCase();
}

export function normalizeMimeType(rawContentType: string): string {
  return rawContentType.split(";")[0]?.trim().toLowerCase() ?? "";
}

export function parseStoragePath(
  rawPath: string,
):
  | { ok: true; target: ParsedStorageTarget }
  | { ok: false; error: string } {
  if (typeof rawPath !== "string" || rawPath.length === 0) {
    return { ok: false, error: "File path is required" };
  }

  if (
    rawPath.length > 512 ||
    rawPath !== rawPath.trim() ||
    rawPath.startsWith("/") ||
    rawPath.endsWith("/") ||
    rawPath.includes("\\") ||
    rawPath.includes("%") ||
    rawPath.includes("?") ||
    rawPath.includes("#") ||
    hasControlChars(rawPath)
  ) {
    return { ok: false, error: "Invalid file path" };
  }

  const segments = rawPath.split("/");
  if (segments.some((s) => s.length === 0 || s === "." || s === "..")) {
    return { ok: false, error: "Invalid file path" };
  }

  const folder = segments[0];

  if (folder === "system_assets") {
    if (segments.length !== 2) {
      return { ok: false, error: "Invalid system asset path" };
    }
    const fileName = segments[1];
    if (!isSafeFileName(fileName)) {
      return { ok: false, error: "Invalid file name" };
    }
    return {
      ok: true,
      target: {
        folder: "system_assets",
        fileName,
        normalizedPath: `system_assets/${fileName}`,
        requiresBooking: false,
      },
    };
  }

  if (
    folder === "prescriptions" ||
    folder === "payment_proofs" ||
    folder === "lab_results" ||
    folder === "clinical_attachments"
  ) {
    if (segments.length !== 4) {
      return { ok: false, error: "Invalid booking attachment path" };
    }
    const [, patientUid, bookingId, fileName] = segments;
    if (!SAFE_ID_REGEX.test(patientUid) || !SAFE_ID_REGEX.test(bookingId)) {
      return { ok: false, error: "Invalid path identifier" };
    }
    if (!isSafeFileName(fileName)) {
      return { ok: false, error: "Invalid file name" };
    }
    return {
      ok: true,
      target: {
        folder,
        patientUid,
        bookingId,
        fileName,
        normalizedPath: `${folder}/${patientUid}/${bookingId}/${fileName}`,
        requiresBooking: true,
      },
    };
  }

  return { ok: false, error: "Unsupported storage folder" };
}

function matchesMagicBytes(mimeType: string, bytes: Uint8Array): boolean {
  if (mimeType === "image/jpeg") {
    return (
      bytes.length >= 3 &&
      bytes[0] === 0xff &&
      bytes[1] === 0xd8 &&
      bytes[2] === 0xff
    );
  }
  if (mimeType === "image/png") {
    return (
      bytes.length >= 8 &&
      bytes[0] === 0x89 &&
      bytes[1] === 0x50 &&
      bytes[2] === 0x4e &&
      bytes[3] === 0x47 &&
      bytes[4] === 0x0d &&
      bytes[5] === 0x0a &&
      bytes[6] === 0x1a &&
      bytes[7] === 0x0a
    );
  }
  if (mimeType === "application/pdf") {
    return (
      bytes.length >= 5 &&
      bytes[0] === 0x25 && // %
      bytes[1] === 0x50 && // P
      bytes[2] === 0x44 && // D
      bytes[3] === 0x46 && // F
      bytes[4] === 0x2d // -
    );
  }
  return false;
}

export function validateUploadFile(params: {
  folder: StorageFolder;
  fileName: string;
  contentType: string;
  size: number;
  bytes?: Uint8Array;
}):
  | { ok: true; mimeType: string }
  | { ok: false; status: number; error: string } {
  const { folder, fileName, contentType, size, bytes } = params;

  if (!Number.isFinite(size) || size <= 0) {
    return { ok: false, status: 400, error: "File must not be empty" };
  }

  if (size > MAX_FILE_SIZE_BYTES) {
    return { ok: false, status: 413, error: "File exceeds 10 MB limit" };
  }

  const mimeType = normalizeMimeType(contentType);
  const allowedMimes = FOLDER_ALLOWED_MIME_TYPES[folder];
  if (!allowedMimes.includes(mimeType)) {
    return {
      ok: false,
      status: 415,
      error: "File type is not allowed for this folder",
    };
  }

  const ext = getFileExtension(fileName);
  const allowedExtensions = MIME_TO_EXTENSIONS[mimeType];
  if (!ext || !allowedExtensions || !allowedExtensions.includes(ext)) {
    return {
      ok: false,
      status: 415,
      error: "File extension does not match MIME type",
    };
  }

  if (bytes && !matchesMagicBytes(mimeType, bytes)) {
    return {
      ok: false,
      status: 415,
      error: "File content does not match declared MIME type",
    };
  }

  return { ok: true, mimeType };
}

function isAssignedNurse(user: UserProfile, booking: BookingRecord): boolean {
  return (
    user.role === "nurse" &&
    booking.category_id === "keperawatan" &&
    booking.assigned_staff_uid === user.uid
  );
}

function isAssignedPhysiotherapist(
  user: UserProfile,
  booking: BookingRecord,
): boolean {
  return (
    user.role === "physiotherapist" &&
    booking.category_id === "fisioterapi" &&
    booking.assigned_staff_uid === user.uid
  );
}

function isAssignedLabAnalyst(
  user: UserProfile,
  booking: BookingRecord,
): boolean {
  return (
    user.role === "lab_analyst" &&
    booking.category_id === "lab" &&
    booking.assigned_staff_uid === user.uid
  );
}

function isAssignedCourier(
  user: UserProfile,
  booking: BookingRecord,
): boolean {
  return (
    user.role === "courier" &&
    booking.category_id === "farmasi" &&
    booking.courier_uid === user.uid
  );
}

function isAssignedPharmacist(
  user: UserProfile,
  booking: BookingRecord,
): boolean {
  return user.role === "pharmacist" && booking.category_id === "farmasi";
}

export function authorizeStorageAction(params: {
  action: StorageAction;
  target: ParsedStorageTarget;
  user: UserProfile | null;
  booking: BookingRecord | null;
}): { ok: true } | { ok: false; status: 403 | 404; error: string } {
  const { action, target, user, booking } = params;

  if (!user || user.is_active !== true) {
    return { ok: false, status: 403, error: "User account is not active" };
  }

  const isAdmin = user.role === "admin";

  if (!target.requiresBooking) {
    // system_assets
    if (action === "upload") {
      if (!isAdmin) {
        return {
          ok: false,
          status: 403,
          error: "Only admins can upload system assets",
        };
      }
      return { ok: true };
    }
    return { ok: true };
  }

  if (!booking) {
    return { ok: false, status: 404, error: "Booking not found" };
  }

  if (booking.patient_uid !== target.patientUid) {
    return { ok: false, status: 403, error: "Forbidden" };
  }

  const isPatientOwner = user.uid === target.patientUid;

  switch (target.folder) {
    case "prescriptions": {
      if (action === "upload") {
        if (!isPatientOwner) {
          return { ok: false, status: 403, error: "Forbidden" };
        }
        return { ok: true };
      }
      if (
        isPatientOwner ||
        isAdmin ||
        isAssignedNurse(user, booking) ||
        isAssignedPhysiotherapist(user, booking) ||
        isAssignedLabAnalyst(user, booking) ||
        isAssignedPharmacist(user, booking) ||
        isAssignedCourier(user, booking)
      ) {
        return { ok: true };
      }
      return { ok: false, status: 403, error: "Forbidden" };
    }

    case "payment_proofs": {
      if (action === "upload") {
        if (!isPatientOwner) {
          return { ok: false, status: 403, error: "Forbidden" };
        }
        return { ok: true };
      }
      if (isPatientOwner || isAdmin) {
        return { ok: true };
      }
      return { ok: false, status: 403, error: "Forbidden" };
    }

    case "lab_results": {
      if (action === "upload") {
        if (isAdmin || isAssignedLabAnalyst(user, booking)) {
          return { ok: true };
        }
        return { ok: false, status: 403, error: "Forbidden" };
      }
      if (isPatientOwner || isAdmin || isAssignedLabAnalyst(user, booking)) {
        return { ok: true };
      }
      return { ok: false, status: 403, error: "Forbidden" };
    }

    case "clinical_attachments": {
      if (action === "upload") {
        if (
          isAdmin ||
          isAssignedNurse(user, booking) ||
          isAssignedPhysiotherapist(user, booking)
        ) {
          return { ok: true };
        }
        return { ok: false, status: 403, error: "Forbidden" };
      }
      if (
        isPatientOwner ||
        isAdmin ||
        isAssignedNurse(user, booking) ||
        isAssignedPhysiotherapist(user, booking)
      ) {
        return { ok: true };
      }
      return { ok: false, status: 403, error: "Forbidden" };
    }
  }
}

export function clampSignedUrlExpiresIn(raw?: number): number {
  if (typeof raw !== "number" || !Number.isFinite(raw)) {
    return DEFAULT_SIGNED_URL_EXPIRES_IN;
  }
  const rounded = Math.floor(raw);
  return Math.min(
    MAX_SIGNED_URL_EXPIRES_IN,
    Math.max(MIN_SIGNED_URL_EXPIRES_IN, rounded),
  );
}
