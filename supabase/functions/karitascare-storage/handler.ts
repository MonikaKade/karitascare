import {
  FirebaseCertificateUnavailableError,
  type FirebaseTokenPayload,
} from "./firebase_auth.ts";
import {
  type FirestoreClient,
  FirestorePermissionError,
  FirestoreUnavailableError,
} from "./firestore_client.ts";
import {
  authorizeStorageAction,
  clampSignedUrlExpiresIn,
  MAX_FILE_SIZE_BYTES,
  parseStoragePath,
  validateUploadFile,
} from "./storage_policy.ts";
import {
  type StorageBackend,
  StorageBackendError,
  StorageObjectAlreadyExistsError,
  StorageObjectNotFoundError,
} from "./supabase_storage.ts";

const MAX_REQUEST_OVERHEAD_BYTES = 256 * 1024;
const MAX_REQUEST_BODY_BYTES = MAX_FILE_SIZE_BYTES + MAX_REQUEST_OVERHEAD_BYTES;
const MAX_JSON_BODY_BYTES = 16 * 1024;

export interface HandlerDeps {
  allowedOrigins: string[];
  defaultSignedUrlExpiresIn: number;
  verifyToken(token: string): Promise<FirebaseTokenPayload>;
  firestore: FirestoreClient;
  storage: StorageBackend;
}

function buildCorsHeaders(
  origin: string | null,
  allowedOrigins: string[],
): Record<string, string> {
  const headers: Record<string, string> = {
    Vary: "Origin",
  };
  if (origin && allowedOrigins.includes(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
    headers["Access-Control-Allow-Methods"] = "POST, OPTIONS";
    headers["Access-Control-Allow-Headers"] =
      "Authorization, Content-Type, apikey, x-client-info";
    headers["Access-Control-Max-Age"] = "86400";
  }
  return headers;
}

function jsonResponse(
  body: Record<string, unknown>,
  status: number,
  corsHeaders: Record<string, string>,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...corsHeaders,
      "Content-Type": "application/json",
      "Cache-Control": "no-store",
    },
  });
}

function extractBearerToken(req: Request): string | null {
  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return null;
  }
  const token = authorization.slice(7).trim();
  return token.length > 0 ? token : null;
}

function isOriginAllowed(
  origin: string | null,
  allowedOrigins: string[],
): boolean {
  if (!origin) {
    // Non-browser clients (e.g. Flutter Android/iOS) do not send an Origin header.
    return true;
  }
  return allowedOrigins.includes(origin);
}

export function createStorageHandler(
  deps: HandlerDeps,
): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    const origin = req.headers.get("Origin");
    const corsHeaders = buildCorsHeaders(origin, deps.allowedOrigins);

    if (req.method === "OPTIONS") {
      if (!isOriginAllowed(origin, deps.allowedOrigins)) {
        return jsonResponse({ error: "Origin not allowed" }, 403, corsHeaders);
      }
      return new Response(null, { status: 204, headers: corsHeaders });
    }

    if (!isOriginAllowed(origin, deps.allowedOrigins)) {
      return jsonResponse({ error: "Origin not allowed" }, 403, corsHeaders);
    }

    if (req.method !== "POST") {
      return jsonResponse({ error: "Method not allowed" }, 405, corsHeaders);
    }

    const contentLengthHeader = req.headers.get("Content-Length");
    if (contentLengthHeader !== null) {
      const trimmed = contentLengthHeader.trim();
      if (!/^\d+$/.test(trimmed)) {
        return jsonResponse(
          { error: "Invalid Content-Length header" },
          400,
          corsHeaders,
        );
      }
      const contentLength = Number(trimmed);
      if (!Number.isSafeInteger(contentLength) || contentLength < 0) {
        return jsonResponse(
          { error: "Invalid Content-Length header" },
          400,
          corsHeaders,
        );
      }
      if (contentLength > MAX_REQUEST_BODY_BYTES) {
        return jsonResponse(
          { error: "Request body exceeds maximum allowed size" },
          413,
          corsHeaders,
        );
      }
    }

    const idToken = extractBearerToken(req);
    if (!idToken) {
      return jsonResponse(
        { error: "Firebase ID token is required" },
        401,
        corsHeaders,
      );
    }

    let tokenPayload: FirebaseTokenPayload;
    try {
      tokenPayload = await deps.verifyToken(idToken);
    } catch (error) {
      if (error instanceof FirebaseCertificateUnavailableError) {
        return jsonResponse(
          { error: "Authentication service temporarily unavailable" },
          503,
          corsHeaders,
        );
      }
      return jsonResponse(
        { error: "Firebase authentication failed" },
        401,
        corsHeaders,
      );
    }

    const uid = tokenPayload.sub;
    const mediaType = (req.headers.get("Content-Type") ?? "")
      .split(";")[0]
      ?.trim()
      .toLowerCase() ?? "";

    try {
      if (mediaType === "multipart/form-data") {
        return await handleUpload(req, uid, idToken, deps, corsHeaders);
      }

      if (mediaType === "application/json") {
        return await handleDownload(req, uid, idToken, deps, corsHeaders);
      }

      return jsonResponse(
        { error: "Unsupported Content-Type" },
        415,
        corsHeaders,
      );
    } catch (error) {
      if (error instanceof FirestorePermissionError) {
        return jsonResponse({ error: "Forbidden" }, 403, corsHeaders);
      }
      if (error instanceof FirestoreUnavailableError) {
        return jsonResponse(
          { error: "Authorization service temporarily unavailable" },
          503,
          corsHeaders,
        );
      }
      if (error instanceof StorageObjectNotFoundError) {
        return jsonResponse({ error: "File not found" }, 404, corsHeaders);
      }
      if (error instanceof StorageObjectAlreadyExistsError) {
        return jsonResponse({ error: "File already exists" }, 409, corsHeaders);
      }
      if (error instanceof StorageBackendError) {
        return jsonResponse(
          { error: "Storage service error" },
          502,
          corsHeaders,
        );
      }
      return jsonResponse(
        { error: "Internal server error" },
        500,
        corsHeaders,
      );
    }
  };
}

class RequestBodyTooLargeError extends Error {
  constructor() {
    super("Request body exceeds maximum allowed size");
    this.name = "RequestBodyTooLargeError";
  }
}

async function readBodyWithLimit(
  req: Request,
  maxBytes: number,
): Promise<Uint8Array<ArrayBuffer>> {
  if (!req.body) {
    return new Uint8Array(0);
  }
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let totalBytes = 0;

  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) {
        break;
      }
      if (!value || value.byteLength === 0) {
        continue;
      }
      totalBytes += value.byteLength;
      if (totalBytes > maxBytes) {
        await reader.cancel().catch(() => {});
        throw new RequestBodyTooLargeError();
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }

  const combined = new Uint8Array(totalBytes);
  let offset = 0;
  for (const chunk of chunks) {
    combined.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return combined;
}

async function handleUpload(
  req: Request,
  uid: string,
  idToken: string,
  deps: HandlerDeps,
  corsHeaders: Record<string, string>,
): Promise<Response> {
  let formData: FormData;
  try {
    const rawBody = await readBodyWithLimit(req, MAX_REQUEST_BODY_BYTES);
    const contentType = req.headers.get("Content-Type") ?? "";
    formData = await new Response(rawBody, {
      headers: { "Content-Type": contentType },
    }).formData();
  } catch (error) {
    if (error instanceof RequestBodyTooLargeError) {
      return jsonResponse(
        { error: "Request body exceeds maximum allowed size" },
        413,
        corsHeaders,
      );
    }
    return jsonResponse(
      { error: "Invalid multipart form data" },
      400,
      corsHeaders,
    );
  }

  let rawPath: FormDataEntryValue | null = null;
  let fileEntry: FormDataEntryValue | null = null;
  for (const [key, value] of formData.entries()) {
    if (key === "path") {
      if (rawPath !== null) {
        return jsonResponse(
          { error: "Duplicate multipart field" },
          400,
          corsHeaders,
        );
      }
      rawPath = value;
    } else if (key === "file") {
      if (fileEntry !== null) {
        return jsonResponse(
          { error: "Duplicate multipart field" },
          400,
          corsHeaders,
        );
      }
      fileEntry = value;
    } else {
      return jsonResponse(
        { error: "Unexpected multipart field" },
        400,
        corsHeaders,
      );
    }
  }

  if (typeof rawPath !== "string") {
    return jsonResponse({ error: "File path is required" }, 400, corsHeaders);
  }

  if (!(fileEntry instanceof File)) {
    return jsonResponse({ error: "File is required" }, 400, corsHeaders);
  }

  const parsed = parseStoragePath(rawPath);
  if (!parsed.ok) {
    return jsonResponse({ error: parsed.error }, 400, corsHeaders);
  }
  const { target } = parsed;

  if (fileEntry.size <= 0) {
    return jsonResponse({ error: "File must not be empty" }, 400, corsHeaders);
  }

  if (fileEntry.size > MAX_FILE_SIZE_BYTES) {
    return jsonResponse(
      { error: "File exceeds 10 MB limit" },
      413,
      corsHeaders,
    );
  }

  const user = await deps.firestore.getUserProfile(uid, idToken);
  if (!user || user.is_active !== true) {
    return jsonResponse(
      { error: "User account is not active" },
      403,
      corsHeaders,
    );
  }

  const booking = target.requiresBooking
    ? await deps.firestore.getBooking(target.bookingId, idToken)
    : null;

  const authResult = authorizeStorageAction({
    action: "upload",
    target,
    user,
    booking,
  });
  if (!authResult.ok) {
    return jsonResponse(
      { error: authResult.error },
      authResult.status,
      corsHeaders,
    );
  }

  const bytes = new Uint8Array(await fileEntry.arrayBuffer());
  const fileValidation = validateUploadFile({
    folder: target.folder,
    fileName: target.fileName,
    contentType: fileEntry.type,
    size: bytes.byteLength,
    bytes,
  });
  if (!fileValidation.ok) {
    return jsonResponse(
      { error: fileValidation.error },
      fileValidation.status,
      corsHeaders,
    );
  }

  await deps.storage.uploadObject({
    path: target.normalizedPath,
    bytes,
    contentType: fileValidation.mimeType,
  });

  return jsonResponse(
    {
      success: true,
      path: target.normalizedPath,
      contentType: fileValidation.mimeType,
      size: bytes.byteLength,
    },
    201,
    corsHeaders,
  );
}

async function handleDownload(
  req: Request,
  uid: string,
  idToken: string,
  deps: HandlerDeps,
  corsHeaders: Record<string, string>,
): Promise<Response> {
  let body: { action?: unknown; path?: unknown; expiresIn?: unknown };
  try {
    const rawBody = await readBodyWithLimit(req, MAX_JSON_BODY_BYTES);
    const parsedJson: unknown = JSON.parse(new TextDecoder().decode(rawBody));
    if (
      !parsedJson ||
      typeof parsedJson !== "object" ||
      Array.isArray(parsedJson)
    ) {
      return jsonResponse({ error: "Invalid JSON body" }, 400, corsHeaders);
    }
    body = parsedJson as {
      action?: unknown;
      path?: unknown;
      expiresIn?: unknown;
    };
  } catch (error) {
    if (error instanceof RequestBodyTooLargeError) {
      return jsonResponse(
        { error: "Request body exceeds maximum allowed size" },
        413,
        corsHeaders,
      );
    }
    return jsonResponse({ error: "Invalid JSON body" }, 400, corsHeaders);
  }

  if (body.action !== "download" && body.action !== "signed_url") {
    return jsonResponse({ error: "Unsupported action" }, 400, corsHeaders);
  }

  if (typeof body.path !== "string") {
    return jsonResponse({ error: "File path is required" }, 400, corsHeaders);
  }

  const parsed = parseStoragePath(body.path);
  if (!parsed.ok) {
    return jsonResponse({ error: parsed.error }, 400, corsHeaders);
  }
  const { target } = parsed;

  const user = await deps.firestore.getUserProfile(uid, idToken);
  if (!user || user.is_active !== true) {
    return jsonResponse(
      { error: "User account is not active" },
      403,
      corsHeaders,
    );
  }

  const booking = target.requiresBooking
    ? await deps.firestore.getBooking(target.bookingId, idToken)
    : null;

  const authResult = authorizeStorageAction({
    action: "download",
    target,
    user,
    booking,
  });
  if (!authResult.ok) {
    return jsonResponse(
      { error: authResult.error },
      authResult.status,
      corsHeaders,
    );
  }

  const expiresIn = typeof body.expiresIn === "number"
    ? clampSignedUrlExpiresIn(body.expiresIn)
    : deps.defaultSignedUrlExpiresIn;

  const signedUrl = await deps.storage.createSignedUrl({
    path: target.normalizedPath,
    expiresIn,
  });

  return jsonResponse(
    {
      success: true,
      path: target.normalizedPath,
      signedUrl,
      expiresIn,
    },
    200,
    corsHeaders,
  );
}
