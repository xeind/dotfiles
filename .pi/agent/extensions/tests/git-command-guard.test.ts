import assert from "node:assert/strict";
import { test } from "node:test";
import guard, { fitCommand, hookSkipReason, subcommandsNeedingApproval } from "../git-command-guard.ts";

test("finds subcommands that stage, commit or push", () => {
  assert.deepEqual(subcommandsNeedingApproval("git add -- a.ts && git commit -m x"), ["add", "commit"]);
  assert.deepEqual(subcommandsNeedingApproval("git -C ~/.dotfiles push origin main"), ["push"]);
  assert.deepEqual(subcommandsNeedingApproval("git -c user.name=x commit --amend"), ["commit"]);
  assert.deepEqual(subcommandsNeedingApproval("cd repo; git rm old.ts"), ["rm"]);
  assert.deepEqual(subcommandsNeedingApproval("git --no-pager stage a"), ["stage"]);
});

test("lets read-only git commands through", () => {
  for (const command of [
    "git status -sb",
    "git log --oneline -5",
    "git diff -- a.ts",
    "git -C repo show HEAD",
    "git fetch origin",
    "legit commit",
  ]) {
    assert.deepEqual(subcommandsNeedingApproval(command), [], command);
  }
});

// Same cases as ~/.agents/bin/git-skips-hooks.cases (Claude Code and OpenCode use that checker).
test("blocks git invocations that skip hooks", () => {
  for (const command of [
    'git commit --no-verify -m "wip"',
    "git push --no-verify",
    'git -C ~/repo commit -n -m "x"',
    'git commit -nm "x"',
    "cd repo && git commit --no-verify",
    "GIT_EDITOR=true git commit --no-verify",
    "git -c core.hooksPath=/dev/null commit -m x",
    "git merge --no-verify feature",
  ]) {
    assert.notEqual(hookSkipReason(command), null, command);
  }
});

test("ignores the flag outside a git invocation or inside quotes", () => {
  for (const command of [
    'echo "never use --no-verify with git"',
    'git commit -m "explain why --no-verify is banned"',
    "printf 'git commit --no-verify\\n' > notes.txt",
    "git push -n",
    'git commit -m "add n flag"',
    "git log --oneline -n 5",
    "grep -rn -- --no-verify . && git status",
    "npm publish --no-verify",
    "git status",
  ]) {
    assert.equal(hookSkipReason(command), null, command);
  }
});

/** Rows the text takes in a pane of `columns`, one cell of padding on each side. */
const rowsOf = (text: string, columns: number) =>
  text.split("\n").reduce((sum, line) => sum + Math.max(1, Math.ceil([...line].length / (columns - 2))), 0);

const LONG = [
  "cd ~/app; cat > /tmp/m.txt <<'E'",
  ...Array.from({ length: 40 }, (_, i) => `message line ${i}`),
  "E",
  "git add src && git commit -q -F /tmp/m.txt",
  ...Array.from({ length: 10 }, (_, i) => `step ${i}`),
  "git -C ~/other push origin main",
  "echo done",
].join("\n");

test("a command that fits is shown as it is", () => {
  for (const command of ["git add a.ts", "git commit -m 'one\n\ntwo'"]) assert.equal(fitCommand(command, 100, 45), command);
});

test("a long command leaves room for Yes and No, keeps every line that stages, commits or pushes, and counts the rest", () => {
  for (const columns of [44, 80, 104, 207]) {
    for (const rows of [24, 40, 57, 80]) {
      const shown = fitCommand(LONG, columns, rows);
      const at = `${columns}x${rows}\n${shown}`;
      assert.ok(rowsOf(shown, columns) <= Math.max(6, rows - 18), at);
      if (shown === LONG) continue;
      const lines = shown.split("\n");
      assert.ok(lines[0]?.startsWith("cd ~/app"), at);
      assert.ok(shown.includes("git add src && git commit -q -F /tmp/m.txt"), at);
      assert.ok(shown.includes("git -C ~/other push origin main"), at);
      assert.equal(lines.at(-1), "echo done", at);
      const hidden = [...shown.matchAll(/^… (\d+) lines? hidden …$/gm)].reduce((sum, m) => sum + Number(m[1]), 0);
      assert.equal(hidden + lines.filter((l) => !l.startsWith("… ")).length, LONG.split("\n").length, at);
    }
  }
});

test("a very long line keeps its start and its end and says how much it hides", () => {
  const command = `git add ${"source/file.ts ".repeat(400)}&& git push --force`;
  const shown = fitCommand(command, 80, 40);
  assert.ok(rowsOf(shown, 80) <= 22, shown);
  assert.match(shown, /^git add source.* … \d+ characters hidden … .*git push --force$/s);
});

test("more git lines than fit are counted as such", () => {
  const shown = fitCommand(Array.from({ length: 60 }, (_, i) => `git add file${i}`).join("\n"), 80, 40);
  assert.ok(rowsOf(shown, 80) <= 22, shown);
  assert.match(shown, /hidden, \d+ of them git …/);
});

/** One loaded guard. `run` sends it a command and reports the answers it offered, if it asked. */
function loadGuard(mode = "tui") {
  let handler: ((event: unknown, ctx: unknown) => Promise<{ block?: boolean; reason?: string } | undefined>) | undefined;
  guard({ on: (_name: string, given: typeof handler) => { handler = given; } } as never);
  return async (command: string, answer: string | undefined = "Yes", session = "one") => {
    let offered: string[] | undefined;
    const select = async (_title: string, answers: string[]) => { offered = answers; return answer; };
    const ctx = { mode, ui: { select }, sessionManager: { getSessionId: () => session } };
    const result = await handler!({ toolName: "bash", input: { command } }, ctx);
    return { asked: offered !== undefined, offered, blocked: result?.block === true };
  };
}

const FOR_SESSION = "Yes, and allow add and commit for this session";

test("asks only where a person sees the dialog; a background agent is refused at once", async () => {
  for (const [mode, asked] of [["tui", true], ["rpc", false], ["print", false]] as const) {
    const result = await loadGuard(mode)("git add a.ts");
    assert.deepEqual([result.asked, result.blocked], [asked, !asked], mode);
  }
});

test("a plain yes is for one command; no and a closed dialog block it", async () => {
  const run = loadGuard();
  assert.equal((await run("git commit -m x")).blocked, false);
  assert.equal((await run("git commit -m x", "No")).blocked, true);
  assert.equal((await run("git commit -m x", "")).blocked, true);
  assert.equal((await run("git commit -m x")).asked, true);
});

test("allowing the session stops the questions for add and commit only", async () => {
  const run = loadGuard();
  assert.equal((await run("git add a.ts", FOR_SESSION)).blocked, false);
  for (const command of ["git commit -m x", "git stage a", "git -C ~/r add b && git commit -m 'about --amend'"]) {
    const result = await run(command);
    assert.deepEqual([result.asked, result.blocked], [false, false], command);
  }
  for (const command of ["git push", "git add a && git push", "git rm a", "git mv a b", "git commit --amend"]) {
    const result = await run(command);
    assert.deepEqual(result.offered, ["Yes", "No"], command);
  }
  const skipped = await run("git commit --no-verify -m x");
  assert.deepEqual([skipped.asked, skipped.blocked], [false, true]);
});

test("another session asks again", async () => {
  const run = loadGuard();
  await run("git add a", FOR_SESSION, "one");
  assert.equal((await run("git add a", "Yes", "two")).asked, true);
});
