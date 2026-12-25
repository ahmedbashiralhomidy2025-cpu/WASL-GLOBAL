import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function getKeyFromMap(raw: string | undefined): string | null {
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw);
    if (typeof parsed === "string") return parsed;
    if (parsed && typeof parsed === "object") {
      const value = parsed.default ?? Object.values(parsed)[0];
      return typeof value === "string" ? value : null;
    }
  } catch {
    return raw;
  }
  return null;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return jsonResponse({ error: "Method not allowed." }, 405);

  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.startsWith("Bearer ") ? authorization.slice(7) : "";
  if (!token) return jsonResponse({ error: "Authentication required." }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const publishableKey = getKeyFromMap(Deno.env.get("SUPABASE_PUBLISHABLE_KEYS")) ??
    Deno.env.get("SUPABASE_ANON_KEY");
  const secretKey = getKeyFromMap(Deno.env.get("SUPABASE_SECRET_KEYS")) ??
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");

  if (!supabaseUrl || !publishableKey || !secretKey) {
    return jsonResponse({ error: "Account deletion is not configured." }, 503);
  }

  const userClient = createClient(supabaseUrl, publishableKey, {
    auth: { autoRefreshToken: false, persistSession: false },
    global: { headers: { Authorization: authorization } },
  });
  const { data: userData, error: userError } = await userClient.auth.getUser(token);
  if (userError || !userData.user) {
    return jsonResponse({ error: "Your session is invalid or expired. Sign in again." }, 401);
  }

  const admin = createClient(supabaseUrl, secretKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const userId = userData.user.id;

  async function removeFolder(bucket: string, prefix: string): Promise<void> {
    while (true) {
      const { data: objects, error: listError } = await admin.storage
        .from(bucket)
        .list(prefix, { limit: 1000, offset: 0 });
      if (listError) throw listError;
      if (!objects || objects.length === 0) return;

      const files = objects
        .filter((object) => object.id !== null)
        .map((object) => `${prefix}/${object.name}`);
      const folders = objects.filter((object) => object.id === null).map((object) => object.name);

      for (let index = 0; index < files.length; index += 100) {
        const { error: removeError } = await admin.storage
          .from(bucket)
          .remove(files.slice(index, index + 100));
        if (removeError) throw removeError;
      }
      for (const folder of folders) {
        await removeFolder(bucket, `${prefix}/${folder}`);
      }
      if (files.length === 0 && folders.length === 0) return;
    }
  }

  try {
    for (const bucket of ["wasl-avatars", "wasl-business", "wasl-products"]) {
      await removeFolder(bucket, userId);
    }

    const { error: deleteError } = await admin.auth.admin.deleteUser(userId);
    if (deleteError) throw deleteError;

    return jsonResponse({ success: true });
  } catch (error) {
    console.error("delete-account failed", error);
    return jsonResponse({ error: "We could not complete account deletion. Please contact support." }, 500);
  }
});
