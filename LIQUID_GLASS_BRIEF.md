# Liquid Glass build brief: TV Remote (board 12)

For an agent working on this repo. Goal: the remote should look and behave the
way Apple would build it on macOS 26. Board 12 in the design canvas is the
**layout spec**. Its CSS blur, rims and highlights are imitations; don't copy them.
Let the system material do that work.

## Read first (primary sources, Markdown)

- HIG · Materials: https://developer.apple.com/design/human-interface-guidelines/materials.md
- Adopting Liquid Glass: https://developer.apple.com/documentation/technologyoverviews/adopting-liquid-glass.md
- Liquid Glass overview: https://developer.apple.com/tutorials/data/documentation/technologyoverviews/liquid-glass.md
- WWDC25 323, SwiftUI with the new design: https://developer.apple.com/videos/play/wwdc2025/323/
- WWDC25 310, AppKit with the new design: https://developer.apple.com/videos/play/wwdc2025/310/
- API cheat sheet (community, verify against the SDK): https://github.com/conorluddy/LiquidGlassReference

If this brief and Apple's pages disagree, Apple wins. Builds use `./build.sh`
(swiftc against the macOS 26 SDK), so the compiler confirms every API name below.

## The rules Apple uses

1. **Glass is for controls, not content.** It marks what you can press and floats
   above everything else. Never put it on text fields, the typing sheet's body, or
   other content.
2. **One layer of glass.** Don't put glass on glass: glass can't sample glass, and
   nested glass is turned into a flat vibrant fill. Choose either a glass window
   with non-glass controls, or no window with glass controls (see "Two modes").
3. **Group neighbours.** Glass shapes that sit close together go in one
   `GlassEffectContainer(spacing:)`, so they share sampling and can blend and morph.
4. **Use it sparingly.** Use system components first. Add custom
   `.glassEffect` only where no system control fits.
5. **Regular by default.** `Glass.regular` adapts to what's behind it and to light
   or dark mode. Use `.clear` only over rich media, and then add a dark dim layer
   (about 35%) behind it when the background is bright. Don't mix regular and clear
   in one container.
6. **Tint means meaning.** Leave glass untinted. Tint only to carry meaning (for
   example the Enter key), never for decoration.
7. **The system draws the edge.** The lit, refracting rim, specular highlight,
   shadow and adaptive colour all come from the material. Don't add painted
   gradients or strokes on top of real glass.
8. **Use the system press response.** `.interactive()` gives the press scale,
   shimmer and touch-point highlight. Don't add your own brightness or scale effects
   to glass.
9. **Concentric shapes.** An inner corner radius equals the outer radius minus the
   padding. Prefer capsules and circles for controls inside a rounded window.
10. **Accessibility is automatic.** Reduce Transparency, Increase Contrast and
    Reduce Motion change the material on their own. Don't override them.
    Keep your own opaque fallback only where you draw non-glass fills.

## API map (SwiftUI, macOS 26)

| Need | Use |
|---|---|
| Glass on a custom view | `.glassEffect(.regular, in: Capsule())` |
| Pressable glass | `.glassEffect(.regular.interactive(), in: shape)` |
| Meaningful tint | `.glassEffect(.regular.tint(.accentColor.opacity(…)).interactive(), in: shape)` |
| Standard glass buttons | `.buttonStyle(.glass)`, `.buttonStyle(.glassProminent)` (prominent = the one primary action) |
| Group nearby glass | `GlassEffectContainer(spacing: 12) { … }` |
| Merge shapes into one piece | `.glassEffectUnion(id:namespace:)` |
| Morph between states | `.glassEffectID(_:in:)` + `@Namespace`, inside a container, with `withAnimation` |
| Concentric corners | `ConcentricRectangle` / `.containerShape(...)` |
| AppKit equivalents | `NSGlassEffectView`, `NSGlassEffectContainerView` |
| Symbols | SF Symbols, `.symbolRenderingMode(.hierarchical)`, weight matched to text |
| Colours | `Color.primary`/`.secondary`, `.accentColor`, `Color(nsColor: .systemRed)`; avoid hex values |

## Board 12, element by element

The window is 324 pt wide (about 444 pt tall), with a 36 pt continuous corner
radius and 15 pt inset (14 pt plus the 1 pt rim).

| Element | Build it as | Notes |
|---|---|---|
| Window | System `NSPopover`; the view paints no background | Done. The glass, edge and shadow are the system's. |
| Device chip (Living Room · Apple TV) | Capsule button, `.glass` style | Leading icon in an accent-filled circle (the one intentional colour). Chevron in `.secondary`. Opens the device menu. |
| Power | Circle, glass, icon in system red | The only red on the remote. |
| Wheel (224 pt) | Circle, regular glass, `.interactive()` | Four chevron arrows inside it are plain symbols, not separate glass. Hold to repeat. |
| OK (88 pt) | Circle, **untinted** regular glass, `.interactive()`, label "OK" 16 pt semibold `.primary` | Not blue, not grey. Inside a glass wheel it can't be glass too: either union it with the wheel or give it a vibrant (non-glass) fill. Use one approach consistently. |
| Back · Home · Play/Pause | Three capsules (52 pt tall) in one `GlassEffectContainer` | Home uses `HouseIcon` (concept H3). Icons 18–20 pt. |
| Keyboard | Circle, glass | Opens the typing sheet (⌘K). |
| Volume − / + | **One** capsule split by a hairline: `glassEffectUnion` of two halves, or one glass capsule with two buttons | Buttons, not a slider. Hold to repeat. |
| Mute | Circle, glass | Shows a crossed speaker while muted. |
| Volume HUD | Covers row 1 in full width, then fades away | Nearly opaque (not see-through over the header). Morph it in from the volume capsule using `glassEffectID` if you can. |
| Typing sheet | A surface that grows from the keyboard button; its body is **not glass** (content) | Field, Dictation, Delete and Enter keys. Enter gets a light accent tint (about 22%) with a faint accent rim, and the text stays `.primary`. |

## How the app is built now

The remote lives in a system `NSPopover` (see `App.swift`). macOS draws its Liquid
Glass, edge, arrow, shadow and open/close animation, so that popover is the **only**
glass layer. Controls inside it use the vibrant semantic fills from `Theme.swift`
(`.quinary`, and `.fill.secondary` for OK, the device icon and Enter), never
`.glassEffect`. In a prototype, glass controls inside the glass popover nearly
disappeared (glass on glass); see `Prototype/GlassProto.swift`, modes
`popover`, `popover-fill` and `panel`.

## Motion

- Press: use `.interactive()` on glass. Remove `GlassResponse`'s brightness and
  scale changes from glass controls. Keep `GlassResponse` only for non-glass fills.
- Open and close: the popover's own animation. Don't add a custom one.
- Light and dark: follow the system, plus the Settings override that already
  exists. The material changes automatically, so don't cross-fade custom colours.

## Done when

- `./build.sh` succeeds with no deprecation warnings about materials.
- Nowhere has glass on glass (check the wheel and OK, the volume pair, and the sheet).
- With real glass on, there are no hand-painted rims, highlights or hex tints.
- Reduce Transparency, Increase Contrast and Reduce Motion each give a clean result.
- Light and dark screenshots over a busy wallpaper and a plain one both read well.
