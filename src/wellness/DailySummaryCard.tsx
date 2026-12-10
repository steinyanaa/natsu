import { useId } from "react";
import { X } from "lucide-react";
import { ModalDialog } from "../components/ModalDialog";
import type { BookRecord, GoalStats } from "../types";

interface DailySummaryCardProps {
  book: BookRecord;
  sessionMinutes: number;
  goalStats?: GoalStats | null;
  onClose: () => void;
}

export function DailySummaryCard({ book, sessionMinutes, goalStats, onClose }: DailySummaryCardProps) {
  const percent = Math.round((book.progress?.percent ?? 0) * 100);
  const streak = goalStats?.streak ?? 0;
  const todayMins = goalStats?.todayMinutes ?? sessionMinutes;
  const titleId = useId();

  return (
    <ModalDialog
      dialogClassName="daily-summary-backdrop"
      ariaLabelledBy={titleId}
      onClose={onClose}
    >
      <div className="daily-summary-card">
        <button type="button" className="daily-summary-close" onClick={onClose} aria-label="关闭">
          <X size={16} />
        </button>
        <h3 id={titleId} className="daily-summary-title">📖 今日阅读</h3>
        <div className="daily-summary-stats">
          <div className="daily-stat">
            <span className="daily-stat-value">{todayMins}</span>
            <span className="daily-stat-label">分钟</span>
          </div>
          <div className="daily-stat">
            <span className="daily-stat-value">{percent}%</span>
            <span className="daily-stat-label">本书进度</span>
          </div>
          {streak > 0 && (
            <div className="daily-stat">
              <span className="daily-stat-value">{streak}</span>
              <span className="daily-stat-label">天连续</span>
            </div>
          )}
        </div>
        <div className="daily-summary-book">{book.title}</div>
      </div>
    </ModalDialog>
  );
}
