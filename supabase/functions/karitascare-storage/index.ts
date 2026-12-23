import "@supabase/functions-js/edge-runtime.d.ts";
import { withSupabase } from "@supabase/server";
import { ConfigurationError, loadConfig } from "./config.ts";
import { verifyFirebaseIdToken } from "./firebase_auth.ts";
import { createFirestoreRestClient } from "./firestore_client.ts";
import { createStorageHandler } from "./handler.ts";
import { createSupabaseStorageBackend } from "./supabase_storage.ts";

let cachedHandler: ((req: Request) => Promise<Response>) | null = null;

function getHandler(): (req: Request) => Promise<Response> {
  if (cachedHandler) {
    return cachedHandler;
  }

  const config = loadConfig(Deno.env);
  const firestore = createFirestoreRestClient({
    projectId: config.firebaseProjectId,
    webApiKey: config.firebaseWebApiKey,
  });
  const storage = createSupabaseStorageBackend({
    supabaseUrl: config.supabaseUrl,
    serviceKey: config.supabaseServiceKey,
    bucket: config.storageBucket,
  });

  cachedHandler = createStorageHandler({
    allowedOrigins: config.allowedOrigins,
    defaultSignedUrlExpiresIn: config.signedUrlExpiresInSeconds,
    verifyToken: (token) =>
      verifyFirebaseIdToken(token, config.firebaseProjectId),
    firestore,
    storage,
  });

  return cachedHandler;
}

export default {
  fetch: withSupabase({ auth: "publishable" }, async (req) => {
    try {
      const handler = getHandler();
      return await handler(req);
    } catch (error) {
      if (error instanceof ConfigurationError) {
        return Response.json(
          { error: "Storage service is not configured" },
          { status: 500 },
        );
      }
      return Response.json(
        { error: "Internal server error" },
        { status: 500 },
      );
    }
  }),
};
