---
name: ui-craft
description: Use when a coder implements or reviews UI with intentional visual craft — design tokens, components, typography, color, spacing, responsive layout, accessibility, and restrained motion — while respecting the repo design system.
compatibility: opencode
metadata:
  audience: coder
  workflow: ui-craft
---

Use when a coder lane implements or reviews UI: build with deliberate visual
craft instead of default-looking output, while keeping the repo's existing
design system authoritative.

## Respect the existing design system first

- Reuse the repo's design tokens, theme variables, shared components, and
  layout primitives instead of inventing parallel styles or one-off colors.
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
- **Layout**: prefer Tailwind utility-first classes (or the repo's styling
  convention) composed in the component; avoid deep custom CSS cascades.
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
