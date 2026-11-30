# Accessibility statement

> Template note: replace every placeholder below with information your
> project can actually maintain. Name gaps honestly; a short, accurate
> statement is better than a long, aspirational one.

## Our goals

We want everyone to be able to use and contribute to this project,
including people who rely on assistive technology.

- **Target:** we aim for [WCAG 2.2](https://www.w3.org/TR/WCAG22/) level AA
  for any user interface we ship.
- **Status:** this is a *target*, not a verified conformance claim. No formal
  accessibility evaluation has been performed yet.

## Supported environments

| Area | Supported |
| --- | --- |
| Operating systems | Linux, macOS, Windows |
| Browsers (web UI) | Latest two versions of Chrome, Firefox, Safari, Edge |
| Input methods | Keyboard only, mouse, touch |
| Assistive technology | VoiceOver (macOS/iOS), NVDA (Windows) |

## Known limitations

| Limitation | Workaround | Tracking |
| --- | --- | --- |
| Example: table output in the CLI is hard to follow with a screen reader | Use `--output json` | #0 |

If you find a barrier that is not listed here, please tell us.

## Reporting a barrier

- Open an issue using the **Accessibility barrier** form, or
- start a discussion in the **Q&A** category if you prefer not to file an
  issue.

You do **not** need to disclose a disability, and screenshots or recordings
are optional. A plain-text description of what you tried and what happened is
enough.

## How we handle reports

1. A maintainer acknowledges the report within 5 business days.
2. The issue receives the `accessibility` label and is triaged like any other
   bug, with priority based on how severely it blocks people.
3. Fixes and known workarounds are added to the table above.

## Expectations for contributors

- Use semantic HTML and native controls before custom widgets.
- Every interactive element must be reachable and operable with a keyboard.
- Do not use colour as the only way to convey information.
- Provide text alternatives for images and icons.
- CLI output should have a plain or machine-readable mode
  (no box-drawing tables, spinners or colour-only status).
- **Coding agents** (Copilot, Claude, etc.) must follow the same rules; see
  [`AGENTS.md`](../AGENTS.md).

## Ownership

This statement is maintained by [@shaposhnikoff](https://github.com/shaposhnikoff)
and reviewed at least once per release.

Last reviewed: 2026-11-30

## Suggesting improvements

Improvements to this statement are welcome as pull requests or discussions.
