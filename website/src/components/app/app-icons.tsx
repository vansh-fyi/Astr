import "./app-ui.css";
import type { MouseEventHandler } from "react";
import { TONE_STOP, type Tone } from "./tokens";

export type GlyphName = "info-circle" | "moon" | "cloud" | "graph" | "search" | "compass" | "layers" | "telescope" | "home" | "planet" | "calendar" | "settings" | "map-star" | "pin" | "chevron-left" | "chevron-right" | "chevron-down" | "chevron-up" | "star" | "play" | "pause" | "replay" | "close" | "menu" | "copy" | "check" | "eye" | "eye-off" | "clock" | "refresh" | "satellite" | "hierarchy" | "map";

/** Tabler Icons 3.56.0 outline, MIT (public/licenses/tabler-icons.txt): stroke 2 on a 24 grid with round caps and joins,
 * path data copied verbatim from the release. The Flutter app uses the same release through tabler_icons_plus. */
const GLYPHS: Record<GlyphName, readonly string[]> = {
  "info-circle": ["M3 12a9 9 0 1 0 18 0a9 9 0 0 0 -18 0", "M12 9h.01", "M11 12h1v4h1"],
  moon: ["M12 3c.132 0 .263 0 .393 0a7.5 7.5 0 0 0 7.92 12.446a9 9 0 1 1 -8.313 -12.454l0 .008"],
  cloud: ["M6.657 18c-2.572 0 -4.657 -2.007 -4.657 -4.483c0 -2.475 2.085 -4.482 4.657 -4.482c.393 -1.762 1.794 -3.2 3.675 -3.773c1.88 -.572 3.956 -.193 5.444 1c1.488 1.19 2.162 3.007 1.77 4.769h.99c1.913 0 3.464 1.56 3.464 3.486c0 1.927 -1.551 3.487 -3.465 3.487h-11.878"],
  graph: ["M3 13a1 1 0 0 1 1 -1h4a1 1 0 0 1 1 1v6a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1l0 -6", "M15 9a1 1 0 0 1 1 -1h4a1 1 0 0 1 1 1v10a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1l0 -10", "M9 5a1 1 0 0 1 1 -1h4a1 1 0 0 1 1 1v14a1 1 0 0 1 -1 1h-4a1 1 0 0 1 -1 -1l0 -14", "M4 20h14"],
  search: ["M3 10a7 7 0 1 0 14 0a7 7 0 1 0 -14 0", "M21 21l-6 -6"],
  compass: ["M8 16l2 -6l6 -2l-2 6l-6 2", "M3 12a9 9 0 1 0 18 0a9 9 0 1 0 -18 0", "M12 3l0 2", "M12 19l0 2", "M3 12l2 0", "M19 12l2 0"],
  layers: ["M12 4l-8 4l8 4l8 -4l-8 -4", "M4 12l8 4l8 -4", "M4 16l8 4l8 -4"],
  telescope: ["M6 21l6 -5l6 5", "M12 13v8", "M3.294 13.678l.166 .281c.52 .88 1.624 1.265 2.605 .91l14.242 -5.165a1.023 1.023 0 0 0 .565 -1.456l-2.62 -4.705a1.087 1.087 0 0 0 -1.447 -.42l-.056 .032l-12.694 7.618c-1.02 .613 -1.357 1.897 -.76 2.905l-.001 0", "M14 5l3 5.5"],
  home: ["M5 12l-2 0l9 -9l9 9l-2 0", "M5 12v7a2 2 0 0 0 2 2h10a2 2 0 0 0 2 -2v-7", "M9 21v-6a2 2 0 0 1 2 -2h2a2 2 0 0 1 2 2v6"],
  planet: ["M18.816 13.58c2.292 2.138 3.546 4 3.092 4.9c-.745 1.46 -5.783 -.259 -11.255 -3.838c-5.47 -3.579 -9.304 -7.664 -8.56 -9.123c.464 -.91 2.926 -.444 5.803 .805", "M5 12a7 7 0 1 0 14 0a7 7 0 1 0 -14 0"],
  calendar: ["M4 7a2 2 0 0 1 2 -2h12a2 2 0 0 1 2 2v12a2 2 0 0 1 -2 2h-12a2 2 0 0 1 -2 -2v-12", "M16 3v4", "M8 3v4", "M4 11h16"],
  settings: ["M10.325 4.317c.426 -1.756 2.924 -1.756 3.35 0a1.724 1.724 0 0 0 2.573 1.066c1.543 -.94 3.31 .826 2.37 2.37a1.724 1.724 0 0 0 1.065 2.572c1.756 .426 1.756 2.924 0 3.35a1.724 1.724 0 0 0 -1.066 2.573c.94 1.543 -.826 3.31 -2.37 2.37a1.724 1.724 0 0 0 -2.572 1.065c-.426 1.756 -2.924 1.756 -3.35 0a1.724 1.724 0 0 0 -2.573 -1.066c-1.543 .94 -3.31 -.826 -2.37 -2.37a1.724 1.724 0 0 0 -1.065 -2.572c-1.756 -.426 -1.756 -2.924 0 -3.35a1.724 1.724 0 0 0 1.066 -2.573c-.94 -1.543 .826 -3.31 2.37 -2.37c1 .608 2.296 .07 2.572 -1.065", "M9 12a3 3 0 1 0 6 0a3 3 0 0 0 -6 0"],
  map: ["M3 7l6 -3l6 3l6 -3v13l-6 3l-6 -3l-6 3v-13", "M9 4v13", "M15 7v13"],
  "map-star": ["M9.718 17.359l-.718 -.359l-6 3v-13l6 -3l6 3l6 -3v7.5", "M9 4v13", "M15 7v4", "M17.8 20.817l-2.172 1.138a.392 .392 0 0 1 -.568 -.41l.415 -2.411l-1.757 -1.707a.389 .389 0 0 1 .217 -.665l2.428 -.352l1.086 -2.193a.392 .392 0 0 1 .702 0l1.086 2.193l2.428 .352a.39 .39 0 0 1 .217 .665l-1.757 1.707l.414 2.41a.39 .39 0 0 1 -.567 .411l-2.172 -1.138"],
  pin: ["M9 11a3 3 0 1 0 6 0a3 3 0 0 0 -6 0", "M17.657 16.657l-4.243 4.243a2 2 0 0 1 -2.827 0l-4.244 -4.243a8 8 0 1 1 11.314 0"],
  "chevron-left": ["M15 6l-6 6l6 6"],
  "chevron-right": ["M9 6l6 6l-6 6"],
  "chevron-down": ["M6 9l6 6l6 -6"],
  "chevron-up": ["M6 15l6 -6l6 6"],
  star: ["M12 17.75l-6.172 3.245l1.179 -6.873l-5 -4.867l6.9 -1l3.086 -6.253l3.086 6.253l6.9 1l-5 4.867l1.179 6.873l-6.158 -3.245"],
  play: ["M7 4v16l13 -8l-13 -8"],
  pause: ["M6 6a1 1 0 0 1 1 -1h2a1 1 0 0 1 1 1v12a1 1 0 0 1 -1 1h-2a1 1 0 0 1 -1 -1l0 -12", "M14 6a1 1 0 0 1 1 -1h2a1 1 0 0 1 1 1v12a1 1 0 0 1 -1 1h-2a1 1 0 0 1 -1 -1l0 -12"],
  replay: ["M19.95 11a8 8 0 1 0 -.5 4m.5 5v-5h-5"],
  close: ["M18 6l-12 12", "M6 6l12 12"],
  menu: ["M4 6l16 0", "M4 12l16 0", "M4 18l16 0"],
  copy: ["M7 9.667a2.667 2.667 0 0 1 2.667 -2.667h8.666a2.667 2.667 0 0 1 2.667 2.667v8.666a2.667 2.667 0 0 1 -2.667 2.667h-8.666a2.667 2.667 0 0 1 -2.667 -2.667l0 -8.666", "M4.012 16.737a2.005 2.005 0 0 1 -1.012 -1.737v-10c0 -1.1 .9 -2 2 -2h10c.75 0 1.158 .385 1.5 1"],
  check: ["M5 12l5 5l10 -10"],
  eye: ["M10 12a2 2 0 1 0 4 0a2 2 0 0 0 -4 0", "M21 12c-2.4 4 -5.4 6 -9 6c-3.6 0 -6.6 -2 -9 -6c2.4 -4 5.4 -6 9 -6c3.6 0 6.6 2 9 6"],
  "eye-off": ["M10.585 10.587a2 2 0 0 0 2.829 2.828", "M16.681 16.673a8.717 8.717 0 0 1 -4.681 1.327c-3.6 0 -6.6 -2 -9 -6c1.272 -2.12 2.712 -3.678 4.32 -4.674m2.86 -1.146a9.055 9.055 0 0 1 1.82 -.18c3.6 0 6.6 2 9 6c-.666 1.11 -1.379 2.067 -2.138 2.87", "M3 3l18 18"],
  clock: ["M3 12a9 9 0 1 0 18 0a9 9 0 0 0 -18 0", "M12 7v5l3 3"],
  refresh: ["M20 11a8.1 8.1 0 0 0 -15.5 -2m-.5 -4v4h4", "M4 13a8.1 8.1 0 0 0 15.5 2m.5 4v-4h-4"],
  satellite: ["M3.707 6.293l2.586 -2.586a1 1 0 0 1 1.414 0l5.586 5.586a1 1 0 0 1 0 1.414l-2.586 2.586a1 1 0 0 1 -1.414 0l-5.586 -5.586a1 1 0 0 1 0 -1.414", "M6 10l-3 3l3 3l3 -3", "M10 6l3 -3l3 3l-3 3", "M12 12l1.5 1.5", "M14.5 17a2.5 2.5 0 0 0 2.5 -2.5", "M15 21a6 6 0 0 0 6 -6"],
  hierarchy: ["M10 5a2 2 0 1 0 4 0a2 2 0 1 0 -4 0", "M3 19a2 2 0 1 0 4 0a2 2 0 1 0 -4 0", "M17 19a2 2 0 1 0 4 0a2 2 0 1 0 -4 0", "M6.5 17.5l5.5 -4.5l5.5 4.5", "M12 7l0 6"],
};

/** Tabler Icons 3.56.0 filled, for the selected state of a tab (the same release, MIT). Only the glyphs a bar fills. */
const FILLED: Partial<Record<GlyphName, readonly string[]>> = {
  home: ["M12.707 2.293l9 9c.63 .63 .184 1.707 -.707 1.707h-1v6a3 3 0 0 1 -3 3h-1v-7a3 3 0 0 0 -2.824 -2.995l-.176 -.005h-2a3 3 0 0 0 -3 3v7h-1a3 3 0 0 1 -3 -3v-6h-1c-.89 0 -1.337 -1.077 -.707 -1.707l9 -9a1 1 0 0 1 1.414 0m.293 11.707a1 1 0 0 1 1 1v7h-4v-7a1 1 0 0 1 .883 -.993l.117 -.007z"],
  calendar: ["M16 2a1 1 0 0 1 .993 .883l.007 .117v1h1a3 3 0 0 1 2.995 2.824l.005 .176v12a3 3 0 0 1 -2.824 2.995l-.176 .005h-12a3 3 0 0 1 -2.995 -2.824l-.005 -.176v-12a3 3 0 0 1 2.824 -2.995l.176 -.005h1v-1a1 1 0 0 1 1.993 -.117l.007 .117v1h6v-1a1 1 0 0 1 1 -1zm3 7h-14v9.625c0 .705 .386 1.286 .883 1.366l.117 .009h12c.513 0 .936 -.53 .993 -1.215l.007 -.16v-9.625z"],
  settings: ["M14.647 4.081a.724 .724 0 0 0 1.08 .448c2.439 -1.485 5.23 1.305 3.745 3.744a.724 .724 0 0 0 .447 1.08c2.775 .673 2.775 4.62 0 5.294a.724 .724 0 0 0 -.448 1.08c1.485 2.439 -1.305 5.23 -3.744 3.745a.724 .724 0 0 0 -1.08 .447c-.673 2.775 -4.62 2.775 -5.294 0a.724 .724 0 0 0 -1.08 -.448c-2.439 1.485 -5.23 -1.305 -3.745 -3.744a.724 .724 0 0 0 -.447 -1.08c-2.775 -.673 -2.775 -4.62 0 -5.294a.724 .724 0 0 0 .448 -1.08c-1.485 -2.439 1.305 -5.23 3.744 -3.745a.722 .722 0 0 0 1.08 -.447c.673 -2.775 4.62 -2.775 5.294 0zm-2.647 4.919a3 3 0 1 0 0 6a3 3 0 0 0 0 -6"],
};

/** Every path carries its own fill none: a stylesheet fill on the svg is inherited, and an attribute on the path beats
 * inheritance, so no rule can fill a glyph. Colour is the stroke, currentColor unless a rule says otherwise.
 * `filled` draws the solid variant instead (fill currentColor, no stroke), for a selected tab; a glyph with no filled
 * variant keeps its outline. */
export const Glyph = ({ name, filled }: { name: GlyphName; filled?: boolean }) => {
  const solid = filled ? FILLED[name] : undefined;
  return (
    <svg className={solid ? "app-glyph is-filled" : "app-glyph"} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={2} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      {(solid ?? GLYPHS[name]).map((d) => (
        <path key={d} d={d} fill={solid ? "currentColor" : "none"} stroke={solid ? "none" : undefined} />
      ))}
    </svg>
  );
};

export type TileTone = Tone | "space-grey";
const toneVar = (tone: TileTone): string =>
  tone === "space-grey" ? "var(--color-space-grey-300)" : `var(--color-${TONE_STOP[tone]})`;

/** Glass icon tile. Pass `pressed` for a toggle; `label` is the accessible name; `describedBy` points the tile at the
 * words it acts on, such as the info pill a Retry tile sits beside. `decorative` is a mark, not a control: the same material
 * and tone at rest, drawn as a span hidden from assistive technology, with no press, hover or focus state and no disabled
 * opacity, for a glyph that labels a row. It takes no `onClick`, and its `label` is not spoken. */
export function AppIconTile({
  glyph,
  tone = "deep-space",
  size,
  label,
  pressed,
  disabled,
  describedBy,
  decorative,
  onClick,
}: {
  glyph: GlyphName;
  tone?: TileTone;
  size?: "sm" | "lg";
  label: string;
  pressed?: boolean;
  disabled?: boolean;
  describedBy?: string;
  decorative?: boolean;
  onClick?: MouseEventHandler<HTMLButtonElement>;
}) {
  if (decorative) {
    return (
      <span className={`app-ui app-tile is-decorative${size ? ` is-${size}` : ""}`} style={{ ["--tone" as string]: toneVar(tone) }} aria-hidden="true">
        <Glyph name={glyph} />
      </span>
    );
  }
  return (
    <button
      type="button"
      className={`app-ui app-tile${size ? ` is-${size}` : ""}`}
      style={{ ["--tone" as string]: toneVar(tone) }}
      aria-label={label}
      aria-describedby={describedBy}
      aria-pressed={pressed}
      disabled={disabled}
      onClick={onClick}
    >
      <Glyph name={glyph} />
    </button>
  );
}

export type ButtonVariant = "filled" | "glass" | "outline";

/** Button. Filled is the default; glass and outline are quieter. */
export function AppButton({
  glyph,
  ariaLabel,
  describedBy,
  tone = "deep-space",
  variant = "filled",
  size,
  disabled,
  children,
  selected,
  onClick,
  wrapLabel = false,
  snug = false,
  rounded = false,
}: {
  glyph?: GlyphName;
  ariaLabel?: string;
  /** The id of the words this button acts on, such as the info pill beside a Retry (aria-describedby). */
  describedBy?: string;
  tone?: TileTone;
  variant?: ButtonVariant;
  size?: "sm";
  disabled?: boolean;
  children: string;
  wrapLabel?: boolean;
  /** Side padding steps down to f5, for a control fixed narrower than its label wants (the top bar's date button). */
  snug?: boolean;
  /** A rounded rectangle with the glass tile's corner instead of a pill, for a button beside tiles (the top bar's location and date buttons). */
  rounded?: boolean;
  selected?: boolean;
  onClick?: MouseEventHandler<HTMLButtonElement>;
}) {
  const cls = ["app-ui app-button", variant !== "filled" && `is-${variant}`, size && `is-${size}`, wrapLabel && "is-wrap", snug && "is-snug", rounded && "is-rounded"].filter(Boolean).join(" ");
  return (
    <button type="button" className={cls} style={{ ["--tone" as string]: toneVar(tone) }} disabled={disabled} aria-label={ariaLabel} aria-describedby={describedBy} aria-pressed={variant === "glass" ? selected : undefined} onClick={onClick}>
      {glyph && <Glyph name={glyph} />}
      {children}
    </button>
  );
}
