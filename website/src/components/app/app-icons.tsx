import "./app-ui.css";
import type { MouseEventHandler } from "react";
import { TONE_STOP, type Tone } from "./tokens";

export type GlyphName = "info-circle" | "moon" | "cloud" | "graph" | "search" | "compass" | "layers" | "telescope" | "home" | "planet" | "calendar" | "settings" | "map" | "pin" | "chevron-left" | "chevron-right" | "star" | "play" | "pause" | "replay" | "close";

/** Filled glyphs on a 24 grid, solid shapes so the glow reads like the reference. */
const GLYPHS: Record<GlyphName, string> = {
  // CupertinoIcons.info_circle, cupertino_icons 1.0.8 U+F44C. Exact font outline, centred/y-flipped into 24 units; MIT (public/licenses/cupertino-icons.txt).
  "info-circle": "M12.023438 22.265625Q7.804688 22.265625 4.781250 19.242188Q1.757812 16.218750 1.757812 12.000000Q1.757812 7.781250 4.757812 4.757812Q7.757812 1.734375 11.976562 1.734375Q16.148438 1.734375 19.195312 4.781250Q22.242188 7.828125 22.242188 12.000000Q22.242188 16.218750 19.218750 19.242188Q16.195312 22.265625 12.023438 22.265625ZM5.976562 18.046875Q8.460938 20.531250 12.023438 20.531250Q15.585938 20.531250 18.070312 18.046875Q20.554688 15.562500 20.554688 12.000000Q20.554688 8.437500 18.046875 5.953125Q15.539062 3.468750 11.976562 3.468750Q8.414062 3.468750 5.953125 5.953125Q3.492188 8.437500 3.492188 12.000000Q3.492188 15.562500 5.976562 18.046875ZM12.820312 8.062500Q12.492188 8.437500 11.929688 8.437500Q11.367188 8.437500 10.992188 8.039062Q10.617188 7.640625 10.617188 7.125000Q10.617188 6.562500 10.992188 6.187500Q11.367188 5.812500 11.929688 5.812500Q12.492188 5.812500 12.843750 6.187500Q13.195312 6.562500 13.195312 7.125000Q13.195312 7.687500 12.820312 8.062500ZM10.242188 17.531250Q9.492188 17.531250 9.492188 16.828125Q9.492188 16.546875 9.703125 16.335938Q9.914062 16.125000 10.242188 16.125000L11.507812 16.125000L11.507812 11.531250L10.382812 11.531250Q9.679688 11.531250 9.679688 10.781250Q9.679688 10.125000 10.382812 10.125000L12.304688 10.125000Q13.101562 10.125000 13.101562 11.015625L13.101562 16.125000L14.320312 16.125000Q14.648438 16.125000 14.859375 16.335938Q15.070312 16.546875 15.070312 16.828125Q15.070312 17.531250 14.320312 17.531250Z",
  moon: "M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5Z",
  cloud: "M7 18a4.5 4.5 0 0 1-.6-8.96A6 6 0 0 1 18 9.5a4.25 4.25 0 0 1-.5 8.5H7Z",
  graph: "M4 20V4h2v14h14v2H4Zm4-4V10h3v6H8Zm5 0V6h3v10h-3Zm5 0v-4h2v4h-2Z",
  search: "M10.5 3a7.5 7.5 0 0 1 5.9 12.1l4.3 4.3-1.3 1.3-4.3-4.3A7.5 7.5 0 1 1 10.5 3Zm0 2a5.500 5.500 0 1 0 0 11 5.500 5.500 0 0 0 0-11Z",
  compass: "M12 2a10 10 0 1 1 0 20 10 10 0 0 1 0-20Zm3.8 6.2-5.6 2-2 5.6 5.6-2 2-5.6Z",
  layers: "m12 3 9 5-9 5-9-5 9-5Zm-7.5 9L12 16l7.5-4 1.5.8-9 5-9-5 1.5-.8Zm0 4L12 20l7.5-4 1.5.8-9 5-9-5 1.5-.8Z",
  home: "M12 3 2.500 11.500H5V20h5.500v-5.500h3V20H19v-8.500h2.500L12 3Z",
  planet: "M12 6.500a5.500 5.500 0 1 1 0 11 5.500 5.500 0 0 1 0-11ZM2.500 12c0-1.900 4.200-3.500 9.500-3.500s9.500 1.600 9.500 3.500-4.200 3.500-9.500 3.500S2.500 13.900 2.500 12Zm2 0c0 .6 3.300 1.600 7.500 1.600s7.500-1 7.500-1.600-3.300-1.600-7.500-1.600S4.500 11.400 4.500 12Z",
  calendar: "M7 2.500v2H5.500A2.500 2.500 0 0 0 3 7v11.500A2.500 2.500 0 0 0 5.500 21h13a2.500 2.500 0 0 0 2.500-2.500V7a2.500 2.500 0 0 0-2.500-2.500H17v-2h-2v2H9v-2H7ZM5 10h14v8.500a.5.5 0 0 1-.5.500h-13a.5.5 0 0 1-.5-.5V10Z",
  settings: "M4 6h9v2H4V6Zm11-1h2v4h-2V5Zm2 1h3v2h-3V6ZM4 11h3v2H4v-2Zm5-1h2v4H9v-4Zm2 1h9v2h-9v-2ZM4 16h9v2H4v-2Zm11-1h2v4h-2v-4Zm2 1h3v2h-3v-2Z",
  map: "M9 4 3 6.200V20l6-2.200 6 2.200 6-2.200V4l-6 2.200L9 4Zm1 2.400 4 1.500v9.700l-4-1.500V6.400Z",
  pin: "M12 2a7 7 0 0 0-7 7c0 5 7 13 7 13s7-8 7-13a7 7 0 0 0-7-7Zm0 9.500a2.500 2.500 0 1 1 0-5 2.500 2.500 0 0 1 0 5Z",
  "chevron-left": "M14.500 5.500 8 12l6.500 6.500 1.500-1.500L11 12l5-5-1.500-1.500Z",
  "chevron-right": "M9.500 5.500 8 7l5 5-5 5 1.500 1.500L16 12 9.500 5.500Z",
  // Drawn for this system on the 24 grid: a triangle, two bars, and a ring that turns back on itself with an arrowhead.
  play: "M8 5v14l11-7L8 5Z",
  pause: "M6 5h4v14H6V5Zm8 0h4v14h-4V5Z",
  replay: "M12 5V2L8 6l4 4V7a6 6 0 1 1-6 6H4a8 8 0 1 0 8-8Z",
  // Drawn for this system on the 24 grid: two crossed bars, for closing a popup.
  close: "M6.500 5 5 6.500 10.500 12 5 17.500 6.500 19 12 13.500 17.500 19 19 17.500 13.500 12 19 6.500 17.500 5 12 10.500 6.500 5Z",
  telescope: "m3 11 12-6 2 4-12 6-2-4Zm13 2 5-2.5V14l-5 2.5V13ZM9 17l-3 4h2l2-3 2 3h2l-3-4H9Z",
  // CupertinoIcons.star_fill, cupertino_icons 1.0.8 U+F822: the startup spinner star. Exact font outline, centred/y-flipped into 24 units; MIT (public/licenses/cupertino-icons.txt).
  star: "M5.132812 22.312500Q4.570312 21.843750 4.898438 20.765625L7.007812 14.531250L1.617188 10.640625Q0.632812 9.984375 0.914062 9.234375Q1.148438 8.531250 2.320312 8.531250L8.882812 8.578125L10.898438 2.296875Q11.273438 1.171875 12.023438 1.171875Q12.773438 1.171875 13.148438 2.296875L15.164062 8.578125L21.726562 8.531250Q22.898438 8.531250 23.132812 9.234375Q23.367188 10.031250 22.429688 10.640625L17.039062 14.531250L19.148438 20.765625Q19.476562 21.843750 18.914062 22.312500Q18.257812 22.828125 17.320312 22.078125L12.023438 18.187500L6.726562 22.078125Q5.789062 22.828125 5.132812 22.312500Z",
};

export const Glyph = ({ name }: { name: GlyphName }) => (
  <svg viewBox="0 0 24 24" aria-hidden="true">
    <path d={GLYPHS[name]} fillRule="evenodd" />
  </svg>
);

export type TileTone = Tone | "space-grey";
const toneVar = (tone: TileTone): string =>
  tone === "space-grey" ? "var(--color-space-grey-300)" : `var(--color-${TONE_STOP[tone]})`;

/** Glass icon tile. Pass `pressed` for a toggle; `label` is the accessible name; `describedBy` points the tile at the
 * words it acts on, such as the info pill a Retry tile sits beside. */
export function AppIconTile({
  glyph,
  tone = "deep-space",
  size,
  label,
  pressed,
  disabled,
  describedBy,
  onClick,
}: {
  glyph: GlyphName;
  tone?: TileTone;
  size?: "sm" | "lg";
  label: string;
  pressed?: boolean;
  disabled?: boolean;
  describedBy?: string;
  onClick?: MouseEventHandler<HTMLButtonElement>;
}) {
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
