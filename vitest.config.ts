import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    environment: "node",
    include: ["src/**/*.test.ts", "src/**/*.test.tsx", "electron/**/*.test.ts"],
    server: {
      deps: {
        inline: ["@material/material-color-utilities"]
      }
    }
  }
});
