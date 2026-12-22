import { util } from '@kit.ArkTS';
import { medalContributions, medalProgress } from 'libhsda_core.so';
import { MEDALS, MedalAward, MedalContribution, MedalDefinition, MedalSnapshot } from '../model/Medal';

export class MedalProgress {
  static credit(state: MedalSnapshot, seconds: number): void {
    if (!state.medalWriter) state.medalWriter = util.generateRandomUUID(false);
    if (seconds <= 0) return;
    const part = state.contributions.find((item: MedalContribution): boolean => item.installationId === state.medalWriter);
    if (part) part.seconds += seconds;
    else state.contributions.push(new MedalContribution(state.medalWriter, seconds));
    state.earnedSeconds += seconds;
  }

  static parts(state: MedalSnapshot): MedalContribution[] {
    if (state.contributions?.length > 0) {
      return state.contributions.map((part: MedalContribution): MedalContribution =>
        new MedalContribution(part.installationId, part.seconds));
    }
    return state.earnedSeconds > 0 ? [new MedalContribution('legacy', state.earnedSeconds)] : [];
  }

  private static date(awards: MedalAward[], id: string): number {
    const award = awards.find((item: MedalAward): boolean => item.medalId === id);
    return award === undefined ? 0 : award.historical ? -1 : award.unlockedAt;
  }

  private static calculate(state: MedalSnapshot, historical: boolean, incoming?: MedalSnapshot): Float64Array {
    const rows = new Float64Array(MEDALS.length * 3);
    for (let i = 0; i < MEDALS.length; i++) {
      const medal = MEDALS[i];
      rows[3 * i] = medal.hours * 3600;
      rows[3 * i + 1] = MedalProgress.date(state.awards, medal.id);
      rows[3 * i + 2] = incoming ? MedalProgress.date(incoming.awards, medal.id) : 0;
    }
    return new Float64Array(medalProgress(rows, state.earnedSeconds, incoming?.earnedSeconds ?? 0,
      historical ? -1 : Date.now()));
  }

  static level(state: MedalSnapshot): number {
    return MedalProgress.calculate(state, true)[1];
  }

  static rebuildFromLocal(state: MedalSnapshot, seconds: number): void {
    const previous = state.awards;
    state.awards = [];
    const parts = state.contributions.filter((part: MedalContribution): boolean => Number.isFinite(part.seconds));
    state.earnedSeconds = MedalProgress.combineParts(state, parts);
    MedalProgress.credit(state, seconds - state.earnedSeconds);
    state.statsBaseline = seconds;
    MedalProgress.unlock(state, true);
    state.awards = state.awards.map((award: MedalAward): MedalAward =>
      previous.find((saved: MedalAward): boolean => saved.medalId === award.medalId) ?? award);
    if (!state.awards.some((award: MedalAward): boolean => award.medalId === state.selectedMedalId)) {
      state.selectedMedalId = '';
    }
  }

  static unlock(state: MedalSnapshot, historical: boolean, incoming?: MedalSnapshot): number {
    const result = MedalProgress.calculate(state, historical, incoming);
    state.earnedSeconds = result[0];
    for (let i = 0; i < MEDALS.length; i++) {
      const date = result[i + 3];
      if (date === 0) continue;
      const id = MEDALS[i].id;
      const award = state.awards.find((item: MedalAward): boolean => item.medalId === id);
      if (award === undefined) state.awards.push(new MedalAward(id, Math.max(0, date), date < 0));
      else if (date > 0) {
        award.historical = false;
        award.unlockedAt = date;
      }
    }
    return result[2];
  }

  private static combineParts(state: MedalSnapshot, parts: MedalContribution[]): number {
    const ids = parts.map((part: MedalContribution): string => part.installationId);
    const values = new Float64Array(parts.map((part: MedalContribution): number => part.seconds));
    const result = new Float64Array(medalContributions(ids, values));
    state.contributions = [];
    for (let at = 1; at < result.length; at += 2) {
      state.contributions.push(new MedalContribution(ids[result[at]], result[at + 1]));
    }
    return result[0];
  }

  static merge(state: MedalSnapshot, incoming: MedalSnapshot): void {
    const parts = MedalProgress.parts(state).concat(MedalProgress.parts(incoming));
    state.earnedSeconds = Math.max(state.earnedSeconds, MedalProgress.combineParts(state, parts));
    MedalProgress.unlock(state, true, incoming);
    for (const award of incoming.awards) {
      if (!MEDALS.some((def: MedalDefinition): boolean => def.id === award.medalId) &&
        !state.awards.some((item: MedalAward): boolean => item.medalId === award.medalId)) {
        state.awards.push(new MedalAward(award.medalId, award.unlockedAt, award.historical));
      }
    }
    if ((incoming.selectedAt ?? 0) >= state.selectedAt) {
      state.selectedMedalId = incoming.selectedMedalId;
      state.selectedAt = incoming.selectedAt ?? 0;
    }
  }
}
