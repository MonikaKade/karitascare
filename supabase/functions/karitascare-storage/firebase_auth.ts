import { importX509, type JWTPayload, jwtVerify } from "jose";

const DEFAULT_FIREBASE_PROJECT_ID = "karitascare";

const FIREBASE_CERT_URL =
  "https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com";

const CLOCK_TOLERANCE_SECONDS = 5;
const CERT_FETCH_TIMEOUT_MS = 10_000;

export interface FirebaseTokenPayload extends JWTPayload {
  sub: string;
  auth_time: number;
  user_id?: string;
  firebase?: {
    sign_in_provider?: string;
  };
}

interface CertificateCache {
  certificates: Record<string, string>;
  expiresAt: number;
}

export class FirebaseCertificateUnavailableError extends Error {
  constructor() {
    super("Firebase public certificates are temporarily unavailable");
    this.name = "FirebaseCertificateUnavailableError";
  }
}

let certificateCache: CertificateCache | null = null;
let certificateFetchPromise: Promise<Record<string, string>> | null = null;

async function getFirebaseCertificates(): Promise<Record<string, string>> {
  if (certificateCache && Date.now() < certificateCache.expiresAt) {
    return certificateCache.certificates;
  }

  if (certificateFetchPromise) {
    return certificateFetchPromise;
  }

  certificateFetchPromise = (async () => {
    try {
      const response = await fetch(FIREBASE_CERT_URL, {
        signal: AbortSignal.timeout(CERT_FETCH_TIMEOUT_MS),
      });

      if (!response.ok) {
        throw new FirebaseCertificateUnavailableError();
      }

      const certificates = await response.json() as Record<string, string>;

      if (
        !certificates ||
        typeof certificates !== "object" ||
        Array.isArray(certificates) ||
        Object.keys(certificates).length === 0 ||
        Object.values(certificates).some(
          (certificate) => typeof certificate !== "string",
        )
      ) {
        throw new FirebaseCertificateUnavailableError();
      }

      const cacheControl = response.headers.get("cache-control") ?? "";
      const maxAgeMatch = cacheControl.match(/max-age=(\d+)/i);

      const maxAgeSeconds = maxAgeMatch
        ? Math.max(0, Number(maxAgeMatch[1]) - 60)
        : 300;

      certificateCache = {
        certificates,
        expiresAt: Date.now() + maxAgeSeconds * 1000,
      };

      return certificates;
    } catch {
      throw new FirebaseCertificateUnavailableError();
    }
  })();

  try {
    return await certificateFetchPromise;
  } finally {
    certificateFetchPromise = null;
  }
}

export async function verifyFirebaseIdTokenWithCertificates(
  token: string,
  projectId: string,
  certificates: Record<string, string>,
): Promise<FirebaseTokenPayload> {
  if (!token || token.length > 16_384) {
    throw new Error("Invalid Firebase ID token");
  }

  const normalizedProjectId = projectId.trim() || DEFAULT_FIREBASE_PROJECT_ID;
  const issuer = `https://securetoken.google.com/${normalizedProjectId}`;

  const { payload, protectedHeader } = await jwtVerify(
    token,
    async (header) => {
      if (header.alg !== "RS256" || typeof header.kid !== "string") {
        throw new Error("Unsupported Firebase token header");
      }

      const certificate = certificates[header.kid];

      if (!certificate) {
        throw new Error("Unknown Firebase signing key");
      }

      return await importX509(certificate, "RS256");
    },
    {
      algorithms: ["RS256"],
      issuer,
      audience: normalizedProjectId,
      requiredClaims: ["exp", "iat", "auth_time", "sub"],
      clockTolerance: CLOCK_TOLERANCE_SECONDS,
    },
  );

  if (protectedHeader.alg !== "RS256") {
    throw new Error("Invalid Firebase signing algorithm");
  }

  const now = Math.floor(Date.now() / 1000);

  if (
    typeof payload.sub !== "string" ||
    payload.sub.length === 0 ||
    payload.sub.length > 128
  ) {
    throw new Error("Invalid Firebase user ID");
  }

  if (
    typeof payload.auth_time !== "number" ||
    !Number.isFinite(payload.auth_time) ||
    payload.auth_time < 0 ||
    payload.auth_time > now + CLOCK_TOLERANCE_SECONDS
  ) {
    throw new Error("Invalid Firebase authentication time");
  }

  if (
    typeof payload.iat !== "number" ||
    !Number.isFinite(payload.iat) ||
    payload.iat < 0 ||
    payload.iat > now + CLOCK_TOLERANCE_SECONDS ||
    payload.auth_time > payload.iat + CLOCK_TOLERANCE_SECONDS
  ) {
    throw new Error("Invalid Firebase token issue time");
  }

  if (
    payload.user_id !== undefined &&
    payload.user_id !== payload.sub
  ) {
    throw new Error("Firebase user ID claims do not match");
  }

  return payload as FirebaseTokenPayload;
}

export async function verifyFirebaseIdToken(
  token: string,
  projectId: string = DEFAULT_FIREBASE_PROJECT_ID,
): Promise<FirebaseTokenPayload> {
  if (!token || token.length > 16_384) {
    throw new Error("Invalid Firebase ID token");
  }

  const certificates = await getFirebaseCertificates();
  return await verifyFirebaseIdTokenWithCertificates(
    token,
    projectId,
    certificates,
  );
}
