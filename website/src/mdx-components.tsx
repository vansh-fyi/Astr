import Link from "next/link";
import type { MDXComponents } from "mdx/types";
import {
  Children,
  isValidElement,
  type AnchorHTMLAttributes,
  type ComponentPropsWithoutRef,
  type ReactElement,
  type ReactNode,
} from "react";
import { CodeBlock } from "@/components/docs/code-block";
import { CodeTabs } from "@/components/docs/code-tabs";
import { DocNote, DocSection, DocTable, DocTiming } from "@/components/docs/documentation";
import { DartSource } from "@/components/docs/demos/dart-source";
import { CssSource } from "@/components/docs/demos/css-source";
import { FibonacciSpiral } from "@/components/docs/demos/fibonacci-spiral";
import { GradientPlayground } from "@/components/docs/demos/gradient-playground";
import { GoldenSplit, PaneDiagram, SizeTable } from "@/components/docs/demos/layout-demos";
import { LadderTable } from "@/components/docs/demos/ladder-table";
import { OpacityDemo } from "@/components/docs/demos/opacity-demo";
import { PaletteBento, PaletteCredits, PaletteGrid, PaletteStrip } from "@/components/docs/demos/palette-grid";
import { RatioTable } from "@/components/docs/demos/ratio-table";
import { SampleTable } from "@/components/docs/demos/sample-table";
import { RadiusScale, SpacingScale } from "@/components/docs/demos/spacing-scale";
import { ScaleSource } from "@/components/docs/demos/scale-source";
import { SourceExcerpt, SourceFile } from "@/components/docs/demos/source-file";
import { SkyCalculator, ZoneCalculator } from "@/components/docs/demos/sky-calculators";
import { AerosolLossTable, AuroraChanceTable, AuroraReferenceTable, AerosolMoonTable, ExtinctionTable, IacCheck, KernelParameters, KernelTable, MoonGrid, NaturalSkyTable, VectorStatus, VerdictCheckTable, ZoneAccuracyTable, ZoneLadderTable, ZonePlacesTable } from "@/components/docs/demos/sky-tables";
import { AppLadderAxis, AppMoonCostChart, AppNightStrip } from "@/components/app/science";
import { KernelFalloff } from "@/components/docs/viz/kernel-chart";
import { AppCardPair, AppCloudAqiRetryExample, AppCloudBar, AppCloudBarNarrow, AppConditionsCard, AppFrame, AppHeroRegion, AppHighlights, AppMoonCard, AppSkyHero, AppSkyState, AppStage, AppVisibilityCard } from "@/components/app/app-widgets";
import { AppCloudCoverGraph, AppConditionsGraph, AppLegend } from "@/components/app/app-graphs";
import { AppButton, AppIconTile } from "@/components/app/app-icons";
import { CssExcerpt, DartExcerpt, ReactExcerpt } from "@/components/app/source";
import { AppObjectGraph } from "@/components/app/app-object-graph";
import { AppCatalogueStatusPlayground } from "@/components/app/catalogue-status-example";
import { AppObservingFamilyPlayground } from "@/components/app/observing-family-example";
import { AppIssVisibilityPlayground } from "@/components/app/iss-visibility-example";
import { AppToggle } from "@/components/app/app-toggle";
import { AppNavBar } from "@/components/app/app-nav-bar";
import { AppTextField } from "@/components/app/app-text-field";
import { ObjectsSearchExample, Playground, TextFieldSubmitExample } from "@/components/app/playground";
import { ComponentPreview } from "@/components/app/component-playgrounds";
import { Gallery, Variants } from "@/components/app/showcase";
import { Flow } from "@/components/docs/viz/flow";
import { StopMatrix } from "@/components/docs/demos/stop-matrix";
import { TypeScale, TypeTable } from "@/components/docs/demos/type-scale";
import { DurationTable, EaseTable } from "@/components/docs/demos/time-demos";
import { DurationLanes, EasingPlot, ResonanceDemo, SkewPlot, SpringPlot } from "@/components/docs/demos/time-demos-client";
import { StartupHandoff } from "@/components/docs/demos/startup-handoff";

function MdxLink({ href = "", children, ...rest }: AnchorHTMLAttributes<HTMLAnchorElement>) {
  if (href.startsWith("/"))
    return <Link href={href}>{children}</Link>;
  return (
    <a href={href} {...rest}>
      {children}
    </a>
  );
}

function MdxPre({ children }: ComponentPropsWithoutRef<"pre">) {
  const child = Children.toArray(children).find(isValidElement) as
    | ReactElement<{ className?: string; children?: ReactNode }>
    | undefined;
  const className = child?.props.className ?? "";
  const lang = /language-([\w-]+)/.exec(className)?.[1];
  const code = Children.toArray(child?.props.children).join("");
  return <CodeBlock code={code} lang={lang} />;
}

export function useMDXComponents(components: MDXComponents): MDXComponents {
  return {
    ...components,
    DocSection,
    DocNote,
    DocTable,
    DocTiming,
    CodeBlock,
    CodeTabs,
    PaletteGrid,
    PaletteStrip,
    PaletteBento,
    PaletteCredits,
    LadderTable,
    SampleTable,
    CssSource,
    KernelFalloff,
    Flow,
    AppLadderAxis,
    AppMoonCostChart,
    AppNightStrip,
    AppCloudBar,
    AppCloudBarNarrow,
    AppCloudAqiRetryExample,
    AppCatalogueStatusPlayground,
    AppObservingFamilyPlayground,
    AppIssVisibilityPlayground,
    AppFrame,
    AppHeroRegion,
    AppConditionsCard,
    AppCardPair,
    AppHighlights,
    AppMoonCard,
    AppSkyHero,
    AppSkyState,
    AppStage,
    AppVisibilityCard,
    AppCloudCoverGraph,
    AppConditionsGraph,
    AppLegend,
    Gallery,
    Playground,
    ComponentPreview,
    AppNavBar,
    AppTextField,
    ObjectsSearchExample,
    TextFieldSubmitExample,
    AppToggle,
    AppObjectGraph,
    CssExcerpt,
    DartExcerpt,
    ReactExcerpt,
    AppButton,
    AppIconTile,
    Variants,
    SourceFile,
    SourceExcerpt,
    SkyCalculator,
    ZoneCalculator,
    ExtinctionTable,
    AerosolLossTable,
    AuroraChanceTable,
    AuroraReferenceTable,
    NaturalSkyTable,
    AerosolMoonTable,
    IacCheck,
    KernelParameters,
    KernelTable,
    MoonGrid,
    VectorStatus,
    VerdictCheckTable,
    ZoneAccuracyTable,
    ZoneLadderTable,
    ZonePlacesTable,
    ScaleSource,
    DartSource,
    OpacityDemo,
    StopMatrix,
    GradientPlayground,
    FibonacciSpiral,
    RatioTable,
    SpacingScale,
    RadiusScale,
    TypeScale,
    TypeTable,
    PaneDiagram,
    GoldenSplit,
    SizeTable,
    DurationTable,
    EaseTable,
    DurationLanes,
    EasingPlot,
    SkewPlot,
    SpringPlot,
    ResonanceDemo,
    StartupHandoff,
    p: ({ children }) => <p className="docs-description">{children}</p>,
    h3: ({ children }) => <h3>{children}</h3>,
    a: MdxLink,
    pre: MdxPre,
  };
}
