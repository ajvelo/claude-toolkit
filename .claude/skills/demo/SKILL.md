---
name: demo
description: Record a presentation-grade .webm screen capture of a browser UI flow with Playwright — visible cursor, click ripples and step captions
when_to_use: User asks to record a demo, screen capture or walkthrough video of a browser UI flow.
argument-hint: "<flow description, e.g. 'log in, open /settings and toggle dark mode'> [--fast]"
---

## Demo recorder

**Input:** $ARGUMENTS — a free-text description of the UI flow to record.

Demos are watched by people who didn't write the code, so default to
**presentation-grade** output:

- A red cursor circle that follows the mouse, so viewers see where the next click lands.
- A ripple on every click.
- A caption banner at the top describing the current step.
- Deliberate but not sluggish motion (`slowMo: 180` plus short pauses around each click).
- After a save/create that adds a row or card, scroll it into view and hold ~2 s.

`--fast` skips the overlay and pauses for a quick engineering recording.

## Procedure

1. **Resolve the target.** URL, which app, and whether its dev server is
   running. If unclear, ask once via `AskUserQuestion`.
2. **Resolve Playwright.** Prefer the install of the project that owns the
   flow (`node_modules/playwright` or the pnpm store path); fall back to
   `npx playwright@latest`. If the project ships no downloaded browsers,
   launch system Chrome with `chromium.launch({ channel: "chrome" })`.
   Video recording needs Playwright's ffmpeg: `node <playwright>/cli.js install ffmpeg`.
3. **Output directory.** `$DEMO_DIR`, else `demos/` under the OS temp dir (`os.tmpdir()`) — nowhere else.
4. **Write the script** to `${TMPDIR:-/tmp}/demo-<slug>.mjs` from the
   [template](#script-template). Keep the `setupDemoOverlay`, `demoClick`,
   `demoFill`, `demoCaption` and `demoRevealNew` helpers.
5. **Wait on state, not time.** Each step waits for its post-state
   (`locator.waitFor({ state: "visible" })`). The helpers add the viewer
   pauses; don't stack extra `waitForTimeout` calls unless a state must linger.
6. **Use strict-mode-safe selectors.** Playwright throws when a locator
   matches several elements; narrow by role + name, a `data-*` attribute or
   a scope (`main button:has-text("New")`).
7. **Run** `node "${TMPDIR:-/tmp}/demo-<slug>.mjs"`. If it errors, fix and re-run.
8. **Check the video, don't assume it.** A broken overlay is invisible in the
   exit code. Sample frames and look at them, then delete the frames:
   ```bash
   mkdir -p "${TMPDIR:-/tmp}/frames"
   ffmpeg -v warning -i <video>.webm -vf "fps=1/4,scale=1000:-1" "${TMPDIR:-/tmp}/frames/f_%02d.png"
   ```
9. **Report** the path, size and rough duration.

## Rules

- **Never** put passwords, tokens or personal data in the prompt, the script or the frames — demos get shared.
- **Never** post the video to a third-party file host. The user uploads it where it belongs (e.g. drag-and-drop into the PR on GitHub).
- **Clean up** what the demo creates through the same flow (create → … → delete) so it can be re-run. If something can't be deleted from the UI, say so.
- **Never** record against production data unless the user asks for it explicitly.
- Prefer headless. Use headed only when asked.

## Common obstacles

- **Auth.** Set the session cookie on the context before the first
  navigation (`context.addCookies([...])`). For a local HTTPS dev host
  (`*.localhost` behind a proxy), set the cookie's `domain` to that host and
  pass `ignoreHTTPSErrors: true` to `newContext`.
- **First-run dialogs** (welcome tours, cookie banners) swallow clicks
  ("intercepts pointer events") and can set `aria-hidden` on the whole app, so
  `getByRole`/`getByText` find nothing. They often mount after `load`, so
  wait for the dialog to be visible, then dismiss it (button or Escape) and
  wait for it to detach — after every navigation, not just the first.
- **Dev-only chrome.** Hide environment/branch banners and toast containers
  with an injected style so the video doesn't show stale or misleading labels.
  A dev server's branch banner reflects the branch it *started* on.
- **Stay on leaf routes** when switching tabs, so the router doesn't re-match
  the layout and flash.

## Script template

```js
import playwright from "<resolved playwright path>";
import { mkdirSync, readdirSync, statSync, renameSync, unlinkSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const { chromium } = playwright;

const SLUG = "<derived from prompt>";
const VIDEO_DIR = process.env.DEMO_DIR ?? join(tmpdir(), "demos");
const FINAL_NAME = `${Date.now()}-${SLUG}.webm`;
const VIEWPORT = { width: 1280, height: 800 };

mkdirSync(VIDEO_DIR, { recursive: true });

async function setupDemoOverlay(context) {
    await context.addInitScript(() => {
        if (window.__demo_overlay_installed) return;
        window.__demo_overlay_installed = true;

        const ensureMounted = () => {
            if (!document.body) return false;
            if (document.getElementById("__demo_cursor")) return true;

            const style = document.createElement("style");
            style.textContent = `
                #__demo_cursor {
                    position: fixed; width: 22px; height: 22px;
                    border: 3px solid #ff3b30; border-radius: 50%;
                    pointer-events: none; z-index: 2147483646;
                    transform: translate(-50%, -50%);
                    transition: left 80ms ease-out, top 80ms ease-out;
                    box-shadow: 0 0 12px rgba(255, 59, 48, 0.75);
                    background: rgba(255, 59, 48, 0.15);
                }
                #__demo_caption {
                    position: fixed; top: 16px; left: 50%; transform: translateX(-50%);
                    background: rgba(20, 20, 20, 0.92); color: #fff;
                    font: 600 14px/1.4 -apple-system, system-ui, sans-serif;
                    padding: 10px 18px; border-radius: 999px;
                    pointer-events: none; z-index: 2147483647;
                    max-width: 80vw; text-align: center;
                    opacity: 0; transition: opacity 200ms ease;
                }
                #__demo_caption.show { opacity: 1; }
                @keyframes __demo_ripple {
                    0%   { width: 22px; height: 22px; opacity: 0.9; }
                    100% { width: 140px; height: 140px; opacity: 0; }
                }
                .__demo_ripple {
                    position: fixed; border: 3px solid #ff3b30; border-radius: 50%;
                    pointer-events: none; z-index: 2147483645;
                    transform: translate(-50%, -50%);
                    animation: __demo_ripple 650ms ease-out forwards;
                }
            `;
            document.head.appendChild(style);

            const cursor = document.createElement("div");
            cursor.id = "__demo_cursor";
            document.body.appendChild(cursor);

            const caption = document.createElement("div");
            caption.id = "__demo_caption";
            document.body.appendChild(caption);

            document.addEventListener("mousemove", (e) => {
                cursor.style.left = e.clientX + "px";
                cursor.style.top = e.clientY + "px";
            }, { capture: true });

            document.addEventListener("click", (e) => {
                const ripple = document.createElement("div");
                ripple.className = "__demo_ripple";
                ripple.style.left = e.clientX + "px";
                ripple.style.top = e.clientY + "px";
                document.body.appendChild(ripple);
                setTimeout(() => ripple.remove(), 700);
            }, { capture: true });

            window.__demo_setCaption = (text) => {
                if (!text) return caption.classList.remove("show");
                caption.textContent = text;
                caption.classList.add("show");
            };
            return true;
        };

        // Init scripts run before <body> exists, and hydration can strip injected nodes: poll.
        ensureMounted();
        setInterval(ensureMounted, 300);
    });
}

async function demoCaption(page, text, holdMs = 600) {
    await page.evaluate((t) => window.__demo_setCaption?.(t), text);
    if (holdMs > 0) await page.waitForTimeout(holdMs);
}

async function demoClick(page, locator, { hoverMs = 220, postMs = 280 } = {}) {
    await locator.scrollIntoViewIfNeeded();
    await locator.hover();
    await page.waitForTimeout(hoverMs);
    await locator.click();
    await page.waitForTimeout(postMs);
}

async function demoFill(page, locator, value, { delay = 35, postMs = 220 } = {}) {
    await locator.scrollIntoViewIfNeeded();
    await locator.click();
    await locator.fill("");
    await locator.pressSequentially(value, { delay });
    await page.waitForTimeout(postMs);
}

async function demoRevealNew(page, locator, captionText, holdMs = 2200) {
    await page.locator("[role=dialog]").first().waitFor({ state: "detached", timeout: 8000 }).catch(() => {});
    await locator.waitFor({ state: "visible", timeout: 8000 });
    await locator.scrollIntoViewIfNeeded();
    await demoCaption(page, captionText, holdMs);
}

const browser = await chromium.launch({ headless: true, slowMo: 180 });
const context = await browser.newContext({
    viewport: VIEWPORT,
    recordVideo: { dir: VIDEO_DIR, size: VIEWPORT },
    deviceScaleFactor: 2,
});
await setupDemoOverlay(context);
const page = await context.newPage();

try {
    await demoCaption(page, "Step 1/N — what is happening");
    await page.goto("<URL>", { waitUntil: "load" });
    // …steps via demoClick / demoFill / demoRevealNew…
    await demoCaption(page, "Done.", 1200);
} finally {
    await context.close();
    await browser.close();

    const files = readdirSync(VIDEO_DIR).filter((f) => f.endsWith(".webm") && f !== FINAL_NAME);
    if (files.length > 0) {
        const newest = files
            .map((f) => ({ f, m: statSync(join(VIDEO_DIR, f)).mtimeMs }))
            .sort((a, b) => b.m - a.m)[0];
        const finalPath = join(VIDEO_DIR, FINAL_NAME);
        try { unlinkSync(finalPath); } catch {}
        renameSync(join(VIDEO_DIR, newest.f), finalPath);
        console.log(`Video: ${finalPath} (${Math.round(statSync(finalPath).size / 1024)} KB)`);
    }
}
```

## Helper reference

| Helper | What it does |
|--------|--------------|
| `setupDemoOverlay(context)` | Injects cursor, click ripple and caption into every page via `addInitScript`. |
| `demoCaption(page, text, holdMs?)` | Shows the caption banner; `null` hides it. |
| `demoClick(page, locator, opts?)` | Scroll into view, hover, pause, click, pause. |
| `demoFill(page, locator, value, opts?)` | Clear and type character by character so typing is visible. |
| `demoRevealNew(page, locator, caption, holdMs?)` | After a save/create: wait for the dialog to close, scroll the new element into view and hold. |

`--fast`: drop `setupDemoOverlay`, use plain `locator.click()`/`fill()`, set
`slowMo: 0`, keep the file naming and cleanup.
