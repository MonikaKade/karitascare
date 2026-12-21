import {
  clampSignedUrlExpiresIn,
  DEFAULT_SIGNED_URL_EXPIRES_IN,
} from "./storage_policy.ts";

export interface StorageFunctionConfig {
  supabaseUrl: string;
  supabaseServiceKey: string;
  storageBucket: string;
  firebaseProjectId: string;
  firebaseWebApiKey?: string;
  allowedOrigins: string[];
  signedUrlExpiresInSeconds: number;
}

export class ConfigurationError extends Error {
  constructor() {
    super("Server configuration is incomplete");
    this.name = "ConfigurationError";
  }
}

export interface EnvReader {
  get(name: string): string | undefined;
}

function parseAllowedOrigins(raw: string | undefined): string[] {
  if (!raw) {
    return [];
  }
  return raw
    .split(",")
    .map((origin) => origin.trim())
    .filter((origin) => origin.length > 0);
}

function isLocalhostHost(hostname: string): boolean {
  return hostname === "localhost" || hostname === "127.0.0.1";
}

function validateSupabaseUrl(rawUrl: string): string {
  let parsed: URL;
  try {
    parsed = new URL(rawUrl);
  } catch {
    throw new ConfigurationError();
  }

  if (
    parsed.username !== "" ||
    parsed.password !== "" ||
    parsed.search !== "" ||
    parsed.hash !== ""
  ) {
    throw new ConfigurationError();
  }

  const isHttps = parsed.protocol === "https:";
  const isLocalHttp = parsed.protocol === "http:" &&
    isLocalhostHost(parsed.hostname);
  if (!isHttps && !isLocalHttp) {
    throw new ConfigurationError();
  }

  return rawUrl.replace(/\/+$/, "");
}

export function loadConfig(env: EnvReader = Deno.env): StorageFunctionConfig {
  const rawSupabaseUrl = env.get("SUPABASE_URL")?.trim();
  const supabaseServiceKey =
    env.get("KARITAS_SUPABASE_SERVICE_ROLE_KEY")?.trim() ||
    env.get("SUPABASE_SECRET_KEY")?.trim();
  const storageBucket = env.get("KARITAS_STORAGE_BUCKET")?.trim();
  const firebaseProjectId = env.get("FIREBASE_PROJECT_ID")?.trim() ||
    "karitascare";
  const firebaseWebApiKey = env.get("FIREBASE_WEB_API_KEY")?.trim() ||
    undefined;
  const allowedOrigins = parseAllowedOrigins(env.get("ALLOWED_ORIGINS"));

  const rawExpires = env.get("SIGNED_URL_EXPIRES_IN_SECONDS")?.trim();
  const parsedExpires = rawExpires ? Number(rawExpires) : undefined;
  const signedUrlExpiresInSeconds =
    parsedExpires !== undefined && Number.isFinite(parsedExpires)
      ? clampSignedUrlExpiresIn(parsedExpires)
      : DEFAULT_SIGNED_URL_EXPIRES_IN;

  if (!rawSupabaseUrl || !supabaseServiceKey || !storageBucket) {
    throw new ConfigurationError();
  }

  const supabaseUrl = validateSupabaseUrl(rawSupabaseUrl);

  return {
    supabaseUrl,
    supabaseServiceKey,
    storageBucket,
    firebaseProjectId,
    firebaseWebApiKey,
    allowedOrigins,
    signedUrlExpiresInSeconds,
  };
}
