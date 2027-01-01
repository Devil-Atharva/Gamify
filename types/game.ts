export const difficulties = ["easy", "medium", "hard", "epic"] as const;

export type Difficulty = (typeof difficulties)[number];
export type MissionStatus = "pending" | "completed" | "expired";

export interface PlayerSummary {
  id: string;
  displayName: string;
  username: string;
  title: string;
  avatarInitial: string;
  level: number;
  totalXp: number;
  coins: number;
  currentStreak: number;
  longestStreak: number;
  rank: string;
  timezone: string;
  soundEnabled: boolean;
  reducedMotion: boolean;
}

export interface SkillSummary {
  id: string;
  name: string;
  icon: string;
  xp: number;
  level: number;
  nextLevelXp: number;
}

export interface MissionSummary {
  id: string;
  occurrenceId: string;
  title: string;
  description: string | null;
  difficulty: Difficulty;
  estimatedMinutes: number | null;
  dueLabel: string;
  status: MissionStatus;
  skillNames: string[];
  notes: string | null;
  resources: Array<{
    kind: "image" | "pdf" | "youtube" | "playlist";
    label: string;
    url: string;
  }>;
}

export interface DashboardData {
  mode: "live";
  player: PlayerSummary;
  missions: MissionSummary[];
  skills: SkillSummary[];
  quote: string | null;
  leaderboard: LeaderboardEntry[];
  weeklyBoss: { title: string; description: string | null; rewardXp: number } | null;
}

export interface LeaderboardEntry {
  id: string;
  username: string;
  displayName: string;
  avatarInitial: string;
  level: number;
  totalXp: number;
}

export interface CompletionReward {
  xp: number;
  coins: number;
  level: number;
  rank: string;
  streak: number;
  skillAwards: Array<{ name: string; xp: number }>;
  achievements: string[];
}
