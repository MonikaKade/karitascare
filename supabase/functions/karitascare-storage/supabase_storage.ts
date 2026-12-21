const STORAGE_TIMEOUT_MS = 15_000;

export class StorageObjectNotFoundError extends Error {
  constructor() {
    super("Storage object not found");
    this.name = "StorageObjectNotFoundError";
  }
}

export class StorageObjectAlreadyExistsError extends Error {
  constructor() {
    super("Storage object already exists");
    this.name = "StorageObjectAlreadyExistsError";
  }
}

export class StorageBackendError extends Error {
  constructor() {
    super("Storage operation failed");
    this.name = "StorageBackendError";
  }
}

export interface StorageBackend {
  uploadObject(params: {
    path: string;
    bytes: Uint8Array;
    contentType: string;
  }): Promise<void>;
  createSignedUrl(params: {
    path: string;
    expiresIn: number;
  }): Promise<string>;
}

function encodeStoragePath(path: string): string {
  return path.split("/").map(encodeURIComponent).join("/");
}

function isLocalhostHost(hostname: string): boolean {
  return hostname === "localhost" || hostname === "127.0.0.1";
}

function resolveAndValidateSignedUrl(
  signedPath: string,
  baseUrl: string,
): string {
  let baseOrigin: string;
  try {
    baseOrigin = new URL(baseUrl).origin;
  } catch {
    throw new StorageBackendError();
  }

  let candidateUrl: URL;
  try {
    if (
      signedPath.startsWith("https://") || signedPath.startsWith("http://")
    ) {
      candidateUrl = new URL(signedPath);
    } else {
      const normalizedSignedPath = signedPath.startsWith("/storage/v1/")
        ? signedPath
        : signedPath.startsWith("/")
        ? `/storage/v1${signedPath}`
        : `/storage/v1/${signedPath}`;
      candidateUrl = new URL(`${baseUrl}${normalizedSignedPath}`);
    }
  } catch {
    throw new StorageBackendError();
  }

  if (candidateUrl.username !== "" || candidateUrl.password !== "") {
    throw new StorageBackendError();
  }

  const isHttps = candidateUrl.protocol === "https:";
  const isLocalHttp = candidateUrl.protocol === "http:" &&
    isLocalhostHost(candidateUrl.hostname);
  if (!isHttps && !isLocalHttp) {
    throw new StorageBackendError();
  }

  if (candidateUrl.origin !== baseOrigin) {
    throw new StorageBackendError();
  }

  return candidateUrl.toString();
}

export function createSupabaseStorageBackend(config: {
  supabaseUrl: string;
  serviceKey: string;
  bucket: string;
  fetchFn?: typeof fetch;
}): StorageBackend {
  const fetchFn = config.fetchFn ?? fetch;
  const baseUrl = config.supabaseUrl.replace(/\/+$/, "");
  const encodedBucket = encodeURIComponent(config.bucket);

  function authHeaders(): Record<string, string> {
    return {
      apikey: config.serviceKey,
      Authorization: `Bearer ${config.serviceKey}`,
    };
  }

  async function existingObjectMatches(
    path: string,
    incomingBytes: Uint8Array,
  ): Promise<boolean> {
    const encodedPath = encodeStoragePath(path);
    const url =
      `${baseUrl}/storage/v1/object/authenticated/${encodedBucket}/${encodedPath}`;

    let response: Response;
    try {
      response = await fetchFn(url, {
        method: "GET",
        headers: authHeaders(),
        signal: AbortSignal.timeout(STORAGE_TIMEOUT_MS),
      });
    } catch {
      throw new StorageBackendError();
    }

    if (!response.ok) {
      throw new StorageBackendError();
    }

    if (!response.body) {
      return incomingBytes.byteLength === 0;
    }

    const reader = response.body.getReader();
    let offset = 0;
    try {
      while (true) {
        const { done, value } = await reader.read();
        if (done) {
          return offset === incomingBytes.byteLength;
        }
        if (offset + value.byteLength > incomingBytes.byteLength) {
          await reader.cancel().catch(() => {});
          return false;
        }
        for (let index = 0; index < value.byteLength; index++) {
          if (value[index] !== incomingBytes[offset + index]) {
            await reader.cancel().catch(() => {});
            return false;
          }
        }
        offset += value.byteLength;
      }
    } catch {
      throw new StorageBackendError();
    } finally {
      reader.releaseLock();
    }
  }

  async function acceptIfIdentical(
    path: string,
    incomingBytes: Uint8Array,
  ): Promise<void> {
    if (!(await existingObjectMatches(path, incomingBytes))) {
      throw new StorageObjectAlreadyExistsError();
    }
  }

  return {
    async uploadObject({ path, bytes, contentType }): Promise<void> {
      const encodedPath = encodeStoragePath(path);
      const url =
        `${baseUrl}/storage/v1/object/${encodedBucket}/${encodedPath}`;

      let response: Response;
      try {
        response = await fetchFn(url, {
          method: "POST",
          headers: {
            ...authHeaders(),
            "Content-Type": contentType,
            "x-upsert": "false",
          },
          body: new Uint8Array(bytes),
          signal: AbortSignal.timeout(STORAGE_TIMEOUT_MS),
        });
      } catch {
        throw new StorageBackendError();
      }

      let alreadyExists = response.status === 409;

      if (response.status === 400) {
        try {
          const errBody = (await response.json()) as {
            error?: string;
            message?: string;
            statusCode?: string | number;
          };
          const message = `${errBody.error ?? ""} ${errBody.message ?? ""}`
            .toLowerCase();
          if (
            errBody.statusCode === 409 ||
            errBody.statusCode === "409" ||
            message.includes("already exists") ||
            message.includes("duplicate")
          ) {
            alreadyExists = true;
          }
        } catch {
          // Error bodies are untrusted and are never forwarded to callers.
        }
      }

      if (alreadyExists) {
        await acceptIfIdentical(path, bytes);
        return;
      }

      if (!response.ok) {
        throw new StorageBackendError();
      }
    },

    async createSignedUrl({ path, expiresIn }): Promise<string> {
      const encodedPath = encodeStoragePath(path);
      const url =
        `${baseUrl}/storage/v1/object/sign/${encodedBucket}/${encodedPath}`;

      let response: Response;
      try {
        response = await fetchFn(url, {
          method: "POST",
          headers: {
            ...authHeaders(),
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ expiresIn }),
          signal: AbortSignal.timeout(STORAGE_TIMEOUT_MS),
        });
      } catch {
        throw new StorageBackendError();
      }

      if (response.status === 404 || response.status === 400) {
        let message = "";
        try {
          const errBody = (await response.json()) as {
            error?: string;
            message?: string;
            statusCode?: string | number;
          };
          message = `${errBody.error ?? ""} ${errBody.message ?? ""}`
            .toLowerCase();
          if (
            response.status === 404 ||
            errBody.statusCode === 404 ||
            errBody.statusCode === "404" ||
            message.includes("not found")
          ) {
            throw new StorageObjectNotFoundError();
          }
        } catch (err) {
          if (err instanceof StorageObjectNotFoundError) {
            throw err;
          }
        }
      }

      if (!response.ok) {
        throw new StorageBackendError();
      }

      let data: { signedURL?: string; signedUrl?: string };
      try {
        data = (await response.json()) as {
          signedURL?: string;
          signedUrl?: string;
        };
      } catch {
        throw new StorageBackendError();
      }

      const signedPath = data.signedURL ?? data.signedUrl;
      if (typeof signedPath !== "string" || signedPath.length === 0) {
        throw new StorageBackendError();
      }

      return resolveAndValidateSignedUrl(signedPath, baseUrl);
    },
  };
}
