---
name: see-screen
description: See the user's screen through an annotated screenshot. Use when the user says "look at my screen", "see this", "I took a screenshot", when they want you to wait for screenshots, or when you need them to show you something visual on their Mac.
---

Captures are PNGs that the user selected and may have marked up with red arrows and red text labels. Read the marks as instructions about what to look at.

- The user already took one (the usual case): run `see-screen last`, then Read the printed path.
- You need a new one: tell the user what to capture, run `see-screen shot` with a Bash timeout of 600000, then Read the printed path. It blocks until they finish. "cancelled by user" means they declined: ask, don't retry.
- The user wants you to wait for screenshots: run `see-screen prompt` and follow what it prints.

If `see-screen last` reports no captures, take a new one.
