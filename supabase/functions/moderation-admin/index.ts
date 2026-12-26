import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function respond(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function keyFromEnv(primary: string, fallback: string): string | null {
  const raw = Deno.env.get(primary);
  if (raw) {
    try {
      const parsed = JSON.parse(raw);
      if (typeof parsed === "string") return parsed;
      if (parsed && typeof parsed === "object") {
        const value = parsed.default ?? Object.values(parsed)[0];
        if (typeof value === "string") return value;
      }
    } catch {
      return raw;
    }
  }
  return Deno.env.get(fallback) ?? null;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return respond({ error: "Method not allowed." }, 405);

  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.startsWith("Bearer ") ? authorization.slice(7) : "";
  if (!token) return respond({ error: "Authentication required." }, 401);

  const url = Deno.env.get("SUPABASE_URL");
  const publishable = keyFromEnv("SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY");
  const secret = keyFromEnv("SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !publishable || !secret) {
    return respond({ error: "Moderation service is not configured." }, 503);
  }

  const userClient = createClient(url, publishable, {
    auth: { autoRefreshToken: false, persistSession: false },
    global: { headers: { Authorization: authorization } },
  });
  const { data: authData, error: authError } = await userClient.auth.getUser(token);
  const user = authData.user;
  if (authError || !user) return respond({ error: "Session is invalid or expired." }, 401);

  const role = user.app_metadata?.role;
  if (role !== "admin" && role !== "moderator") {
    return respond({ error: "Moderator access required." }, 403);
  }

  const admin = createClient(url, secret, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return respond({ error: "Invalid JSON body." }, 400);
  }

  if (body.action === "list") {
    const { data, error } = await admin
      .from("content_reports")
      .select("id,reporter_id,reported_user_id,target_type,target_id,reason,details,status,created_at,reviewed_at,reviewed_by,resolution_note")
      .in("status", ["pending", "reviewing"])
      .order("created_at", { ascending: true })
      .limit(100);
    if (error) {
      console.error("moderation list failed", error);
      return respond({ error: "Could not load the moderation queue." }, 500);
    }
    return respond({ reports: data ?? [] });
  }

  if (body.action === "resolve") {
    const reportId = typeof body.report_id === "string" ? body.report_id : "";
    const status = typeof body.status === "string" ? body.status : "";
    const note = typeof body.note === "string" ? body.note.trim() : "";
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(reportId)) {
      return respond({ error: "A valid report ID is required." }, 400);
    }
    if (!["reviewing", "actioned", "dismissed"].includes(status)) {
      return respond({ error: "Invalid moderation status." }, 400);
    }
    if (note.length > 2000) return respond({ error: "The note is too long." }, 400);

    const { data, error } = await admin.rpc("admin_resolve_content_report", {
      p_report_id: reportId,
      p_moderator_id: user.id,
      p_status: status,
      p_note: note,
    });
    if (error) {
      console.error("moderation resolve failed", error);
      return respond({ error: "Could not apply the moderation decision." }, 500);
    }
    return respond(data ?? { success: true });
  }

  return respond({ error: "Unknown action." }, 400);
});
