// Reports Pi's state to Rex as a program status (OSC 7501), so Rex shows it
// working, blocked or done. `msg` carries the current tool, the question or
// the last reply line; `title` carries the session name. Mirrors
// herdr-agent-state.ts beside it, which does the same for herdr.
// @ts-nocheck
import { mkdirSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { basename, join } from "node:path";

// rex-pack shows each session's model and context fill from this folder:
// one file per session, named by its ID, removed when pi exits.
const CONTEXT_DIR = join(homedir(), ".cache", "rex-pack", "pi");
const SESSION_ID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

function contextFile(ctx) {
  const id = ctx?.sessionManager?.getSessionId?.();
  return SESSION_ID.test(id ?? "") ? join(CONTEXT_DIR, `${id}.json`) : undefined;
}

// A failed write leaves the last reading; the status report must not break.
function writeContext(ctx, model = ctx?.model) {
  const file = contextFile(ctx);
  if (!file || !model) return;
  const usage = ctx.getContextUsage?.();
  const reading = {
    model: model.name || model.id,
    tokens: usage?.tokens ?? null,
    window: usage?.contextWindow ?? null,
    percent: usage?.percent ?? null,
  };
  try {
    mkdirSync(CONTEXT_DIR, { recursive: true });
    writeFileSync(`${file}.tmp`, JSON.stringify(reading));
    renameSync(`${file}.tmp`, file);
  } catch {}
}

const MESSAGE_BYTES = 200;
const TITLE_BYTES = 100;
// Pi reports its own status right after the extension handlers of the same
// event, which would replace ours. Waiting lets ours land last.
const SETTLE_MS = 50;

// One line of at most maxBytes UTF-8 bytes. The protocol drops a report whose
// text holds a control character.
function oneLine(text, maxBytes) {
  const line = String(text ?? "")
    .replace(/[\u0000-\u001f\u007f-\u009f]/g, " ")
    .replace(/\s+/g, " ")
    .trim();
  if (Buffer.byteLength(line) <= maxBytes) return line;
  let out = "";
  for (const char of line) {
    if (Buffer.byteLength(out + char) > maxBytes - 3) break;
    out += char;
  }
  return `${out}…`;
}

// "edit panel.js", "bash npm test", "grep TODO".
function summarize(name, args) {
  const path = typeof args?.path === "string" ? basename(args.path) : undefined;
  const target = args?.command ?? args?.pattern ?? args?.query ?? args?.url ?? path;
  return typeof target === "string" ? `${name} ${target}` : name;
}

function lastLine(message) {
  const text = message.content
    .filter((part) => part.type === "text")
    .map((part) => part.text)
    .join("\n");
  return text.split(/\r?\n/).reverse().find((line) => line.trim());
}

function encode({ state, kind, msg, title }) {
  const pairs = [`state=${state}`];
  if (kind) pairs.push(`kind=${kind}`);
  pairs.push("app=pi");
  const text = oneLine(msg, MESSAGE_BYTES);
  if (text) pairs.push(`msg=${Buffer.from(text).toString("base64")}`);
  const name = oneLine(title, TITLE_BYTES);
  if (name) pairs.push(`title=${Buffer.from(name).toString("base64")}`);
  return `\x1b]7501;${pairs.join(":")}\x1b\\`;
}

export default function (pi) {
  if (!process.env.REX_BLOCK) return;

  let root = false;
  let active = false;
  let ran = false;
  let blocked = 0;
  let blockedLabel;
  let prompts = 0;
  let promptKind;
  let promptTitle;
  let name;
  let reply;
  // The error the last response ended on, such as "Prompt is too long".
  let failure;
  let scheduled = false;
  // Tool calls in flight by id, oldest first. Calls run in parallel, so the
  // newest one names the current work.
  const tools = new Map();
  const questions = new Map();

  function snapshot() {
    const title = name;
    if (blocked + prompts > 0) {
      const kind = promptKind === "confirm" ? "permission" : "question";
      const msg = [...questions.values()].at(-1) ?? promptTitle ?? blockedLabel;
      return { state: "blocked", kind, msg, title };
    }
    if (active) return { state: "working", msg: [...tools.values()].at(-1), title };
    if (failure) return { state: "error", msg: failure, title };
    // Before the first run the status is idle, so a rename does not read as finished work.
    return ran ? { state: "done", msg: reply, title } : { state: "idle", title };
  }

  // Coalesce bursts into one write of the latest snapshot. Pi's own terminal
  // is stdout, so no helper process and no tty search are needed.
  function publish() {
    if (!root || scheduled) return;
    scheduled = true;
    setTimeout(() => {
      scheduled = false;
      process.stdout.write(encode(snapshot()));
    }, SETTLE_MS);
  }

  pi.on("session_start", (_event, ctx) => {
    // TUI only: the other modes have no terminal for Rex to show.
    root = ctx?.mode === "tui";
    name = ctx?.sessionManager?.getSessionName?.();
    if (root) writeContext(ctx);
  });

  pi.on("model_select", (event, ctx) => {
    if (root) writeContext(ctx, event.model);
  });

  pi.on("turn_end", (_event, ctx) => {
    if (root) writeContext(ctx);
  });

  pi.on("session_shutdown", (_event, ctx) => {
    const file = root && contextFile(ctx);
    if (file) rmSync(file, { force: true });
  });

  pi.on("session_info_changed", (event) => {
    name = event.name;
    publish();
  });

  pi.on("agent_start", (_event, ctx) => {
    if (!root) return;
    active = true;
    ran = true;
    reply = undefined;
    failure = undefined;
    tools.clear();
    name = ctx?.sessionManager?.getSessionName?.();
    publish();
  });

  pi.on("tool_execution_start", (event) => {
    tools.set(event.toolCallId, summarize(event.toolName, event.args));
    // pi-ask shows its form through ctx.ui.custom, which carries no title.
    if (event.toolName === "ask_user") {
      const asked = event.args?.questions?.[0]?.prompt ?? event.args?.title;
      if (asked) questions.set(event.toolCallId, asked);
    }
    publish();
  });

  pi.on("tool_execution_end", (event) => {
    tools.delete(event.toolCallId);
    questions.delete(event.toolCallId);
    publish();
  });

  pi.on("message_end", (event) => {
    if (event.message.role !== "assistant") return;
    reply = lastLine(event.message) ?? reply;
    failure = event.message.stopReason === "error" ? event.message.errorMessage || "failed" : undefined;
  });

  // Compaction clears the way after "Prompt is too long".
  pi.on("session_compact", () => {
    failure = undefined;
    publish();
  });

  pi.on("ui_prompt_start", (event) => {
    prompts += 1;
    promptKind = event.kind;
    promptTitle = event.title;
    publish();
  });

  pi.on("ui_prompt_end", () => {
    prompts = Math.max(0, prompts - 1);
    publish();
  });

  pi.on("agent_settled", (_event, ctx) => {
    if (!root || ctx?.isIdle?.() !== true) return;
    active = false;
    publish();
  });

  // Extensions such as pi-ask announce waiting on the user on this event.
  pi.events.on("herdr:blocked", (data) => {
    if (!root) return;
    blocked = data?.active ? blocked + 1 : Math.max(0, blocked - 1);
    blockedLabel = data?.active ? data.label : undefined;
    publish();
  });
}
