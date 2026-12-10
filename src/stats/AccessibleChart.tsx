import { useId, useState } from "react";
import type * as React from "react";
import { SegmentedControl } from "../components/SegmentedControl";
import { resolveChartViewMode, type ChartViewMode } from "./statsChartUtils";

export interface AccessibleChartProps {
  title: string;
  summary: string;
  chartLabel: string;
  tableLabel: string;
  switcherAriaLabel: string;
  headingLevel?: "h2" | "h3";
  className?: string;
  defaultMode?: ChartViewMode;
  mode?: ChartViewMode;
  onModeChange?: (mode: ChartViewMode) => void;
  renderChart: (summaryId: string) => React.ReactNode;
  renderTable: (summaryId: string) => React.ReactNode;
}

export function AccessibleChart({
  title,
  summary,
  chartLabel,
  tableLabel,
  switcherAriaLabel,
  headingLevel = "h2",
  className,
  defaultMode = "chart",
  mode,
  onModeChange,
  renderChart,
  renderTable
}: AccessibleChartProps) {
  const [internalMode, setInternalMode] = useState<ChartViewMode>(defaultMode);
  const activeMode = mode ?? internalMode;
  const baseId = useId();
  const headingId = `${baseId}-heading`;
  const summaryId = `${baseId}-summary`;
  const Heading = headingLevel;

  const handleModeChange = (nextValue: string) => {
    const nextMode = resolveChartViewMode(nextValue);
    if (mode === undefined) {
      setInternalMode(nextMode);
    }
    onModeChange?.(nextMode);
  };

  return (
    <section
      className={className ? `accessible-chart ${className}` : "accessible-chart"}
      aria-labelledby={headingId}
    >
      <div className="accessible-chart-header">
        <div className="accessible-chart-heading-group">
          <Heading id={headingId} className="stats-section-label">
            {title}
          </Heading>
          <p id={summaryId} className="accessible-chart-summary">
            {summary}
          </p>
        </div>
        <SegmentedControl
          className="accessible-chart-switcher"
          value={activeMode}
          options={[
            ["chart", chartLabel],
            ["table", tableLabel]
          ]}
          ariaLabel={switcherAriaLabel}
          onChange={handleModeChange}
        />
      </div>

      {activeMode === "chart" ? (
        <div className="accessible-chart-visual">{renderChart(summaryId)}</div>
      ) : (
        <div
          className="accessible-chart-table-wrap"
          tabIndex={0}
          role="region"
          aria-label={`${title} ${tableLabel}`}
          aria-describedby={summaryId}
        >
          {renderTable(summaryId)}
        </div>
      )}
    </section>
  );
}
