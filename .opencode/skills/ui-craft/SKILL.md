---
name: ui-craft
description: Use when a coder implements or reviews UI with intentional visual craft - design tokens, components, typography, color, spacing, responsive layout, accessibility, and restrained motion - while respecting the repo design system.
compatibility: opencode
metadata:
  audience: coder
  workflow: ui-craft
license: AGPL-3.0
---

Use when a coder lane implements or reviews UI: build with deliberate visual
craft instead of default-looking output, while keeping the repo's existing
design system authoritative.

## Respect the existing design system first

- Lead with the repository's actual design system. This monorepo's UI is
  Quasar 2 + Vue 3 (see `apps/author-studio/AGENTS.md`), so reuse existing
  Quasar components, design tokens, theme variables, and project styles
  before introducing anything new.
- Match the established visual language around the change; a new convention
  needs a clear reason and must not break the project's tokens or components.
- Prefer existing utilities and components over new wrappers. Add tokens or
  shared pieces only when the current set genuinely lacks the role.

## Craft checklist

- **Typography**: establish a clear hierarchy (size, weight, line-height,
  measure); keep body text readable and headings scannable.
- **Color**: use semantic tokens with sufficient contrast for text, borders,
  and interactive states; never rely on color alone to carry meaning.
- **Spacing**: use the spacing scale consistently for padding, margin, and
  gaps; align elements to a shared rhythm and avoid arbitrary values.
- **Layout**: prefer the repo's existing styling convention (Quasar
  components, tokens, and scoped styles in this monorepo). Tailwind
  utility-first classes are only an explicit exception for repos that already
  use Tailwind; do not introduce Tailwind by default.
- **Components**: keep states complete (default, hover, focus, active,
  disabled, loading, empty, error) and reuse shared components where they fit.
- **Responsive**: verify narrow and wide viewports, wrapping, overflow, and
  touch targets; layout must stay usable between breakpoints.
- **Accessibility**: use semantic HTML, labels for inputs, keyboard focus
  states, ARIA only when semantics fall short, and respect reduced motion.
- **Motion**: keep transitions restrained and purposeful; motion should
  clarify state or hierarchy, never delay the user, and should honor
  reduced-motion preferences.
- **UX reporting**: when you spot a concrete UX issue outside your slice,
  report the exact screen, trigger, and expected behavior instead of silently
  redesigning unrelated surfaces.

## Visual verification

After UI changes, verify the rendered result visually before claiming done.
Use the project's `playwright-browser` skill for browser-driven screenshots
and interaction checks at desktop and mobile widths; check console errors,
focus order, and layout overflow. Treat screenshots as evidence and fix
visible defects rather than relying on markup alone.

Container fallback (DIA-260827-jtvl caveat): the `playwright-browser` skill's
`playwright-cli` recipes assume a binary that is not installed in this
container. Use the provisioned Playwright CLI path instead:

```bash
playwright cli --help
playwright cli open http://localhost:9000
playwright cli snapshot
```

Do not rely on `playwright-cli` or `npx @playwright/cli`; both fail in this
container. Record the fallback command and any current limitation in your
verification report so the open DIA-260827-jtvl contract gap stays visible.
