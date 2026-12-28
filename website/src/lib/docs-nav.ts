export const DOCS_GROUPS = [
  {
    name: "Colour system",
    links: [
      { href: "/", label: "Introduction" },
      { href: "/colour-stops", label: "Colour stops" },
      { href: "/opacity-ladder", label: "Opacity ladder" },
      { href: "/gradients", label: "Gradients" },
    ],
  },
  {
    name: "Proportion system",
    links: [
      { href: "/spacing", label: "Spacing" },
      { href: "/typography", label: "Typography" },
      { href: "/layout", label: "Layout and size" },
      { href: "/time", label: "Time" },
    ],
  },
  {
    name: "Components",
    links: [{ href: "/components", label: "Overview" }],
  },
  {
    name: "Actions",
    links: [
      { href: "/components/icon-tile", label: "Icon tile" },
      { href: "/components/button", label: "Button" },
      { href: "/components/toggle", label: "Toggle" },
    ],
  },
  {
    name: "Interface primitives",
    links: [
      { href: "/components/theme", label: "Theme" },
      { href: "/components/pressable", label: "Pressable" },
      { href: "/components/focus-and-hit-targets", label: "Focus and hit targets" },
    ],
  },
  {
    name: "Layout and data",
    links: [
      { href: "/components/screen", label: "Screen" },
      { href: "/components/startup", label: "Startup" },
      { href: "/components/list-row", label: "List row" },
      { href: "/components/choice-group", label: "Choice group" },
      { href: "/components/readout", label: "Readout" },
      { href: "/components/hourly-forecast", label: "Hourly forecast" },
      { href: "/components/search-group", label: "Search group" },
      { href: "/components/scope-line", label: "Scope line" },
      { href: "/components/guidance-card", label: "Guidance card" },
      { href: "/components/event-row", label: "Event row" },
      { href: "/components/event-list", label: "Event list" },
      { href: "/components/forecast-day-row", label: "Forecast day row" },
    ],
  },
  {
    name: "Feedback",
    links: [
      { href: "/components/status", label: "Status" },
      { href: "/components/toast", label: "Toast" },
      { href: "/components/sheet", label: "Sheet" },
      { href: "/components/dialog", label: "Dialog" },
    ],
  },
  {
    name: "Forms",
    links: [{ href: "/components/text-field", label: "Text field" }],
  },
  {
    name: "Sky Map",
    links: [
      { href: "/components/sky-map", label: "Sky Map" },
      { href: "/components/sky-map-header", label: "Sky Map header" },
      { href: "/components/sky-path-panel", label: "Sky path panel" },
      { href: "/components/sky-compass", label: "Sky compass" },
    ],
  },
  {
    name: "Navigation",
    links: [
      { href: "/components/nav-bar", label: "Nav bar" },
      { href: "/components/night-calendar", label: "Night calendar" },
    ],
  },
  {
    name: "Indicators",
    links: [
      { href: "/components/cloud-bar", label: "Cloud bar" },
      { href: "/components/sky-hero", label: "Sky hero" },
      { href: "/components/spinner", label: "Spinner" },
      { href: "/components/pill", label: "Pill" },
      { href: "/components/rating-bars", label: "Rating bars" },
    ],
  },
  {
    name: "Cards",
    links: [
      { href: "/components/visibility-card", label: "Visibility card" },
      { href: "/components/moon-card", label: "Moon card" },
      { href: "/components/conditions-card", label: "Conditions card" },
      { href: "/components/highlights", label: "Highlights feed" },
      { href: "/components/sky-state", label: "Sky state background" },
    ],
  },
  {
    name: "Graphs",
    links: [
      { href: "/components/conditions-graph", label: "Conditions graph" },
      { href: "/components/cloud-cover-graph", label: "Cloud cover graph" },
      { href: "/components/object-graph", label: "Object visibility graph" },
      { href: "/components/graph-primitives", label: "Graph primitives" },
      { href: "/components/graph-legend", label: "Graph legend" },
      { href: "/components/graph-chrome", label: "Graph chrome" },
    ],
  },
  {
    name: "Sky science",
    links: [
      { href: "/sky-science", label: "Overview" },
      { href: "/zone-scale", label: "Zone scale" },
      { href: "/light-pollution", label: "Light pollution data" },
      { href: "/sky-brightness", label: "Moonlight and sky brightness" },
      { href: "/sky-states", label: "Sky states" },
      { href: "/weather-clouds", label: "Weather and clouds" },
      { href: "/aurora-chance", label: "Aurora chance" },
      { href: "/planets-sky", label: "Planets and the sky" },
      { href: "/graphs", label: "Graphs" },
      { href: "/offline", label: "Offline and sync" },
      { href: "/catalogue-paths", label: "Catalogue lookup" },
    ],
  },
  {
    name: "Legal",
    links: [
      { href: "/privacy", label: "Privacy Policy" },
      { href: "/terms", label: "Terms of Service" },
      { href: "/accreditation", label: "Accreditation" },
    ],
  },
] as const;

/** Flat list with each link's group, for search. */
export const DOCS_LINKS = DOCS_GROUPS.flatMap((group) =>
  group.links.map((link) => ({ ...link, group: group.name })),
);
