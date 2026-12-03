"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useRef, useState, type PointerEvent, type ReactNode, type RefObject } from "react";
import { DOCS_GROUPS } from "@/lib/docs-nav";
import { Glyph } from "@/components/app/app-icons";
import { AstrMark, Wordmark } from "./brand";
import { KofiFab, StoreTiles } from "./store-buttons";
import "./docs-mobile.css";

/** The page list. A search query filters it in place: groups with no matching page drop out. */
function DocumentationNav({ query, onNavigate }: { query: string; onNavigate?: () => void }) {
  const pathname = usePathname();
  const needle = query.trim().toLowerCase();
  const groups = DOCS_GROUPS.map((group) => ({
    ...group,
    links: needle
      ? group.links.filter((link) => `${link.label} ${group.name}`.toLowerCase().includes(needle))
      : group.links,
  })).filter((group) => group.links.length > 0);
  return (
    <nav aria-label="Documentation">
      {groups.map((group) => (
        <div className="docs-nav-group" key={group.name}>
          <h2>{group.name}</h2>
          {group.links.map((link) => (
            <Link
              key={link.href}
              href={link.href}
              aria-current={pathname === link.href ? "page" : undefined}
              onClick={onNavigate}
            >
              {link.label}
            </Link>
          ))}
        </div>
      ))}
      {groups.length === 0 && <p className="docs-nav-empty">No pages found for “{query.trim()}”.</p>}
    </nav>
  );
}

/** The search field on the text field material. Typing filters the list below it; the cross clears the query and
 * brings the whole list back. */
function SearchField({
  query,
  onQuery,
  inputRef,
}: {
  query: string;
  onQuery: (query: string) => void;
  inputRef?: RefObject<HTMLInputElement | null>;
}) {
  return (
    <div className="app-ui app-field docs-search">
      <span className="app-field-control">
        <Glyph name="search" />
        <input
          ref={inputRef}
          type="text"
          aria-label="Search pages"
          placeholder="Search…"
          value={query}
          onChange={(event) => onQuery(event.target.value)}
          onKeyDown={(event) => {
            if (event.key !== "Escape") return;
            // Escape clears the query first; only an empty field gives Escape back to the menu.
            if (query) {
              event.stopPropagation();
              onQuery("");
            } else event.currentTarget.blur();
          }}
        />
        {query && (
          <button type="button" className="docs-search-clear" aria-label="Clear search" onClick={() => onQuery("")}>
            <Glyph name="close" />
          </button>
        )}
      </span>
    </div>
  );
}

/** Drag distance, as a share of the sheet's height, past which letting go closes it. */
const SWIPE_CLOSE_SHARE = 0.25;

export function DocsShell({ children }: { children: ReactNode }) {
  const pathname = usePathname();
  const [query, setQuery] = useState("");
  const sidebarSearch = useRef<HTMLInputElement>(null);
  const menuSearch = useRef<HTMLInputElement>(null);
  const menuButton = useRef<HTMLButtonElement>(null);
  const menu = useRef<HTMLDivElement>(null);
  // The phone menu is a bottom sheet under the header, so the hamburger stays in place and closes it.
  const [menuOpen, setMenuOpen] = useState(false);
  const focusSearchOnOpen = useRef(false);
  // How far the sheet is dragged down; null when no drag is under way.
  const [dragY, setDragY] = useState<number | null>(null);
  const dragStart = useRef(0);

  const closeMenu = () => {
    setMenuOpen(false);
    setDragY(null);
    menuButton.current?.focus();
  };

  // ⌘K puts the cursor in the search: the sidebar's on desktop, the menu's on phones (opening the menu first).
  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (!((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k")) return;
      event.preventDefault();
      const sidebar = sidebarSearch.current;
      if (sidebar && sidebar.offsetParent !== null) {
        sidebar.focus();
        sidebar.select();
        return;
      }
      if (menuSearch.current && menuSearch.current.offsetParent !== null) {
        menuSearch.current.focus();
        return;
      }
      focusSearchOnOpen.current = true;
      setMenuOpen(true);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  // While the menu is open, move focus into it and let Escape close it.
  useEffect(() => {
    if (!menuOpen) return;
    if (focusSearchOnOpen.current) menuSearch.current?.focus();
    else menu.current?.focus();
    focusSearchOnOpen.current = false;
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== "Escape") return;
      setMenuOpen(false);
      setDragY(null);
      menuButton.current?.focus();
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [menuOpen]);

  // Swipe down on the sheet's grab area to close it. Short drags spring back.
  const onGrabDown = (event: PointerEvent<HTMLDivElement>) => {
    dragStart.current = event.clientY;
    event.currentTarget.setPointerCapture(event.pointerId);
    setDragY(0);
  };
  const onGrabMove = (event: PointerEvent<HTMLDivElement>) => {
    if (dragY === null) return;
    setDragY(Math.max(0, event.clientY - dragStart.current));
  };
  const onGrabEnd = () => {
    if (dragY === null) return;
    const height = menu.current?.offsetHeight ?? 0;
    if (dragY > height * SWIPE_CLOSE_SHARE) closeMenu();
    else setDragY(null);
  };

  return (
    <div className="docs-root">
      <div className="docs-glow" aria-hidden="true">
        <span className="gradient-moffat [--grad-color:var(--color-deep-space-300)]" />
        <span className="gradient-moffat [--grad-color:var(--color-deep-space-200)]" />
      </div>
      <a className="docs-skip" href="#documentation-content">
        Skip to content
      </a>
      <div className="docs-header-blur" aria-hidden="true">
        <div /><div /><div /><div /><div /><div />
      </div>
      <header className="docs-header">
        <Link className="docs-logo" href="/">
          <AstrMark size={34} />
          <Wordmark />
        </Link>
        <div className="docs-header-tools">
          <StoreTiles />
          <button
            ref={menuButton}
            type="button"
            className="app-ui app-tile"
            aria-label={menuOpen ? "Close navigation" : "Open navigation"}
            aria-expanded={menuOpen}
            aria-controls="docs-menu"
            onClick={() => (menuOpen ? closeMenu() : setMenuOpen(true))}
          >
            {/* Three bars while closed, a cross while the sheet is open: the same stroke, in the same spot. */}
            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.25" aria-hidden="true">
              <path d={menuOpen ? "M6 6l12 12M18 6 6 18" : "M4 6h16M4 12h16M4 18h16"} />
            </svg>
          </button>
        </div>
      </header>
      <KofiFab />
      <div className="docs-workspace">
        <aside className="docs-sidebar">
          <div className="docs-sidebar-head">
            <Link className="docs-logo" href="/">
              <AstrMark size={34} />
              <Wordmark />
            </Link>
            <SearchField query={query} onQuery={setQuery} inputRef={sidebarSearch} />
          </div>
          <div className="docs-sidebar-scroll">
            <DocumentationNav query={query} />
          </div>
        </aside>
        <main
          id="documentation-content"
          key={pathname}
          className="docs-content"
          tabIndex={-1}
        >
          {children}
        </main>
      </div>
      {menuOpen && <div className="docs-menu-backdrop" aria-hidden="true" onClick={closeMenu} />}
      <div
        ref={menu}
        id="docs-menu"
        className={`app-ui app-modal app-sheet docs-menu${dragY !== null ? " is-dragging" : ""}`}
        role="dialog"
        aria-modal="true"
        aria-label="Documentation navigation"
        tabIndex={-1}
        hidden={!menuOpen}
        style={dragY ? { transform: `translateY(${dragY}px)` } : undefined}
      >
        <div
          className="docs-menu-grab"
          onPointerDown={onGrabDown}
          onPointerMove={onGrabMove}
          onPointerUp={onGrabEnd}
          onPointerCancel={onGrabEnd}
        >
          <div className="app-sheet-handle" aria-hidden="true" />
        </div>
        <SearchField query={query} onQuery={setQuery} inputRef={menuSearch} />
        <div className="docs-menu-scroll">
          <DocumentationNav query={query} onNavigate={() => setMenuOpen(false)} />
        </div>
      </div>
    </div>
  );
}
