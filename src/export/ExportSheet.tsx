import { useId } from "react";
import { ModalDialog } from "../components/ModalDialog";

interface Props {
  bookTitle: string;
  onExport: (format: "markdown" | "anki") => void;
  onClose: () => void;
}

export function ExportSheet({ bookTitle: _bookTitle, onExport, onClose }: Props) {
  const titleId = useId();

  return (
    <ModalDialog
      dialogClassName="bottom-sheet-overlay"
      ariaLabelledBy={titleId}
      onClose={onClose}
    >
      <div className="bottom-sheet">
        <h3 id={titleId} className="bottom-sheet-title">导出笔记</h3>
        <div className="bottom-sheet-actions">
          <button
            type="button"
            className="soft-button pressable bottom-sheet-export-btn"
            onClick={() => onExport("markdown")}
          >
            Markdown (.md)
          </button>
          <button
            type="button"
            className="soft-button pressable bottom-sheet-export-btn"
            onClick={() => onExport("anki")}
          >
            Anki TSV (.tsv)
          </button>
        </div>
        <button type="button" className="soft-button pressable bottom-sheet-cancel" onClick={onClose}>
          取消
        </button>
      </div>
    </ModalDialog>
  );
}
