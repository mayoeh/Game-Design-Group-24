# The Ones Who Walk Away from Omelas

CS 4730 Game Project - Team 24

## Team members

- Allen, Hannah
- Cephas, Alyssa
- Mayo, Emma

## How to play

*Omelas* is a short 3D story game based on Ursula K. Le Guin's "The Ones Who Walk Away from Omelas". You play a preteen who wakes up at home in the bright, happy town of Omelas, not knowing the secret the town is built on.

**Goal:** help the townspeople get ready for the festival by finishing three minigames:

1. **Pick flowers with Annie:** collect the 8 bee-free flowers before time runs out. Picking a flower with a bee costs you time.
2. **Bake with the baker:** gather the right ingredients from memory, knead the dough, keep the oven heat in the safe zone, and slice the loaf.
3. **Solve Farmer Hugh's maze:** find Mayor Lewis inside the hedge maze.

Your task list in the top left shows what is left. Finishing all three opens the library, where the librarian points you to what lies under it. There you make the story's choice:

- **Stay** in Omelas and live with what you know.
- **Walk away**: pack your things, say goodbye to your sister and friends, and leave town (you can try to convince others to come with you).
- **Free the child**, and watch the town fall apart.

**Winning and losing:** there is no game over. Each minigame can be failed (running out of time, burning the bread, picking the wrong ingredients) and retried. The game ends when you finish one of the three endings, each with its own closing scene.

## Controls

| Action | Controller | Keyboard/Mouse (optional) |
| --- | --- | --- |
| Move | – | W A S D |
| Look around | – | Mouse |
| Jump | – | Space |
| Talk to someone | – | Walk up to them |
| Choose dialogue option / Next | – | Left click |
| Play minigames (pick, click, knead, slice) | – | Left click |
| Free the mouse | – | Esc |

## How to run the web build

1. Unzip `Final Project Web Build/Team24_WebBuild.zip`.
2. (Fill in any special steps. Your game will be graded in Google Chrome; confirm you tested there.)
3. Press a controller button after the page loads so the browser detects the gamepad.

## Known issues

- Controller input is not implemented yet (keyboard and mouse only).
- The project uses GDExtension plugins (TerraBrush) that may not run in a web export; the web build needs to be checked in Chrome.
