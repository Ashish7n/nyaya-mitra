# Implementation status

Design is locked (light and dark): Explore, Bookmarks, Home, Section Detail, navigation states, Settings.

## Done
- Motion foundation: app_motion.dart, page transitions, tab fade, book loader, pulsing skeletons, SLOW_LOADING debug flag.
- Inter fonts, Explore and Bookmarks restyle, law banner.
- New reusable pieces (not yet wired): pressable_scale.dart, reveal.dart, features/sections/navigation/section_nav.dart (+ unit test).

## Not started (resume here)
1. Home: hero banner, three law cards (blue light, cream dark, gold left edge), Continue Reading and Recently Saved from real data, Reveal entrance (first visit only), PressableScale on cards.
2. Section Detail: no AppBar, back arrow, identity block, language selector, reading text, IPC number, disclaimer, SectionNavButtons (Explore uses chapter crossing, Bookmarks uses law crossing).
3. Settings: order Appearance, Language, Reading Experience (text size is a NEW feature), Data and Privacy, Legal, About.
4. Dark mode review of every screen; flutter analyze and tests.

## Update 7
Done (unverified): Home rebuilt (heading, hero, three law cards, entrance reveal), book spine line.
Remaining: Section Detail layout and in-flow SectionNavButtons wiring (needs neighbour chapter/law data), Settings redesign and text-size feature, Recent/Saved restyle on Home, Bookmark row entrances, chapter-arrow rotation check.

## Update 8
Done (unverified): no black AppBar anywhere (theme), Home Continue Reading and Recently Saved restyled with real data, Settings rebuilt (approved order, text-size via ReadingPrefs), Section Detail: Previous/Next now in-flow pill buttons, text-size applied, AppBar title removed.
Remaining: chapter/law crossing tones (needs neighbour chapter data), bookmark-sequence navigation, Detail identity block and language selector restyle, bookmark row entrances.

## Update 10
Done (unverified): muted brick disabled red, shared PageHeader (with Bookmarks backdrop) on Home and Settings, Saved Provisions heading, law-card haptic, hero and law card made size-flexible, EntranceSlide + typing on Explore law card, DelayedAppear skeletons (300 ms chapters and bookmarks, 120 ms section), section identity now scrolls with content, page transitions animate the outgoing page too, ThemeFade cross-fade for light/dark.
Not done: full overflow audit of older screens at all sizes, Detail language pills and IPC panel restyle, bookmark row entrances.
