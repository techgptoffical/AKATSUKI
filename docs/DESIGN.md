# AKATSUKI design

One idea: the house is always there, and everything else is glass in front of it. On the headquarters the house fills the window. On every
other page it stays behind the content, strongly blurred, almost without colour and dark, so the glass has something real to refract.

## Rules
- **Monochrome.** Charcoal, graphite, white and silver. The only colours on screen belong to the pixel art, the portraits and provider logos.
- **State is told by brightness, shape and words, never by colour.** White: happening now, or needs you. Silver: done, fine. Grey: at rest.
  Problems have the alert sign and say what is wrong.
- **One white button per view.** It is the main action. Everything else is translucent or plain text.
- **Three layers of depth.** Backdrop, panels (sidebar, conversation, composer), and floating things (questions, dialogs, notices). Each layer
  blurs what is really behind it. Groups inside a page are quiet panes without their own blur.
- **No lines where space is enough.** Dividers only between rows of one group.
- **Say it once, show the rest on demand.** Model names, tokens and technical detail are behind a click or developer mode.
- **Movement** lasts 0.15 to 0.25 seconds, fades and settles, never bounces.

## Taken from ChatGPT's public interface (principles, not its look)
- A narrow sidebar that folds to icons, with places on top, people below, and settings at the bottom.
- One round message box, centred, with a plus on the left and one round button on the right: voice when the box is empty, send when it is not.
- The owner's messages are quiet bubbles on the right. Answers are plain text at a comfortable width, without a bubble.
- An empty page asks a question or offers examples instead of showing empty boxes.
- Settings are one list of topics with short rows.

## Measures
Text 14 to 15, titles 26 and 17, small 13, never below 12. Spacing in steps of 4. Panels have a radius of 22, groups 16, buttons are fully round.
Distance to the window edge 12. Reading width at most 860.

## Where it lives
`game/scripts/ui/ui.gd` holds colours, type and controls, `glass.gd` the glass. Screens do not define their own colours.

## Measured on 2026-12-27 (RTX 5060 Ti, 1600 x 900, debug build, before the wider left edge)
House view 294 to 423 frames per second, room view 401 to 454, for high to low small effects.
