import katex from "katex";
import Link from "next/link";
import { Fragment, type ReactNode } from "react";
import { durationMs } from "@/lib/time";
import { StoreButtons } from "./store-buttons";

export interface DocMeta {
  title: string;
  description: string;
  /** Eyebrow above the title. Defaults to the colour system. */
  group?: string;
  sections: { id: string; title: string }[];
}

export function DocPage({
  meta,
  children,
}: {
  meta: DocMeta;
  children: ReactNode;
}) {
  return (
    <div className="docs-page">
      <article className="docs-article" tabIndex={0} aria-label={meta.title}>
        <header className="docs-page-header">
          <p className="docs-eyebrow">{meta.group ?? "Colour system"}</p>
          <h1>{meta.title}</h1>
          <p className="docs-lead">{meta.description}</p>
        </header>
        {children}
      </article>
      <aside className="docs-outline" aria-label="On this page">
        <div>
          <p>On this page</p>
          <nav>
            {meta.sections.map((section) => (
              <a key={section.id} href={`#${section.id}`}>
                {section.title}
              </a>
            ))}
          </nav>
          <StoreButtons />
        </div>
      </aside>
    </div>
  );
}

export function DocSection({
  id,
  title,
  description,
  children,
}: {
  id: string;
  title: string;
  description?: string;
  children?: ReactNode;
}) {
  return (
    <section id={id} className="docs-section">
      <h2>
        <a href={`#${id}`}>
          {title}
          <span aria-hidden="true">#</span>
        </a>
      </h2>
      {description && <p className="docs-description">{description}</p>}
      {children}
    </section>
  );
}

export function DocNote({ children }: { children: ReactNode }) {
  return <aside className="docs-note">{children}</aside>;
}

export function DemoFrame({
  controls,
  caption,
  children,
}: {
  controls?: ReactNode;
  caption?: string;
  children: ReactNode;
}) {
  return (
    <div className="docs-example">
      {controls && <div className="docs-example-controls">{controls}</div>}
      <div className="docs-preview">{children}</div>
      {caption && (
        <p className="docs-example-caption">
          <span>{caption}</span>
        </p>
      )}
    </div>
  );
}

/**
 * The pieces an identifier may break between: after a dot, a bracket, a slash, or a dash that follows a letter or
 * digit. A leading `--` stays with its first word. Each piece is kept whole (`.docs-token`, no wrapping), so a
 * token breaks only at these points, and only when its table has no room for it unbroken.
 */
function tokenPieces(text: string): string[] {
  const pieces: string[] = [];
  let current = "";
  for (let i = 0; i < text.length; i++) {
    const c = text[i];
    current += c;
    const atBreak = ".([/".includes(c) || (c === "-" && /[A-Za-z0-9]/.test(text[i - 1] ?? "") && i < text.length - 1);
    if (atBreak) {
      pieces.push(current);
      current = "";
    }
  }
  if (current) pieces.push(current);
  return pieces;
}

function Token({ text }: { text: string }) {
  const pieces = tokenPieces(text);
  return (
    <>
      {pieces.map((piece, i) => (
        <Fragment key={i}>
          <span className="docs-token">{piece}</span>
          {i < pieces.length - 1 && <wbr />}
        </Fragment>
      ))}
    </>
  );
}

/** Code in a cell. A span breaks at its spaces and between the pieces of an identifier, never inside a piece. */
function CodeSpan({ text }: { text: string }) {
  return (
    <code>
      {text.split(/(\s+)/).map((chunk, i) =>
        chunk === "" || /^\s+$/.test(chunk) ? chunk : <Token key={i} text={chunk} />,
      )}
    </code>
  );
}

/** A CSS custom property, a `Class.member` or an `AstrName`, with an optional call or index: always code. */
const IDENTIFIER =
  /^(?:--[a-z][\w-]*|[A-Z][A-Za-z0-9]*[a-z][A-Za-z0-9]*(?:\.[A-Za-z_]\w*)+(?:\([^\s]*\)|\[[^\s\]]*\])*|Astr[A-Za-z0-9]*\([^\s]*\))$/;

/** Plain cell text with every identifier turned into code, so page arrays need no backticks. */
function codeIdentifiers(text: string): ReactNode[] {
  return text.split(/(\s+)/).flatMap((chunk, i): ReactNode[] => {
    const core = chunk.replace(/[,;:.]+$/, "");
    if (!IDENTIFIER.test(core)) return [chunk];
    const trail = chunk.slice(core.length);
    return trail
      ? [<CodeSpan key={i} text={core} />, trail]
      : [<CodeSpan key={i} text={core} />];
  });
}

/** Renders $math$ (KaTeX, so a bad formula fails the build), `code`, **bold** and [text](/path) inside a cell. */
function inline(text: string): ReactNode {
  return text.split(/(\$[^$]+\$|`[^`]+`|\*\*[^*]+\*\*|\[[^\]]+\]\([^)]+\))/g).map((part, i) => {
    if (part.length > 2 && part.startsWith("$") && part.endsWith("$")) {
      const html = katex.renderToString(part.slice(1, -1), { throwOnError: true });
      return <span key={i} dangerouslySetInnerHTML={{ __html: html }} />;
    }
    if (part.startsWith("`") && part.endsWith("`")) return <CodeSpan key={i} text={part.slice(1, -1)} />;
    if (part.startsWith("**") && part.endsWith("**")) return <strong key={i}>{part.slice(2, -2)}</strong>;
    const link = /^\[([^\]]+)\]\(([^)]+)\)$/.exec(part);
    if (link) {
      return link[2].startsWith("/") ? (
        <Link key={i} href={link[2]}>
          {link[1]}
        </Link>
      ) : (
        <a key={i} href={link[2]}>
          {link[1]}
        </a>
      );
    }
    return <Fragment key={i}>{codeIdentifiers(part)}</Fragment>;
  });
}

/**
 * A table from plain arrays, because the markdown pipeline has no table syntax. Cells may use `code` and **bold**.
 * Every cell carries its column head as `data-label`; below the narrow container the shell stacks each row as
 * label and value pairs (`data-stack`) instead of scrolling the table sideways. The caption sits outside the
 * scrolling box, so it is never wider than the column.
 */
export function DocTable({
  head,
  rows,
  caption,
}: {
  head: string[];
  rows: string[][];
  caption?: string;
}) {
  const table = (
    <div className="docs-table-wrap">
      <table className="docs-table" data-stack role="table">
        <thead role="rowgroup">
          <tr role="row">
            {head.map((h) => (
              <th key={h} role="columnheader">
                {h}
              </th>
            ))}
          </tr>
        </thead>
        <tbody role="rowgroup">
          {rows.map((row, i) => (
            <tr key={i} role="row">
              {row.map((cell, j) => (
                <td key={j} role="cell" data-label={head[j]}>
                  <span className="docs-cell">{inline(cell)}</span>
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
  if (!caption) return table;
  return (
    <figure className="docs-table-figure">
      {table}
      <figcaption className="docs-table-caption">{caption}</figcaption>
    </figure>
  );
}

/** The interface steps of the Time page, f13 to f144 (f1 to f8 are for the derivation only). */
export type TimingStep = "f13" | "f21" | "f34" | "f55" | "f89" | "f144";

/** The curves of the Time page; `linear` is only for the Mag-stepped fade and a continuous turn. */
export type TimingCurve = "orbit-in" | "orbit-out" | "orbit-in-out" | "spring" | "spring-soft" | "linear";

export interface TimingRow {
  /** What moves, in a few words. Cells take `code`, **bold** and [links](/path) like a table. */
  moves: string;
  step: TimingStep;
  curve: TimingCurve;
}

/** The Dart name of each curve, from the naming contract of the Time page. */
const DART_CURVE: Record<TimingCurve, string> = {
  "orbit-in": "AstrCurves.orbitIn",
  "orbit-out": "AstrCurves.orbitOut",
  "orbit-in-out": "AstrCurves.orbitInOut",
  spring: "AstrCurves.spring",
  "spring-soft": "AstrCurves.springSoft",
  linear: "AstrCurves.linear",
};

/**
 * The Timing section of a component page, from steps and curves, never from typed numbers: each row shows its step
 * with the millisecond figure read from the Time port (`durationMs`), so a page cannot disagree with the rule.
 * Pass `none` for a component that does not move; it says so, and that reduced motion changes nothing.
 * The bouncy spring is valid only at f89, so any other pairing fails the build.
 */
export function DocTiming({
  rows,
  reduced,
  note,
  none,
}: {
  rows?: TimingRow[];
  /** What reduced motion does, one sentence. */
  reduced?: string;
  /** An introductory sentence above the table, for a timeline that is more than a list of steps. */
  note?: string;
  /** The reason a static component does not move; a section with `none` has no table. */
  none?: string;
}) {
  const link = "See the [Time](/time#rules) page for the steps and the curves.";
  if (none !== undefined) {
    return (
      <p>
        {inline(`${none} Reduced motion changes nothing. ${link}`)}
      </p>
    );
  }
  const list = rows ?? [];
  for (const row of list) {
    if ((row.curve === "spring" || row.curve === "spring-soft") && row.step !== "f89") {
      throw new Error(`DocTiming: the spring curves are valid only at f89, not at ${row.step} (${row.moves})`);
    }
  }
  return (
    <>
      {note && <p>{inline(note)}</p>}
      <DocTable
        head={["What moves", "Step", "Curve", "Dart"]}
        rows={list.map((row) => [
          row.moves,
          `${row.step}, ${durationMs(Number(row.step.slice(1)))} ms, \`--time-${row.step}\``,
          row.curve === "linear" ? "`linear`" : `\`--ease-${row.curve}\``,
          `\`AstrTime.${row.step}\`, \`${DART_CURVE[row.curve]}\``,
        ])}
      />
      <p>{inline(reduced ? `${reduced} ${link}` : link)}</p>
    </>
  );
}
