import { describe, expect, it } from "vitest";

import {
  calculateReward,
  cumulativeXpForLevel,
  getLevel,
  getRank,
  getXpProgress,
  streakCoinMultiplier,
  xpToNextLevel,
} from "@/lib/progression";

describe("progression rules", () => {
  it("keeps early levels quick and scales required XP", () => {
    expect(xpToNextLevel(1)).toBe(50);
    expect(xpToNextLevel(10)).toBeGreaterThan(xpToNextLevel(2));
    expect(cumulativeXpForLevel(2)).toBe(50);
    expect(getLevel(49)).toBe(1);
    expect(getLevel(50)).toBe(2);
  });

  it("uses the canonical rank ladder", () => {
    expect(getRank(1)).toBe("Lost Wanderer");
    expect(getRank(10)).toBe("Explorer");
    expect(getRank(100)).toBe("Ascended");
  });

  it("awards fixed XP and streak-scaled coins", () => {
    expect(calculateReward("easy", 0)).toEqual({ xp: 10, coins: 3 });
    expect(calculateReward("hard", 7)).toEqual({ xp: 50, coins: 18 });
    expect(calculateReward("epic", 30, 2)).toEqual({ xp: 200, coins: 38 });
    expect(streakCoinMultiplier(3)).toBe(1.05);
  });

  it("returns a bounded XP bar", () => {
    const progress = getXpProgress(620);
    expect(progress.level).toBeGreaterThan(1);
    expect(progress.percent).toBeGreaterThanOrEqual(0);
    expect(progress.percent).toBeLessThanOrEqual(100);
  });
});
