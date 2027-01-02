# What Iro is

Read this before adding or removing a feature, a setting, a dependency or a surface. It is for judging ideas; the other guides say how things are built.

**Iro is a calm, minimal desktop where everything looks made by one hand.** Its worth is coherence and polish, not the number of things it does. It is also its owner's playground: new ideas are welcome, and it is never meant to be finished.

## Principles
1. **Coherence beats usefulness.** If something useful doesn't look right, shrink it until it does.
2. **Upkeep is the real price.** Being used rarely is no reason to cut something that is cheap to keep. Having to build and test every change several times is.
3. **One Iro.** No second shell, bar or layout, however many people ask.
4. **A setting is an open question.** Offer a choice when both options are truly good, and take it out once the answer is known. Never a page of knobs.
5. **Iro is the shell, and makes other apps match it.** It doesn't make apps. `webapp`, `appimage` and `iros` are internal tools that serve the desktop, not apps.
6. **What is public is safe for others.** What might break someone's install stays on the owner's machine: in `~/.config/dotfiles/settings.json`, `~/.config/niri/local.kdl` or an unpublished branch.

**Base Iro is what a fresh install gives**, and it is what these principles are about. The owner's desktop runs this repo but differs from it in many ways, so "it works here" and "it looks right here" say little about base Iro. The owner's laptop is the real test machine: for anything a new user would meet, ask for a look there.

## Judging an idea
Ask:
- Would it look like the same hand made it?
- What has to be built, tested and kept working from now on? Does it multiply with something else (screens, themes, edges, battery)?
- Does it replace something, or add a second way to do it?
- What does it cost at rest? A small loop can redraw a whole screen.
- When it breaks on a machine nobody here has seen, what is lost: the feature, or the desktop?
- Does the platform support it, or is it held together with glue?

Then:
- **It fits:** say so in one line, with the main cost, and build it.
- **It doesn't fit:** before building, name the problem the idea solves and offer something better that solves it within Iro. Give the reason from this page, the code or a measurement, not from general taste.
- The owner decides. Once they have, build it properly and don't argue it again.

Don't look for objections: most ideas fit. "Few people would use it" isn't one. Bug fixes and changes of taste skip all this, unless the fix props up something that should go.

## Decided
Not closed forever: a line reopens when what is in its last column happens, or when the owner brings it up.

| What | Decision | Why | Reopens when |
| :--- | :--- | :--- | :--- |
| Hover card | Stays, judged by looks and calm | It is there to be enjoyed; other things find windows | |
| Song title at rest | Not shown: the clock stays, and music adds only its line | You mostly know what is playing, a new song announces itself, and hovering tells. Losing the clock cost more | |
| The ring at rest | A map of the workspaces, with a dot when something wants you; the battery is its own icon | The hour it showed is what the clock says. Where a call comes from is worth knowing at a glance | |
| Side bar, frame, choice of layouts | Removed | Every change had to be built and tested for each | |
| Animation speed setting | Removed | One pace was chosen | |
| Widgets, dashboards | Not built | No daily moment they would improve | There is a concrete problem to solve |
| Login screen theme | Built, dropped | Fragile glue that runs before login: a break means no login screen | The handover to the desktop gets simple upstream |
| Screenshot picker in QuickShell | Built, dropped | Slow as its own process, crashed inside the shell | Not in QuickShell; niri's own picker is open |
| Emoji picker | Built, dropped | Typed emoji arrived as boxes in Chromium | Typing into Chromium works |
| Focused window sitting higher or lower | Not built | niri can't offset tiled windows | niri can |
| The owner's editor setup | Not shipped, only a color scheme | It would lock people into someone else's setup | |
| Terminal | kitty, instead of Alacritty | Its cursor glides and fades; Alacritty can't animate it. One terminal, so a theme change is built once | |
| Theme from the wallpaper | Chameleon: matugen makes the palette, Iro picks the hue; black and white for a picture without color | Support taken from the picture as well was tried: the pairs clashed, and matugen's fixed relation between colors looks like one set. Support is the accent's hue, paler: Material's third color put purple beside every blue picture | |
| Web apps in the installer | Not asked: Chromium always comes along, with no web apps made | One question less, and one install to test instead of two | |
| Keyboard guide on the wallpaper | On until turned off in General | A first login shows only a wallpaper: nothing says how to open an app | |
| Wallpapers it comes with | Seven NASA pictures, blue night clouds first | The plain gray one said nothing, and gave Chameleon no color. The first four were all blue to it, so a green, a pink and an orange one joined them. Free to share, with credit | |
| What a new terminal says | The name of the theme's color, gone on Enter, instead of fastfetch | A system card says the same thing every time. Iro means color | |
| Sound effects | Five, all in one key, with one switch: notifications, volume, low battery, charger, unlocking | Quiet, well-made sounds are part of the polish. Only for what you might miss or can't see well: a sound heard hundreds of times a day gets tiring | |
| Web search in the launcher | Only when asked: `g/` before the words for Google, `yt/` for YouTube. Their own marks, always in color | Google as the last row of every search, and when nothing matches, was tried and dropped | |
| Wallpaper collections | Made by hand, as folders in the island and in Settings; they replaced the favorites | A star was a collection with one fixed name. Folders hold any number, where a row of names ran out of room | |
| The wallpaper changing by itself | From one collection, every day unless chosen otherwise; a day starts at 5 in the morning | It is there when you sit down, and never changes on someone who is up late. Not every few minutes: with Chameleon the whole desktop changes color | |
| Wallpapers on several computers | Through a folder in a drive the user already has; copied, never read from there | No accounts and no service to keep up. Not the settings or the theme: computers differ in screens and battery | |
| The compositor | The host: it chooses to use Iro, through one line in its config, which is the user's. niri today, others possible | Iro is the shell and its colors, not the compositor. Owning the whole config took away what people had set up | |

Add a line when the owner decides something about the product that the code doesn't show. Nothing about one person or machine.
