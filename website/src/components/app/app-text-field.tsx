"use client";

import { useId, useRef, useState, type MouseEvent, type RefObject } from "react";
import "./app-ui.css";
import { AppHitTarget } from "./app-foundations";
import { AppIconTile, Glyph, type GlyphName } from "./app-icons";
import { TONE_STOP, type Tone } from "./tokens";

type FieldElement = HTMLInputElement | HTMLTextAreaElement;

/**
 * Escape on a clearable field. With text in the field it empties it and stops there: the default is prevented (a search
 * input would clear itself natively), the event stops propagating, `clear` runs and the result is true. With an empty
 * field it returns false and leaves the event untouched, so Escape reaches the container and a menu or sheet closes.
 */
export function escapeClears(
  event: { key: string; preventDefault: () => void; stopPropagation: () => void },
  text: string,
  clear: () => void,
): boolean {
  if (event.key !== "Escape" || text === "") return false;
  event.preventDefault();
  event.stopPropagation();
  clear();
  return true;
}

type KeyEvent = { key: string; repeat?: boolean; nativeEvent?: { isComposing?: boolean }; preventDefault: () => void; stopPropagation: () => void };

/**
 * Whether a key press submits a single-line field: Enter pressed once (not a held repeat) and not confirming an input
 * method's composition.
 */
export function submitsOn(event: Pick<KeyEvent, "key" | "repeat" | "nativeEvent">): boolean {
  return event.key === "Enter" && !event.repeat && !event.nativeEvent?.isComposing;
}

/**
 * The Text field's clear button: the small icon tile (34) in space grey with the close glyph, inside the 55 hit target,
 * so a press anywhere in the 55 square clears. Its accessible name is Clear. A press calls `onClear` and puts keyboard
 * focus back in `field`. Render it as the last child of `.app-field-control`, only while the field holds text; the
 * `.app-field-clear` role sets the 55 hit area into the 55 control without growing it.
 */
export function AppTextFieldClear({ onClear, field }: { onClear: () => void; field: RefObject<FieldElement | null> }) {
  return (
    <span className="app-field-clear">
      <AppHitTarget>
        <AppIconTile
          glyph="close"
          size="sm"
          tone="space-grey"
          label="Clear"
          onClick={() => {
            onClear();
            field.current?.focus();
          }}
        />
      </AppHitTarget>
    </span>
  );
}

/**
 * A text field on the glass material: a label above, the control with an optional leading glyph, and a line of help
 * or error text below. Focus draws the tone on the border. `multiline` makes it a textarea. Pass `value` and
 * `onChange` to control it, or `defaultValue` to let it keep its own text.
 *
 * `clearable` offers the clear button (AppTextFieldClear) on a single-line field at the default size: it is drawn only
 * while the field is enabled and holds text, a press empties the field, reports "" through `onChange` and keeps focus in
 * the field, and Escape does the same (on an empty field Escape is left to the container). A small field is 34 tall and
 * cannot hold the 55 hit area, and a multiline note should not be discarded by one press, so there `clearable` draws
 * nothing.
 *
 * `onSubmit` makes a single-line field submit. Enter, which a phone keyboard labels Search (the input's `enterKeyHint`),
 * calls it once with the text and leaves the field focused with its text kept. Typing, clearing and leaving the field
 * submit nothing, a held key repeats nothing, and Enter while an input method is composing text only confirms the
 * composition. A multiline field keeps Enter for a new line and never submits. This is the web twin of the Flutter
 * `onSubmitted`.
 *
 * The root is a div with a `<label htmlFor>` above the control, not a label around it: a button inside a label is invalid
 * HTML and its name would join the input's accessible name ("Location Clear"). A press on the control's padding or glyph
 * still puts focus in the field.
 */
export function AppTextField({
  label,
  type = "text",
  placeholder,
  help,
  error,
  glyph,
  size,
  tone = "deep-space",
  multiline,
  value,
  defaultValue,
  onChange,
  onSubmit,
  disabled,
  clearable = false,
}: {
  label: string;
  type?: "text" | "search" | "email" | "number";
  placeholder?: string;
  help?: string;
  error?: string;
  glyph?: GlyphName;
  size?: "sm";
  tone?: Tone;
  multiline?: boolean;
  value?: string;
  defaultValue?: string;
  onChange?: (value: string) => void;
  onSubmit?: (value: string) => void;
  disabled?: boolean;
  clearable?: boolean;
}) {
  const id = useId();
  const field = useRef<FieldElement | null>(null);
  const [own, setOwn] = useState(defaultValue ?? "");
  const text = value === undefined ? own : value;
  const offered = clearable && !multiline && size !== "sm";
  const setText = (next: string) => {
    if (value === undefined) setOwn(next);
    onChange?.(next);
  };
  const clear = () => setText("");
  const submits = onSubmit !== undefined && !multiline && !disabled;
  const common = {
    id,
    placeholder,
    disabled,
    value: text,
    "aria-invalid": error ? true : undefined,
    onChange: (event: { target: { value: string } }) => setText(event.target.value),
    onKeyDown:
      offered || submits
        ? (event: KeyEvent) => {
            if (offered && escapeClears(event, text, clear)) return;
            if (submits && submitsOn(event)) {
              event.preventDefault();
              onSubmit?.(text);
            }
          }
        : undefined,
  };
  // A press on the control's padding or glyph focuses the field, as the old label root did.
  const focusField = (event: MouseEvent<HTMLSpanElement>) => {
    const target = event.target as Element;
    if (target === field.current || target.closest(".app-field-clear")) return;
    event.preventDefault();
    field.current?.focus();
  };
  const cls = ["app-ui app-field", size && `is-${size}`, error && "is-error", offered && "is-clearable"].filter(Boolean).join(" ");
  return (
    <div className={cls} style={{ ["--tone" as string]: `var(--color-${TONE_STOP[tone]})` }}>
      <label htmlFor={id} className="app-label-md">{label}</label>
      <span className="app-field-control" onMouseDown={focusField}>
        {glyph && <Glyph name={glyph} />}
        {multiline ? (
          <textarea rows={3} ref={(node) => { field.current = node; }} {...common} />
        ) : (
          <input type={type} enterKeyHint={submits ? "search" : undefined} ref={(node) => { field.current = node; }} {...common} />
        )}
        {offered && !disabled && text !== "" && <AppTextFieldClear onClear={clear} field={field} />}
      </span>
      {(error || help) && <span className="app-label-sm app-field-help">{error ?? help}</span>}
    </div>
  );
}
