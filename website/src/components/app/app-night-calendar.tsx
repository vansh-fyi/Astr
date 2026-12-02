"use client";

import { useState } from "react";
import { AppSheet } from "./app-feedback";
import { AppHitTarget } from "./app-foundations";
import { AppButton, AppIconTile } from "./app-icons";

const monthName = new Intl.DateTimeFormat("en", { month: "long", year: "numeric", timeZone: "UTC" });
const fullDate = new Intl.DateTimeFormat("en", { dateStyle: "full", timeZone: "UTC" });
const weekday = new Intl.DateTimeFormat("en", { weekday: "short", timeZone: "UTC" });

function civilDate(year: number, month: number, day = 1) {
  return new Date(Date.UTC(year, month, day));
}

export function AppNightCalendar({ selected, today, first, last, onSelect }: {
  selected: Date;
  today: Date;
  first: Date;
  last: Date;
  onSelect: (date: Date) => void;
}) {
  const [month, setMonth] = useState(() => {
    const initial = selected < first ? first : selected > last ? last : selected;
    return civilDate(initial.getUTCFullYear(), initial.getUTCMonth());
  });
  const year = month.getUTCFullYear();
  const index = month.getUTCMonth();
  const previous = civilDate(year, index - 1);
  const next = civilDate(year, index + 1);
  const offset = month.getUTCDay();
  const days = civilDate(year, index + 1, 0).getUTCDate();

  return (
    <div className="app-calendar">
      <div className="app-calendar-head">
        <AppHitTarget><AppIconTile size="sm" tone="space-grey" glyph="chevron-left" label="Previous month" disabled={month <= first} onClick={() => setMonth(previous)} /></AppHitTarget>
        <span className="app-label-md" aria-live="polite">{monthName.format(month)}</span>
        <AppHitTarget><AppIconTile size="sm" tone="space-grey" glyph="chevron-right" label="Next month" disabled={next > last} onClick={() => setMonth(next)} /></AppHitTarget>
      </div>
      <div className="app-calendar-scroll">
        <div className="app-calendar-grid">
          {Array.from({ length: 7 }, (_, column) => {
            const label = weekday.format(civilDate(2026, 0, 4 + column));
            return <span className="app-label-sm" key={label} aria-hidden="true">{label}</span>;
          })}
          {Array.from({ length: offset }, (_, column) => <span key={`blank-${column}`} aria-hidden="true" />)}
          {Array.from({ length: days }, (_, dayIndex) => {
            const day = dayIndex + 1;
            const date = civilDate(year, index, day);
            const isToday = +date === +today;
            const label = isToday ? `Today, ${fullDate.format(date)}` : fullDate.format(date);
            return (
              <div className="app-calendar-day" data-today={isToday || undefined} key={day}>
                {date < first || date > last
                  ? <span className="app-label-md" aria-label={`${label}, outside selection range`}>{day}</span>
                  : <AppHitTarget><AppButton variant="glass" tone={+date === +selected ? "deep-space" : "space-grey"} size="sm" rounded snug selected={+date === +selected} ariaLabel={label} onClick={() => onSelect(date)}>{String(day)}</AppButton></AppHitTarget>}
              </div>
            );
          })}
        </div>
      </div>
    </div>
  );
}

export function AppNightCalendarPreview() {
  const today = civilDate(2026, 9, 28);
  const [selected, setSelected] = useState(today);
  const [open, setOpen] = useState(false);
  return (
    <>
      <AppButton variant="glass" size="sm" rounded onClick={() => setOpen(true)}>
        {new Intl.DateTimeFormat("en", { month: "short", day: "numeric", timeZone: "UTC" }).format(selected)}
      </AppButton>
      <AppSheet open={open} title="Choose a night" subtitle="10 days either side of today" expand={false} onClose={() => setOpen(false)}>
        {open && <AppNightCalendar selected={selected} today={today} first={civilDate(2026, 9, 18)} last={civilDate(2026, 10, 7)} onSelect={(date) => {
          setSelected(date);
          setOpen(false);
        }} />}
      </AppSheet>
    </>
  );
}
