// telegram-bot Edge Function
// Handles all Telegram bot operations server-side.
// TELEGRAM_BOT_TOKEN is read ONLY via Deno.env.get — never exposed to frontend.
// JWT verification is disabled so Telegram can POST webhook updates without a Bearer token.

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const TELEGRAM_BOT_TOKEN = Deno.env.get("TELEGRAM_BOT_TOKEN");
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

const EXPECTED_BOT_USERNAME = "kpi_reportbot";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY);

function jsonResponse(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

function tokenMissingResponse(): Response {
  return jsonResponse({
    success: false,
    error: "Backend configuration error: TELEGRAM_BOT_TOKEN secret is not configured in Supabase Edge Function secrets.",
  }, 500);
}

/** Call Telegram Bot API — token stays server-side */
async function callTelegramApi(method: string, params?: Record<string, unknown>): Promise<{ ok: boolean; result?: unknown; description?: string }> {
  if (!TELEGRAM_BOT_TOKEN) {
    return { ok: false, description: "TELEGRAM_BOT_TOKEN not configured" };
  }
  try {
    const url = `https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/${method}`;
    const response = await fetch(url, {
      method: params ? "POST" : "GET",
      headers: params ? { "Content-Type": "application/json" } : undefined,
      body: params ? JSON.stringify(params) : undefined,
    });
    return await response.json();
  } catch (e: unknown) {
    const msg = e instanceof Error ? e.message : "Network error";
    return { ok: false, description: `Network error calling Telegram API: ${msg}` };
  }
}

/** ACTION: test — calls getMe and verifies bot username */
async function handleTest(): Promise<Response> {
  if (!TELEGRAM_BOT_TOKEN) return tokenMissingResponse();

  const data = await callTelegramApi("getMe");
  if (!data.ok) {
    return jsonResponse({
      success: false,
      error: data.description ?? "Telegram getMe failed. Check that TELEGRAM_BOT_TOKEN is valid.",
    });
  }

  const result = data.result as Record<string, unknown>;
  const username = result?.username as string ?? "";

  return jsonResponse({
    success: true,
    bot: {
      id: result?.id,
      username: username,
      first_name: result?.first_name,
      is_bot: result?.is_bot,
    },
  });
}

/** ACTION: webhook-info — calls getWebhookInfo */
async function handleWebhookInfo(): Promise<Response> {
  if (!TELEGRAM_BOT_TOKEN) return tokenMissingResponse();

  const data = await callTelegramApi("getWebhookInfo");
  if (!data.ok) {
    return jsonResponse({
      success: false,
      error: data.description ?? "getWebhookInfo failed",
    });
  }

  const result = data.result as Record<string, unknown>;
  const webhookUrl = (result?.url as string) ?? "";
  const pendingCount = (result?.pending_update_count as number) ?? 0;
  const lastErrorDate = result?.last_error_date ?? null;
  const lastErrorMessage = (result?.last_error_message as string) ?? null;
  const isActive = webhookUrl.length > 0;

  return jsonResponse({
    success: true,
    webhook_url: webhookUrl,
    pending_update_count: pendingCount,
    last_error_date: lastErrorDate,
    last_error_message: lastErrorMessage,
    is_active: isActive,
    connection_status: isActive ? "Webhook configured" : "Webhook not configured",
  });
}

/** ACTION: set-webhook — calls setWebhook pointing to this function */
async function handleSetWebhook(): Promise<Response> {
  if (!TELEGRAM_BOT_TOKEN) return tokenMissingResponse();

  const webhookUrl = `${SUPABASE_URL}/functions/v1/telegram-bot`;

  if (!webhookUrl.startsWith("https://")) {
    return jsonResponse({
      success: false,
      error: `Cannot set webhook: URL must be HTTPS. Got: ${webhookUrl}`,
    });
  }

  const data = await callTelegramApi("setWebhook", {
    url: webhookUrl,
    allowed_updates: ["message"],
    drop_pending_updates: false,
  });

  if (!data.ok) {
    return jsonResponse({
      success: false,
      error: data.description ?? "setWebhook failed",
    });
  }

  // Verify by calling getWebhookInfo
  const infoData = await callTelegramApi("getWebhookInfo");
  const infoResult = infoData.result as Record<string, unknown> | undefined;
  const confirmedUrl = (infoResult?.url as string) ?? "";

  return jsonResponse({
    success: true,
    message: "Webhook configured successfully",
    webhook_url: confirmedUrl || webhookUrl,
    pending_update_count: (infoResult?.pending_update_count as number) ?? 0,
    last_error_message: (infoResult?.last_error_message as string) ?? null,
  });
}

/** ACTION: send-message — calls sendMessage */
async function handleSendMessage(body: Record<string, unknown>): Promise<Response> {
  if (!TELEGRAM_BOT_TOKEN) return tokenMissingResponse();

  const chatId = body?.chat_id?.toString();
  const text = body?.text?.toString();

  if (!chatId || !text) {
    return jsonResponse({ success: false, error: "chat_id and text are required" }, 400);
  }

  const data = await callTelegramApi("sendMessage", {
    chat_id: chatId,
    text,
    parse_mode: "HTML",
  });

  if (!data.ok) {
    return jsonResponse({ success: false, error: data.description ?? "sendMessage failed" });
  }

  return jsonResponse({ success: true, result: data.result });
}

/** Process incoming Telegram webhook update (no action field) */
async function handleTelegramUpdate(update: Record<string, unknown>): Promise<Response> {
  // Always return 200 to Telegram immediately to prevent retries
  const ok200 = new Response(JSON.stringify({ ok: true }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });

  if (!TELEGRAM_BOT_TOKEN) return ok200;

  const message = update?.message as Record<string, unknown> | undefined;
  if (!message) return ok200;

  const chatId = String(message.chat ? (message.chat as Record<string, unknown>)?.id ?? "" : "");
  const text = (message.text as string) ?? "";
  const telegramUserId = String(message.from ? (message.from as Record<string, unknown>)?.id ?? "" : "");
  const telegramUsername = (message.from as Record<string, unknown>)?.username as string ?? "";
  const telegramFirstName = (message.from as Record<string, unknown>)?.first_name as string ?? "";
  const telegramLastName = (message.from as Record<string, unknown>)?.last_name as string ?? "";

  console.log("[telegram-bot] Update:", { chatId, text: text.substring(0, 50), telegramUserId });

  if (!text.startsWith("/start")) return ok200;

  const parts = text.trim().split(/\s+/);
  const token = parts.length > 1 ? parts[1] : null;

  if (!token) {
    // Plain /start — send welcome message
    await callTelegramApi("sendMessage", {
      chat_id: chatId,
      text: "Daily Task Telegram bot is working successfully.\n\nTo connect your Daily Task account, open the app and tap <b>Connect Telegram</b>.",
      parse_mode: "HTML",
    });
    return ok200;
  }

  // /start <token> — employee connection flow
  try {
    const now = new Date().toISOString();

    // Look up the token
    const { data: tokenRow, error: tokenError } = await supabase
      .from("telegram_connection_tokens")
      .select("*")
      .eq("token", token)
      .is("used_at", null)
      .gt("expires_at", now)
      .maybeSingle();

    if (tokenError || !tokenRow) {
      await callTelegramApi("sendMessage", {
        chat_id: chatId,
        text: "This connection link has expired or is invalid. Please generate a new link from the Daily Task app.",
      });
      return ok200;
    }

    const employeeId = tokenRow.employee_id as string;

    // Mark token as used
    await supabase
      .from("telegram_connection_tokens")
      .update({ used_at: now })
      .eq("token", token);

    // Upsert telegram settings
    await supabase
      .from("kpi_telegram_settings")
      .upsert({
        employee_id: employeeId,
        employee_username: tokenRow.employee_username ?? "",
        telegram_chat_id: chatId,
        telegram_user_id: telegramUserId,
        telegram_username: telegramUsername || null,
        telegram_first_name: telegramFirstName || null,
        telegram_last_name: telegramLastName || null,
        telegram_connected: true,
        telegram_connected_at: now,
        updated_at: now,
      }, { onConflict: "employee_id" });

    await callTelegramApi("sendMessage", {
      chat_id: chatId,
      text: "✅ Telegram connected successfully to your Daily Task account.\n\nYou will now receive KPI reports here.",
    });

    console.log("[telegram-bot] Employee connected:", employeeId);
  } catch (e: unknown) {
    const msg = e instanceof Error ? e.message : "Unknown error";
    console.error("[telegram-bot] Connection error:", msg);
    await callTelegramApi("sendMessage", {
      chat_id: chatId,
      text: "An error occurred while connecting your account. Please try again.",
    });
  }

  return ok200;
}

serve(async (req) => {
  // CORS preflight
  if (req.method === "OPTIONS") {
    return new Response("ok", { status: 200, headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ success: false, error: "Method not allowed" }, 405);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return jsonResponse({ success: false, error: "Invalid JSON body" }, 400);
  }

  const action = body?.action as string | undefined;

  // Dispatch by action
  if (action === "test") {
    return handleTest();
  }

  if (action === "webhook-info") {
    return handleWebhookInfo();
  }

  if (action === "set-webhook") {
    return handleSetWebhook();
  }

  if (action === "send-message") {
    return handleSendMessage(body);
  }

  // No action field = incoming Telegram update (webhook POST from Telegram)
  if (body?.update_id !== undefined || body?.message !== undefined) {
    return handleTelegramUpdate(body);
  }

  return jsonResponse({
    success: false,
    error: `Unknown action: "${action}". Supported actions: test, webhook-info, set-webhook, send-message`,
  }, 400);
});
