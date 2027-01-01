import { expect, test } from "@playwright/test";

test("shows the setup state without Supabase credentials", async ({ page }) => {
  await page.goto("/home");
  await expect(page.getByRole("heading", { name: /Connect Supabase/i })).toBeVisible();
});
