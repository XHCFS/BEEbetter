# Motion

BEEbetter is a journal stored as files. Motion should make the files feel physical: an entry is an object that you pick up, open, and put back on the shelf. Nothing appears or disappears without coming from somewhere and going somewhere.

## Principles

1. **Physics, not timelines.** Every animation that the user can touch is a spring (`SpringSimulation`, `SpringDescription.withDampingRatio`). Springs can be interrupted at any moment and keep the velocity they had, so a gesture can reverse an animation that is still running.
2. **Continuity.** An element that is on screen before and after a transition is one element that moves. A card grows into the editor and shrinks back into the card. The recording disc keeps turning, with the weight of a real one, from recording to winding to playing. A mood chip flies from the suggestion to its place on the entry.
3. **The finger leads.** A drag moves content 1:1 with the finger. When the finger lifts, the spring starts from the finger's velocity. If content goes past an edge, it gives with rubber-band resistance rather than stopping dead.
4. **One thing at a time.** In a transition, the element the user acted on moves first. Everything else follows in a stagger of 20-40 ms, or simply fades.
5. **Never block.** Animations run at the display's refresh rate (60 or 120 Hz) with no dropped frames. Model inference, transcription and file I/O run in isolates. A spring is never made slower to hide loading.
6. **Calm when asked.** When `MediaQuery.disableAnimationsOf(context)` is true, motion becomes a 150 ms crossfade with no movement and no scaling.

## Tokens

Put these in `lib/design/motion.dart`. Screens use only these tokens and never inline curves or durations.

| Token | Damping ratio | Response (stiffness) | Use |
|---|---|---|---|
| `snappy` | 0.86 | fast, about 250 ms to settle | toggles, chips, buttons, small objects |
| `smooth` | 1.0 (no bounce) | about 350 ms | screen transitions, sheets, container transforms |
| `bouncy` | 0.7 | about 450 ms | the signature moment, saving and arriving |
| `gentle` | 1.0 | about 600 ms | ambient changes like mood tint and background gradient |

| Non-spring | Value | Use |
|---|---|---|
| fade in/out | 150 ms / 100 ms, `Curves.easeOut` | content that has no place on screen before or after |
| stagger | 30 ms per item, at most 6 items | lists that appear together |
| pour | 700 ms, `Curves.easeOutCubic` | honey rising in a cell of Insights as it appears |
| press | scale to 0.97 in 80 ms, released with `snappy` | every tappable card and button |

## Haptics

Haptics mark a change of state, never decoration.
- `selectionClick` when a mood or a filter is chosen, and for each word that passes the needle while the recording disc is turned by hand.
- `lightImpact` when an entry snaps into place after saving.
- `mediumImpact` at the moment recording starts and stops.

## The signature: the journal is a honeycomb

The journal browser is a honeycomb. Each cell is a day, tinted by that day's mood: the blend of what the user said and how they sounded.

- **Semantic zoom.** Pinch out: days merge into weeks, then months, then a year, as one continuous zoom rather than separate pages. Pinch in on a day and its cell opens into that day's entries. The zoom follows the fingers, and on release it settles on the nearest level with `smooth`.
- **Filing an entry.** When an entry is saved, its card condenses into a hexagon (`bouncy`), travels to today's cell, and the cell absorbs it. The cell's tint shifts toward the new mood (`gentle`), and `lightImpact` fires when it lands. This is the moment people should remember: the journal visibly files itself.
- **Opening.** Tapping a cell runs the reverse: the hexagon unfolds into the entry with a container transform (`smooth`).

## Done means

- Measured with `flutter run --profile` and DevTools: no frame over the frame budget on the key flows (open the browser, zoom, open an entry, record, save).
- Every gesture-driven animation can be interrupted and reversed mid-flight.
- Checked again with animations disabled.
