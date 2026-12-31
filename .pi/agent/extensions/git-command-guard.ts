// Guards git commands the agent runs through bash:
// - Asks the user before any command that stages, commits or pushes
//   (add, stage, rm, mv, commit, push), and blocks it when no one can
//   answer (print and RPC modes). A command too tall for the pane is shortened there, so that
//   the answers stay on screen; the whole command still runs.
// - One answer allows staging and committing for the rest of that session. Everything else, and
//   `--amend`, is asked every time.
// - Blocks git commands that skip the repository's hooks (--no-verify,
//   commit -n, -c core.hooksPath=...), so the agent fixes a failing hook
//   instead. Quoted text, such as a commit message, does not count.
// - Sets GIT_EDITOR and GIT_SEQUENCE_EDITOR to `true`, so git never opens
//   an editor that would hang the command.
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const GIT_ENVIRONMENT = "export GIT_EDITOR=true GIT_SEQUENCE_EDITOR=true GIT_MERGE_AUTOEDIT=no\n";

// `git`, any global options (-C dir, -c key=value, --git-dir=...), then the subcommand.
const GIT_SUBCOMMAND =
  /(?:^|[\s;&|(`])git((?:\s+(?:-C|-c|--git-dir|--work-tree|--namespace)\s+\S+|\s+--?[\w-]+(?:=\S+)?)*)\s+([a-z][\w-]*)/g;

const APPROVAL_SUBCOMMANDS = new Set(["add", "stage", "rm", "mv", "commit", "push"]);
const SESSION_SUBCOMMANDS = new Set(["add", "stage", "commit"]);

const YES = "Yes";
const YES_FOR_SESSION = "Yes, and allow add and commit for this session";
const NO = "No";

/** Subcommands in the command that need the user's approval, in order. */
export function subcommandsNeedingApproval(command: string): string[] {
  const found: string[] = [];
  for (const match of command.matchAll(GIT_SUBCOMMAND)) {
    const subcommand = match[2];
    if (subcommand !== undefined && APPROVAL_SUBCOMMANDS.has(subcommand) && !found.includes(subcommand)) {
      found.push(subcommand);
    }
  }
  return found;
}

// Hook-skip check. Same rules as ~/.agents/bin/git-skips-hooks (Claude Code, OpenCode); keep in
// step, test cases in ~/.agents/bin/git-skips-hooks.cases. Only real git invocations count:
// quoted text is dropped first, so a commit message or an echo that mentions the flag passes.
const QUOTED = /'[^']*'|"(?:\\.|[^"\\])*"/g;
const SEPARATORS = /\|\||&&|[;&|\n]|\$\(|`|\)/;
const WRAPPERS = new Set(["env", "command", "exec", "sudo", "nohup", "time", "xargs", "noglob"]);
const ASSIGNMENT = /^[A-Za-z_][A-Za-z0-9_]*=/;
const GLOBAL_WITH_VALUE = new Set(["-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"]);

/** Why the command skips git hooks (--no-verify, commit -n, -c core.hooksPath=...), or null. */
export function hookSkipReason(command: string): string | null {
  for (const segment of command.replace(QUOTED, " Q ").split(SEPARATORS)) {
    const tokens = segment.split(/\s+/).filter(Boolean);
    let i = 0;
    while (i < tokens.length && (ASSIGNMENT.test(tokens[i]!) || WRAPPERS.has(tokens[i]!))) i++;
    const program = tokens[i];
    if (program === undefined || !(program === "git" || program.endsWith("/git"))) continue;
    i++;
    while (i < tokens.length && tokens[i]!.startsWith("-")) {
      let option = tokens[i]!;
      let value: string | undefined;
      if (GLOBAL_WITH_VALUE.has(option) && i + 1 < tokens.length) value = tokens[++i];
      else if (option.includes("=")) [option, value] = [option.slice(0, option.indexOf("=")), option.slice(option.indexOf("=") + 1)];
      if (option === "-c" && value?.toLowerCase().startsWith("core.hookspath=")) {
        return "git -c core.hooksPath=... skips the repository's git hooks";
      }
      i++;
    }
    const subcommand = tokens[i];
    if (subcommand === undefined) continue;
    const rest = tokens.slice(i + 1);
    if (rest.includes("--no-verify")) return `git ${subcommand} --no-verify skips the repository's git hooks`;
    if (subcommand === "commit" && rest.some((token) => /^-[A-Za-z]*n[A-Za-z]*$/.test(token))) {
      return "git commit -n (--no-verify) skips the repository's git hooks";
    }
  }
  return null;
}

// Rows pi draws besides the command: the call's row, the title, the three answers, their hint, the
// rules, the input box and the status lines.
const ROWS_AROUND = 19;
const LEAST_ROWS = 6;

/**
 * The command as the approval shows it. pi's dialog does not scroll: a command taller than the pane
 * pushes Yes and No off the screen. One that does not fit keeps its first line, every line that
 * stages, commits or pushes, and its last, then as many others from the top as there is room for, and counts what
 * it hides.
 */
export function fitCommand(command: string, columns: number, rows: number): string {
  const width = Math.max(20, columns - 2);
  const room = Math.max(LEAST_ROWS, rows - ROWS_AROUND);
  const cells = (text: string) => [...text].reduce((sum, char) => sum + ((char.codePointAt(0) ?? 0) >= 0x1100 ? 2 : 1), 0);
  const height = (line: string) => Math.max(1, Math.ceil(cells(line) / width));
  const lines = command.split("\n");
  if (lines.reduce((sum, line) => sum + height(line), 0) <= room) return command;

  // no line takes more than a third of the room, so one cannot crowd out the others
  const most = Math.max(2, Math.floor(room / 3)) * width;
  const short = lines.map((line) => {
    if (cells(line) <= most) return line;
    const chars = [...line];
    const half = Math.max(4, Math.floor((most - 40) / 2 / (cells(line) / chars.length)));
    return `${chars.slice(0, half).join("")} … ${chars.length - 2 * half} characters hidden … ${chars.slice(-half).join("")}`;
  });
  const isGit = lines.map((line) => subcommandsNeedingApproval(line).length > 0);
  const render = (kept: Set<number>): string[] => {
    const out: string[] = [];
    for (let i = 0; i < lines.length; ) {
      if (kept.has(i)) {
        out.push(short[i++]!);
        continue;
      }
      let hidden = 0;
      let git = 0;
      for (; i < lines.length && !kept.has(i); i++) {
        hidden++;
        if (isGit[i]) git++;
      }
      out.push(`… ${hidden} ${hidden === 1 ? "line" : "lines"} hidden${git ? `, ${git} of them git` : ""} …`);
    }
    return out;
  };
  let kept = new Set<number>();
  const all = [...lines.keys()];
  const byNeed = [0, ...all.filter((i) => isGit[i]), lines.length - 1, ...all];
  for (const i of byNeed) {
    const next = new Set(kept).add(i);
    if (render(next).reduce((sum, line) => sum + height(line), 0) <= room) kept = next;
  }
  return render(kept).join("\n");
}

function isShellTool(toolName: string): boolean {
  return /(^|__)bash$/.test(toolName);
}

export default function (pi: ExtensionAPI) {
  let allowedSession: string | undefined;

  pi.on("tool_call", async (event, ctx) => {
    if (!isShellTool(event.toolName)) return undefined;
    const input = event.input as { command?: unknown };
    if (typeof input.command !== "string" || !/\bgit\b/.test(input.command)) return undefined;
    const command = input.command;

    const skip = hookSkipReason(command);
    if (skip) {
      return { block: true, reason: `BLOCKED: ${skip}. Fix what the hook reports, or ask the user.` };
    }

    const subcommands = subcommandsNeedingApproval(command);
    if (subcommands.length > 0) {
      const summary = subcommands.map((name) => `git ${name}`).join(", ");
      if (ctx.mode !== "tui") {
        return { block: true, reason: `BLOCKED: ${summary} needs the user's approval, and no one can answer here.` };
      }
      const session = ctx.sessionManager.getSessionId();
      const canAllowSession =
        subcommands.every((name) => SESSION_SUBCOMMANDS.has(name)) && !/--amend\b/.test(command.replace(QUOTED, " "));
      if (!canAllowSession || allowedSession !== session) {
        const shown = fitCommand(command, process.stdout.columns ?? 80, process.stdout.rows ?? 40);
        const answers = canAllowSession ? [YES, YES_FOR_SESSION, NO] : [YES, NO];
        const answer = await ctx.ui.select(`Allow ${summary}?\n${shown}`, answers, { blockedKind: "permission" });
        if (answer !== YES && answer !== YES_FOR_SESSION) {
          return { block: true, reason: `BLOCKED: the user declined ${summary}. Ask before trying again.` };
        }
        if (answer === YES_FOR_SESSION) allowedSession = session;
      }
    }

    input.command = GIT_ENVIRONMENT + command;
    return undefined;
  });
}
