import type { ReaderApi } from "./types";

declare global {
  interface Window {
    readerApi: ReaderApi;
  }
}
