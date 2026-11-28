// send-kpi-telegram Edge Function
// Sends KPI reports to employees via Telegram Bot API

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const TELEGRAM_BOT_TOKEN = Deno.env.get("TELEGRAM_BOT_TOKEN") ?? "";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SUPABASE_SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const APP_URL = "https://negelebran6360.builtwithrocket.new";
const EXPECTED_BOT_USERNAME = "kpi_reportbot";

const supabase = createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY);

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

async function sendTelegramMessage(chatId: string, text: string): Promise<{ ok: boolean; result?: any; error?: string }> {
  if (!TELEGRAM_BOT_TOKEN) {
    return { ok: false, error: "TELEGRAM_BOT_TOKEN not configured" };
  }
  const url = `https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage`;
  try {
    const response = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        chat_id: chatId,
        text: text,
        parse_mode: "HTML",
        disable_web_page_preview: true,
      }),
    });
    const data = await response.json();
    if (data.ok) {
      return { ok: true, result: data.result };
    } else {
      return { ok: false, error: data.description ?? "Telegram API error" };
    }
  } catch (e: any) {
    return { ok: false, error: e.message ?? "Network error" };
  }
}

function formatKpiMessage(params: {
  employeeName: string;
  staffId: string;
  branch: string;
  reportDate: string;
  kpiData: any;
  isTest?: boolean;
}): string {
  const { employeeName, staffId, branch, reportDate, kpiData, isTest } = params;

  const rating = kpiData?.overall_rating ?? kpiData?.rating ?? "N/A";
  const ratingEmoji = rating === "Excellent" ? "🌟" :
    rating === "Very Good" ? "⭐" :
    rating === "Good" ? "✅" :
    rating === "Fair" ? "⚠️" :
    rating === "Poor" ? "❌" : "📊";

  const lines: string[] = [];

  if (isTest) {
    lines.push(`🔔 <b>Daily Task Telegram Test Message</b>\n`);
  }

  lines.push(`📊 <b>Daily Task — KPI Report</b>`);
  lines.push(`━━━━━━━━━━━━━━━━━━━━`);
  lines.push(`📅 Date: <b>${reportDate}</b>`);
  lines.push(`👤 Employee: <b>${employeeName}</b>`);
  lines.push(`🆔 Staff ID: <b>${staffId}</b>`);
  lines.push(`🏢 Branch: <b>${branch}</b>`);
  lines.push(`━━━━━━━━━━━━━━━━━━━━`);

  if (kpiData) {
    const fields = [
      { key: "deposit", label: "Deposit" },
      { key: "incremental_deposit", label: "Incremental Deposit" },
      { key: "cash_collection", label: "Cash Collection" },
      { key: "customer_base", label: "Customer Base" },
      { key: "a_birr_activation", label: "A-Birr Activation" },
      { key: "a_birr_pro_activation", label: "A-Birr Pro Activation" },
      { key: "atm_card_activation", label: "ATM Card Activation" },
      { key: "biller_activation", label: "Biller Activation" },
      { key: "biller_recruitment", label: "Biller Recruitment" },
      { key: "agent_activation", label: "Agent Activation" },
      { key: "pos_activation", label: "POS Activation" },
      { key: "e_school", label: "E-School" },
      { key: "signature_captured", label: "Signature Captured" },
    ];

    const kpiLines: string[] = [];
    for (const field of fields) {
      const val = kpiData[field.key];
      if (val !== undefined && val !== null && Number(val) !== 0) {
        kpiLines.push(`  • ${field.label}: <b>${val}</b>`);
      }
    }

    if (kpiLines.length > 0) {
      lines.push(`<b>KPI Activities:</b>`);
      lines.push(...kpiLines);
      lines.push(`━━━━━━━━━━━━━━━━━━━━`);
    }
  }

  lines.push(`${ratingEmoji} Overall Rating: <b>${rating}</b>`);
  lines.push(`━━━━━━━━━━━━━━━━━━━━`);
  lines.push(`📱 Full KPI Report: <a href="${APP_URL}">Open Daily Task</a>`);

  return lines.join("\n");
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const body = await req.json();
    const { action, employee_id, employee_username, report_date, frequency, is_test, requester_username, bulk_employee_ids } = body;

    // Verify requester exists and has permission
    if (!requester_username) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { data: requester } = await supabase
      .from("staff_users")
      .select("id, username, full_name, role, branch, is_active")
      .eq("username", requester_username)
      .eq("is_active", true)
      .single();

    if (!requester) {
      return new Response(JSON.stringify({ error: "Requester not found" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const isManagerOrAdmin = ["manager", "super_admin", "director", "area_manager"].includes(requester.role);

    // ── action: test_bot ──────────────────────────────────────────────────────
    // Calls getMe, verifies username is kpi_reportbot, returns "Telegram Bot Connected ✓"
    if (action === "test_bot") {
      if (!isManagerOrAdmin && requester.username !== "hussienh") {
        return new Response(JSON.stringify({ error: "Insufficient permissions" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (!TELEGRAM_BOT_TOKEN) {
        return new Response(
          JSON.stringify({
            ok: false,
            error: "TELEGRAM_BOT_TOKEN not configured. Please add it as a Supabase Edge Function secret.",
          }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
      const getMeUrl = `https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/getMe`;
      const getMeResp = await fetch(getMeUrl);
      const getMeData = await getMeResp.json();

      if (!getMeData.ok) {
        return new Response(
          JSON.stringify({
            ok: false,
            error: getMeData.description ?? "Telegram getMe failed — check TELEGRAM_BOT_TOKEN",
          }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      const returnedUsername: string = getMeData.result?.username ?? "";
      if (returnedUsername !== EXPECTED_BOT_USERNAME) {
        return new Response(
          JSON.stringify({
            ok: false,
            error: `Bot username mismatch: expected @${EXPECTED_BOT_USERNAME} but got @${returnedUsername}. Check TELEGRAM_BOT_TOKEN.`,
          }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      // Username matches — return success with the required display message
      return new Response(
        JSON.stringify({
          ok: true,
          message: "Telegram Bot Connected ✓",
          result: {
            username: returnedUsername,
            first_name: getMeData.result?.first_name ?? "",
            id: getMeData.result?.id,
          },
        }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    // ── action: set_webhook ───────────────────────────────────────────────────
    if (action === "set_webhook") {
      if (!isManagerOrAdmin) {
        return new Response(JSON.stringify({ error: "Insufficient permissions" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const webhookUrl = `${SUPABASE_URL}/functions/v1/telegram-webhook`;
      const setWebhookUrl = `https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/setWebhook`;
      const resp = await fetch(setWebhookUrl, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ url: webhookUrl, allowed_updates: ["message"] }),
      });
      const data = await resp.json();
      if (data.ok) {
        return new Response(JSON.stringify({ ok: true, message: "Webhook configured successfully ✓", webhook_url: webhookUrl }), {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      return new Response(JSON.stringify({ ok: false, error: data.description ?? "setWebhook failed" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ── action: get_webhook_info ──────────────────────────────────────────────
    if (action === "get_webhook_info") {
      if (!isManagerOrAdmin) {
        return new Response(JSON.stringify({ error: "Insufficient permissions" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      const url = `https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/getWebhookInfo`;
      const resp = await fetch(url);
      const data = await resp.json();

      if (data.ok) {
        const webhookUrl: string = data.result?.url ?? "";
        const expectedSuffix = "/functions/v1/telegram-webhook";
        const isHttps = webhookUrl.startsWith("https://");
        const pointsToFunction = webhookUrl.includes(expectedSuffix);

        return new Response(
          JSON.stringify({
            ok: true,
            webhook_url: webhookUrl,
            is_https: isHttps,
            points_to_function: pointsToFunction,
            webhook_configured: webhookUrl !== "",
            webhook_valid: webhookUrl !== "" && isHttps && pointsToFunction,
            pending_update_count: data.result?.pending_update_count ?? 0,
            last_error: data.result?.last_error_message ?? null,
            message: !webhookUrl
              ? "Webhook not configured"
              : !isHttps
              ? "Webhook must use HTTPS"
              : !pointsToFunction
              ? "Webhook does not point to telegram-webhook function"
              : "Webhook configured correctly ✓",
          }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
      return new Response(JSON.stringify({ ok: false, error: data.description ?? "getWebhookInfo failed" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ── action: send_test_message ─────────────────────────────────────────────
    // Sends the exact test text to a connected employee's Telegram chat.
    // Only marks SENT if Telegram API confirms success.
    if (action === "send_test_message") {
      if (!isManagerOrAdmin) {
        return new Response(JSON.stringify({ error: "Insufficient permissions" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }
      if (!employee_id && !employee_username) {
        return new Response(
          JSON.stringify({ ok: false, error: "employee_id or employee_username required" }),
          { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      let settingsQuery = supabase.from("kpi_telegram_settings").select("*");
      if (employee_id) {
        settingsQuery = settingsQuery.eq("employee_id", employee_id);
      } else {
        settingsQuery = settingsQuery.eq("employee_username", employee_username);
      }
      const { data: settings, error: settingsError } = await settingsQuery.single();

      if (settingsError || !settings) {
        return new Response(
          JSON.stringify({ ok: false, error: "Employee Telegram not configured" }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
      if (!settings.telegram_connected || !settings.telegram_chat_id) {
        return new Response(
          JSON.stringify({ ok: false, error: "Employee Telegram not connected" }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }

      const testText = "Daily Task Telegram Test — Connection Successful ✓";
      const sendResult = await sendTelegramMessage(settings.telegram_chat_id, testText);

      if (sendResult.ok) {
        // Log the test delivery as SENT only on Telegram confirmation
        const logId = crypto.randomUUID();
        const now = new Date().toISOString();
        await supabase.from("kpi_telegram_delivery_logs").insert({
          id: logId,
          employee_id: settings.employee_id,
          employee_name: settings.employee_name,
          branch_id: settings.branch,
          report_date: new Date().toISOString().split("T")[0],
          frequency: "test",
          telegram_chat_id: settings.telegram_chat_id,
          delivery_status: "sent",
          telegram_message_id: String(sendResult.result?.message_id ?? ""),
          sent_at: now,
        });
        return new Response(
          JSON.stringify({
            ok: true,
            message: "Test message sent successfully ✓",
            delivery_status: "sent",
          }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      } else {
        // Log as failed
        const logId = crypto.randomUUID();
        await supabase.from("kpi_telegram_delivery_logs").insert({
          id: logId,
          employee_id: settings.employee_id,
          employee_name: settings.employee_name,
          branch_id: settings.branch,
          report_date: new Date().toISOString().split("T")[0],
          frequency: "test",
          telegram_chat_id: settings.telegram_chat_id,
          delivery_status: "failed",
          error_message: sendResult.error ?? "Telegram API error",
        });
        return new Response(
          JSON.stringify({
            ok: false,
            error: sendResult.error ?? "Failed to send test message",
            delivery_status: "failed",
          }),
          { headers: { ...corsHeaders, "Content-Type": "application/json" } }
        );
      }
    }

    // ── action: bulk_send ─────────────────────────────────────────────────────
    if (action === "bulk_send") {
      if (!isManagerOrAdmin) {
        return new Response(JSON.stringify({ error: "Insufficient permissions" }), {
          status: 403,
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const targetDate = report_date ?? new Date().toISOString().split("T")[0];
      const targetFrequency = frequency ?? "daily";

      let query = supabase
        .from("kpi_telegram_settings")
        .select("*")
        .eq("telegram_connected", true)
        .not("telegram_chat_id", "is", null);

      if (bulk_employee_ids && bulk_employee_ids.length > 0) {
        query = query.in("employee_id", bulk_employee_ids);
      }

      if (requester.role === "manager") {
        query = query.eq("branch", requester.branch);
      }

      const { data: eligibleEmployees } = await query;

      const results: any[] = [];
      for (const emp of eligibleEmployees ?? []) {
        const result = await sendKpiToEmployee({
          employeeId: emp.employee_id,
          employeeUsername: emp.employee_username,
          chatId: emp.telegram_chat_id,
          reportDate: targetDate,
          frequency: targetFrequency,
          isTest: false,
        });
        results.push({ employee_id: emp.employee_id, ...result });
      }

      return new Response(JSON.stringify({ ok: true, results }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ── Single employee send ──────────────────────────────────────────────────
    if (!employee_id && !employee_username) {
      return new Response(JSON.stringify({ error: "employee_id or employee_username required" }), {
        status: 400,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    let settingsQuery = supabase.from("kpi_telegram_settings").select("*");
    if (employee_id) {
      settingsQuery = settingsQuery.eq("employee_id", employee_id);
    } else {
      settingsQuery = settingsQuery.eq("employee_username", employee_username);
    }

    const { data: settings, error: settingsError } = await settingsQuery.single();

    if (settingsError || !settings) {
      return new Response(JSON.stringify({ ok: false, error: "Employee Telegram not configured" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (!settings.telegram_connected || !settings.telegram_chat_id) {
      return new Response(JSON.stringify({ ok: false, error: "Employee Telegram not connected" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    if (requester.role === "manager" && settings.branch !== requester.branch) {
      return new Response(JSON.stringify({ error: "Access denied: employee not in your branch" }), {
        status: 403,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const targetDate = report_date ?? new Date().toISOString().split("T")[0];
    const targetFrequency = frequency ?? "daily";

    const result = await sendKpiToEmployee({
      employeeId: settings.employee_id,
      employeeUsername: settings.employee_username,
      chatId: settings.telegram_chat_id,
      reportDate: targetDate,
      frequency: targetFrequency,
      isTest: is_test ?? false,
    });

    return new Response(JSON.stringify(result), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (e: any) {
    console.error("send-kpi-telegram error:", e);
    return new Response(JSON.stringify({ ok: false, error: e.message ?? "Internal error" }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});

async function sendKpiToEmployee(params: {
  employeeId: string;
  employeeUsername: string;
  chatId: string;
  reportDate: string;
  frequency: string;
  isTest: boolean;
}): Promise<{ ok: boolean; message_id?: string; error?: string }> {
  const { employeeId, employeeUsername, chatId, reportDate, frequency, isTest } = params;

  if (!isTest) {
    const { data: existing } = await supabase
      .from("kpi_telegram_delivery_logs")
      .select("id, delivery_status")
      .eq("employee_id", employeeId)
      .eq("report_date", reportDate)
      .eq("frequency", frequency)
      .in("delivery_status", ["sent", "pending"])
      .single();

    if (existing) {
      return { ok: false, error: "Report already sent for this date and frequency" };
    }
  }

  const { data: employee } = await supabase
    .from("staff_users")
    .select("id, username, full_name, branch, staff_id")
    .eq("username", employeeUsername)
    .single();

  if (!employee) {
    return { ok: false, error: "Employee not found" };
  }

  const { data: creds } = await supabase
    .from("employee_credentials")
    .select("staff_id")
    .eq("username", employeeUsername)
    .single();

  const staffId = creds?.staff_id ?? employee.staff_id ?? "N/A";

  const { data: activityLogs } = await supabase
    .from("activity_logs")
    .select("*")
    .eq("username", employeeUsername)
    .eq("date", reportDate)
    .order("created_at", { ascending: false })
    .limit(1);

  const kpiData = activityLogs?.[0] ?? null;

  const logId = crypto.randomUUID();
  if (!isTest) {
    await supabase.from("kpi_telegram_delivery_logs").insert({
      id: logId,
      employee_id: employeeId,
      employee_name: employee.full_name,
      branch_id: employee.branch,
      report_date: reportDate,
      frequency: frequency,
      telegram_chat_id: chatId,
      delivery_status: "pending",
    });
  }

  const message = formatKpiMessage({
    employeeName: employee.full_name,
    staffId: staffId,
    branch: employee.branch,
    reportDate: reportDate,
    kpiData: kpiData,
    isTest: isTest,
  });

  const sendResult = await sendTelegramMessage(chatId, message);

  if (!isTest) {
    if (sendResult.ok) {
      const messageId = String(sendResult.result?.message_id ?? "");
      await supabase
        .from("kpi_telegram_delivery_logs")
        .update({
          delivery_status: "sent",
          telegram_message_id: messageId,
          sent_at: new Date().toISOString(),
        })
        .eq("id", logId);

      await supabase
        .from("kpi_telegram_settings")
        .update({
          last_sent_at: new Date().toISOString(),
          last_delivery_status: "sent",
          updated_at: new Date().toISOString(),
        })
        .eq("employee_id", employeeId);
    } else {
      await supabase
        .from("kpi_telegram_delivery_logs")
        .update({
          delivery_status: "failed",
          error_message: sendResult.error ?? "Unknown error",
          retry_count: 1,
        })
        .eq("id", logId);

      await supabase
        .from("kpi_telegram_settings")
        .update({
          last_delivery_status: "failed",
          updated_at: new Date().toISOString(),
        })
        .eq("employee_id", employeeId);
    }
  }

  return sendResult.ok
    ? { ok: true, message_id: String(sendResult.result?.message_id ?? "") }
    : { ok: false, error: sendResult.error };
}
