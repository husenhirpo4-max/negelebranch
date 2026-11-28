// telegram-webhook Edge Function
// Receives Telegram Bot API updates and processes connection tokens
// TELEGRAM_BOT_TOKEN is read ONLY server-side via Deno.env.get — never exposed to frontend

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

/**
 * Sends a Telegram message server-side using the bot token from Supabase secrets.
 * The token is NEVER returned in any response or error message.
 */
async function sendTelegramMessage(chatId: string, text: string): Promise<boolean> {
  if (!TELEGRAM_BOT_TOKEN) {
    console.error("[telegram-webhook] TELEGRAM_BOT_TOKEN is not configured");
    return false;
  }
  try {
    const url = `https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage`;
    const response = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ chat_id: chatId, text, parse_mode: "HTML" }),
    });
    const data = await response.json();
    if (!data.ok) {
      console.error("[telegram-webhook] sendMessage failed:", data.description ?? "Unknown error");
    }
    return data.ok === true;
  } catch (e: any) {
    console.error("[telegram-webhook] sendMessage network error:", e.message);
    return false;
  }
}

/**
 * Calls Telegram getMe and verifies the bot username.
 */
async function verifyBot(): Promise<{ ok: boolean; message?: string; bot_username?: string; bot_name?: string; bot_id?: number; error?: string }> {
  if (!TELEGRAM_BOT_TOKEN) {
    return { ok: false, error: "TELEGRAM_BOT_TOKEN secret is not configured" };
  }
  try {
    const getMeResp = await fetch(`https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/getMe`);
    const getMeData = await getMeResp.json();
    if (!getMeData.ok) {
      return { ok: false, error: getMeData.description ?? "Telegram getMe failed" };
    }
    const returnedUsername = getMeData.result?.username ?? "";
    if (returnedUsername !== EXPECTED_BOT_USERNAME) {
      return {
        ok: false,
        error: `Bot username mismatch: expected @${EXPECTED_BOT_USERNAME} but got @${returnedUsername}`,
      };
    }
    return {
      ok: true,
      message: "Telegram Bot Connected ✓",
      bot_username: returnedUsername,
      bot_name: getMeData.result?.first_name ?? "",
      bot_id: getMeData.result?.id,
    };
  } catch (e: any) {
    return { ok: false, error: "Network error calling Telegram API" };
  }
}

/**
 * Calls Telegram getWebhookInfo and returns safe diagnostic data.
 */
async function getWebhookStatus(): Promise<{ ok: boolean; webhook_url?: string; is_https?: boolean; points_to_function?: boolean; pending_update_count?: number; last_error?: string | null; message?: string; error?: string }> {
  if (!TELEGRAM_BOT_TOKEN) {
    return { ok: false, error: "TELEGRAM_BOT_TOKEN secret is not configured" };
  }
  try {
    const infoResp = await fetch(`https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/getWebhookInfo`);
    const infoData = await infoResp.json();
    if (!infoData.ok) {
      return { ok: false, error: infoData.description ?? "getWebhookInfo failed" };
    }
    const webhookUrl: string = infoData.result?.url ?? "";
    const expectedSuffix = "/functions/v1/telegram-webhook";
    const isHttps = webhookUrl.startsWith("https://");
    const pointsToFunction = webhookUrl.includes(expectedSuffix);
    const pendingCount: number = infoData.result?.pending_update_count ?? 0;
    const lastError: string | null = infoData.result?.last_error_message ?? null;

    return {
      ok: !!webhookUrl && isHttps && pointsToFunction,
      webhook_url: webhookUrl,
      is_https: isHttps,
      points_to_function: pointsToFunction,
      pending_update_count: pendingCount,
      last_error: lastError,
      message: !webhookUrl
        ? "Webhook not configured"
        : !isHttps
        ? "Webhook must use HTTPS"
        : !pointsToFunction
        ? "Webhook does not point to telegram-webhook function"
        : "Webhook configured correctly ✓",
    };
  } catch (e: any) {
    return { ok: false, error: "Network error calling Telegram API" };
  }
}

/**
 * Configures the Telegram webhook to point to this deployed Edge Function.
 */
async function setWebhook(): Promise<{ ok: boolean; message: string; webhook_url?: string }> {
  if (!TELEGRAM_BOT_TOKEN) {
    return { ok: false, message: "TELEGRAM_BOT_TOKEN not configured" };
  }
  const webhookUrl = `${SUPABASE_URL}/functions/v1/telegram-webhook`;
  try {
    const setResp = await fetch(`https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/setWebhook`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        url: webhookUrl,
        allowed_updates: ["message"],
        drop_pending_updates: false,
      }),
    });
    const setData = await setResp.json();
    if (!setData.ok) {
      console.error("[telegram-webhook] setWebhook failed:", setData.description);
      return { ok: false, message: setData.description ?? "setWebhook failed" };
    }
    console.log("[telegram-webhook] Webhook configured to:", webhookUrl);
    return { ok: true, message: "Webhook configured successfully ✓", webhook_url: webhookUrl };
  } catch (e: any) {
    return { ok: false, message: e.message ?? "Network error" };
  }
}

serve(async (req) => {
  // Handle CORS preflight — must return 200 immediately
  if (req.method === "OPTIONS") {
    return new Response("ok", { status: 200, headers: corsHeaders });
  }

  // ── GET requests — admin diagnostic endpoints ─────────────────────────────
  if (req.method === "GET") {
    const url = new URL(req.url);
    const action = url.searchParams.get("action");

    if (action === "verify" || action === "get_me") {
      return jsonResponse(await verifyBot());
    }
    if (action === "webhook_status" || action === "get_webhook_info") {
      return jsonResponse(await getWebhookStatus());
    }
    // Default GET — health check
    return jsonResponse({ ok: true, service: "telegram-webhook", bot: `@${EXPECTED_BOT_USERNAME}` });
  }

  if (req.method !== "POST") {
    return new Response("Method not allowed", { status: 405, headers: corsHeaders });
  }

  // ── POST requests ─────────────────────────────────────────────────────────
  let body: any;
  try {
    body = await req.json();
  } catch {
    return new Response("Invalid JSON", { status: 400, headers: corsHeaders });
  }

  // ── Admin actions via POST body (called from Flutter app via Supabase functions.invoke) ──
  const action = body?.action;

  if (action === "verify" || action === "get_me") {
    return jsonResponse(await verifyBot());
  }

  if (action === "webhook_status" || action === "get_webhook_info") {
    return jsonResponse(await getWebhookStatus());
  }

  if (action === "set_webhook" || action === "configure_webhook") {
    const result = await setWebhook();
    return jsonResponse(result);
  }

  if (action === "diagnostics") {
    // Full diagnostics: bot + webhook status
    const [botResult, webhookResult] = await Promise.all([verifyBot(), getWebhookStatus()]);
    return jsonResponse({
      ok: botResult.ok && webhookResult.ok,
      bot: botResult,
      webhook: webhookResult,
    });
  }

  // ── Telegram webhook update (no action field = incoming update from Telegram) ──
  // Validate bot token is available before processing any request
  if (!TELEGRAM_BOT_TOKEN) {
    console.error("[telegram-webhook] TELEGRAM_BOT_TOKEN not set — cannot process updates");
    // Return 200 to Telegram so it doesn't retry
    return new Response(JSON.stringify({ ok: true }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  const update = body;

  console.log("[telegram-webhook] Update received:", JSON.stringify({
    update_id: update?.update_id,
    message_text: update?.message?.text,
    from_id: update?.message?.from?.id,
    chat_id: update?.message?.chat?.id,
  }));

  const message = update?.message;
  if (!message) {
    // Not a message update — return 200 immediately
    return new Response(JSON.stringify({ ok: true }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  const chatId = String(message.chat?.id ?? "");
  const text: string = message.text ?? "";
  const telegramUserId = String(message.from?.id ?? "");
  const telegramUsername: string = message.from?.username ?? "";
  const telegramFirstName: string = message.from?.first_name ?? "";
  const telegramLastName: string = message.from?.last_name ?? "";

  if (!chatId) {
    return new Response(JSON.stringify({ ok: true }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  // ── Handle /start ─────────────────────────────────────────────────────────
  if (text.startsWith("/start")) {
    console.log("[telegram-webhook] /start received from chat_id:", chatId);

    // Parse token — Telegram delivers "/start TOKEN" or "/start" (no token)
    const parts = text.trim().split(/\s+/);
    const connectionToken = parts.length > 1 ? parts[1].trim() : null;

    console.log("[telegram-webhook] Connection token:", connectionToken ? "present" : "absent");

    // ── /start with NO token — plain /start in private chat ──────────────
    if (!connectionToken) {
      console.log("[telegram-webhook] Plain /start — sending working confirmation");
      await sendTelegramMessage(
        chatId,
        `Daily Task Telegram bot is working successfully.\n\n📊 To connect your account and receive KPI reports, open the Daily Task app and go to:\n<b>Profile → Telegram KPI Reports → Connect Telegram</b>`
      );
      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    // ── /start with connection token — employee account linking ──────────
    const now = new Date().toISOString();
    const { data: tokenData, error: tokenError } = await supabase
      .from("telegram_connection_tokens")
      .select("id, employee_id, employee_username, expires_at, used_at")
      .eq("token", connectionToken)
      .is("used_at", null)
      .gt("expires_at", now)
      .single();

    if (tokenError || !tokenData) {
      console.log("[telegram-webhook] Token invalid or expired. tokenError:", tokenError?.message);
      await sendTelegramMessage(
        chatId,
        `❌ <b>Connection Failed</b>\n\nThis Telegram connection link has expired or is invalid. Please return to Daily Task and generate a new connection link.\n\n<b>Profile → Telegram KPI Reports → Connect Telegram</b>`
      );
      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    console.log("[telegram-webhook] Token valid for employee_id:", tokenData.employee_id);

    const employeeId: string = tokenData.employee_id;
    const employeeUsername: string = tokenData.employee_username ?? "";

    // Look up employee in staff_users by id (primary key — reliable)
    const { data: employee, error: empError } = await supabase
      .from("staff_users")
      .select("id, username, full_name, branch, is_active")
      .eq("id", employeeId)
      .single();

    // Fallback: look up by username if id lookup fails
    let resolvedEmployee = employee;
    if ((empError || !employee) && employeeUsername) {
      console.log("[telegram-webhook] id lookup failed, trying username:", employeeUsername);
      const { data: empByUsername } = await supabase
        .from("staff_users")
        .select("id, username, full_name, branch, is_active")
        .eq("username", employeeUsername)
        .single();
      resolvedEmployee = empByUsername;
    }

    if (!resolvedEmployee) {
      console.error("[telegram-webhook] Employee not found for id:", employeeId);
      await sendTelegramMessage(
        chatId,
        `❌ <b>Connection Failed</b>\n\nEmployee account not found. Please contact your administrator.`
      );
      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    console.log("[telegram-webhook] Employee matched:", resolvedEmployee.full_name);

    // Mark token as used — atomic single-use enforcement
    const { error: markUsedError } = await supabase
      .from("telegram_connection_tokens")
      .update({ used_at: now })
      .eq("id", tokenData.id)
      .is("used_at", null);

    if (markUsedError) {
      console.error("[telegram-webhook] Token already used:", markUsedError.message);
      await sendTelegramMessage(
        chatId,
        `❌ <b>Connection Failed</b>\n\nThis connection link has already been used. Please generate a new one from the Daily Task app.`
      );
      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    console.log("[telegram-webhook] Token marked as used. Saving Telegram connection...");

    // Upsert Telegram connection into kpi_telegram_settings
    const { error: upsertError } = await supabase
      .from("kpi_telegram_settings")
      .upsert(
        {
          employee_id: resolvedEmployee.id,
          employee_username: resolvedEmployee.username,
          employee_name: resolvedEmployee.full_name,
          branch: resolvedEmployee.branch,
          telegram_user_id: telegramUserId,
          telegram_username: telegramUsername || null,
          telegram_first_name: telegramFirstName || null,
          telegram_last_name: telegramLastName || null,
          telegram_chat_id: chatId,
          telegram_connected: true,
          telegram_connected_at: now,
          updated_at: now,
        },
        { onConflict: "employee_id" }
      );

    if (upsertError) {
      console.error("[telegram-webhook] DB upsert failed:", upsertError.message);
      await sendTelegramMessage(
        chatId,
        `❌ <b>Connection Failed</b>\n\nFailed to save connection to database. Please try again.`
      );
      return new Response(JSON.stringify({ ok: true }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      });
    }

    console.log("[telegram-webhook] DB update successful for employee:", resolvedEmployee.full_name);

    // Send success confirmation
    const sent = await sendTelegramMessage(
      chatId,
      `✅ <b>Telegram connected successfully to your Daily Task account.</b>\n\n👤 <b>${resolvedEmployee.full_name}</b>\n🏢 Branch: ${resolvedEmployee.branch}\n\nYou will now receive KPI reports via this Telegram account.\n\nManage settings in the Daily Task app:\n<b>Profile → Telegram KPI Reports</b>`
    );

    console.log("[telegram-webhook] Confirmation message sent:", sent);

    return new Response(JSON.stringify({ ok: true }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  // ── Handle /help ──────────────────────────────────────────────────────────
  if (text.startsWith("/help")) {
    await sendTelegramMessage(
      chatId,
      `📊 <b>Daily Task KPI Reports</b>\n\nThis bot delivers your KPI reports directly to Telegram.\n\n<b>Commands:</b>\n/start - Connect your Daily Task account\n/help - Show this help message\n\n<b>To manage settings:</b>\nOpen Daily Task app → Profile → Telegram KPI Reports`
    );
    return new Response(JSON.stringify({ ok: true }), {
      status: 200,
      headers: { "Content-Type": "application/json" },
    });
  }

  // Default response for unrecognized messages
  await sendTelegramMessage(
    chatId,
    `ℹ️ Use /help to see available commands, or open the Daily Task app to manage your KPI report settings.`
  );

  return new Response(JSON.stringify({ ok: true }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });
});
