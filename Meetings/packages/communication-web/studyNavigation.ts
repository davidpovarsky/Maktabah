import {
  recordLocalStudyEvent,
  type StudyApplyResult,
  type StudySyncState,
} from '../communication-core';

/**
 * Record an authenticated canonical acknowledgement without replaying our own
 * earlier position into a reader that already has a local view. Shared state,
 * sequence and deduplication still advance through the unchanged core reducer.
 *
 * A fresh client without a visible anchor retains the normal restore behavior.
 * Call only after a canonical API response, never with a peer RTC payload.
 */
export function recordLocalStudyAcknowledgement(
  state: StudySyncState,
  input: unknown,
): StudyApplyResult {
  const result = recordLocalStudyEvent(state, input);
  if (!result.accepted || state.visibleAnchor === undefined) return result;
  return {
    ...result,
    state: {
      ...result.state,
      visibleAnchor: state.visibleAnchor,
      following: state.following,
    },
    applied: false,
    reason: 'local-position-preserved',
  };
}
