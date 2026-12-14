import desktopPackage from "../../../package.json";
import {
  BarChart3,
  Download,
  ListMusic,
  Mic,
  Music2,
  Settings,
} from "lucide-react";
import { ArgyLogo } from "@/components/brand/ArgyLogo";
import { SmoothBadge } from "@/components/smoothui/SmoothBadge";
import { SmoothThemeToggle } from "@/components/smoothui/SmoothThemeToggle";
import {
  DESKTOP_NAVIGATION_ITEMS,
  type DesktopNavigationSection,
} from "@/domain/formatDurationTimestamp";
import { mergeClassNames } from "@/lib/mergeClassNames";

export interface DesktopSidebarNavProps {
  activeSection: DesktopNavigationSection;
  onSelectSection: (section: DesktopNavigationSection) => void;
  activeDownloadsCount?: number;
  appVersion?: string;
}

function SectionIcon({ section }: { section: DesktopNavigationSection }) {
  switch (section) {
    case "music":
      return <Music2 className="size-4" />;
    case "podcasts":
      return <Mic className="size-4" />;
    case "playlists":
      return <ListMusic className="size-4" />;
    case "downloads":
      return <Download className="size-4" />;
    case "stats":
      return <BarChart3 className="size-4" />;
    case "settings":
      return <Settings className="size-4" />;
  }
}

export function DesktopSidebarNav({
  activeSection,
  onSelectSection,
  activeDownloadsCount = 0,
  appVersion = desktopPackage.version,
}: DesktopSidebarNavProps) {
  return (
    <aside className="flex min-h-0 w-60 shrink-0 flex-col justify-between overflow-y-auto border-r border-border bg-card/70 p-4">
      <div className="flex flex-col gap-6">
        <div className="flex items-center gap-2.5 px-1">
          <ArgyLogo
            className="size-9 shrink-0 rounded-full ring-1 ring-border/70"
            decorative
          />
          <div>
            <p className="text-sm font-semibold tracking-tight text-foreground">
              Argy
            </p>
            <p className="font-mono text-[11px] text-muted-foreground">
              v{appVersion}
            </p>
          </div>
        </div>

        <nav aria-label="Navegação principal" className="flex flex-col gap-1">
          {DESKTOP_NAVIGATION_ITEMS.map((item) => {
            const isActive = item.id === activeSection;
            return (
              <button
                aria-current={isActive ? "page" : undefined}
                className={mergeClassNames(
                  "flex w-full cursor-pointer items-center justify-between gap-2 rounded-xl px-3 py-2 text-left text-sm font-medium transition-colors focus-visible:outline-2 focus-visible:outline-ring",
                  isActive
                    ? "bg-brand/15 text-brand"
                    : "text-muted-foreground hover:bg-secondary hover:text-foreground",
                )}
                key={item.id}
                onClick={() => onSelectSection(item.id)}
                type="button"
              >
                <span className="flex items-center gap-2.5">
                  <SectionIcon section={item.id} />
                  <span>{item.label}</span>
                </span>
                {item.id === "downloads" && activeDownloadsCount > 0 ? (
                  <SmoothBadge size="sm" variant="warning">
                    {activeDownloadsCount}
                  </SmoothBadge>
                ) : null}
              </button>
            );
          })}
        </nav>
      </div>

      <div className="border-t border-border pt-3">
        <SmoothThemeToggle className="w-full justify-between" />
      </div>
    </aside>
  );
}
