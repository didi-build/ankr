import eslint from "@eslint/js";
import globals from "globals";
import tseslint from "typescript-eslint";

export default tseslint.config(
  {
    ignores: ["node_modules/", "dist/", "coverage/", "test-results/", "app/"],
  },
  eslint.configs.recommended,
  ...tseslint.configs.recommended,
  {
    files: ["**/*.{js,mjs,cjs,ts}"],
    languageOptions: {
      ecmaVersion: 2022,
      globals: globals.node,
    },
  },
  {
    // The gallery's code, which runs in the browser: its components, and its screen entries under
    // screens/ and in exploration option folders, with the option's own components (ADR 0120),
    // and the prototype build under demo/ (docs/prototype.md).
    files: [
      "gallery/**/*.{ts,tsx}",
      "src/app/**/*.{ts,tsx}",
      "demo/**/*.{ts,tsx}",
      "components/**/*.{ts,tsx}",
      "screens/**/*.{ts,tsx}",
      "design/*/*/options/*/**/*.{ts,tsx}",
    ],
    languageOptions: {
      ecmaVersion: 2022,
      globals: globals.browser,
      parserOptions: {
        ecmaFeatures: { jsx: true },
      },
    },
  },
);
