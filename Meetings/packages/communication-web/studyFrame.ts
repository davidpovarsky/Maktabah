import type { SessionView, Session } from './api';

export function frameToken(event: Pick<MessageEvent,'origin'|'source'|'data'>, parent: Window, origin: string, roomID: string) {
  if (!roomID || event.origin !== origin || event.source !== parent || event.data?.type !== 'itorah.study.session') return;
  const session = event.data.session;
  if (session?.roomID !== roomID || typeof session.sessionToken !== 'string' || !session.sessionToken) return;
  return session.sessionToken as string;
}

// Only the authenticated service can identify the participant and grant membership.
export function admittedSession(view: SessionView, roomID: string, sessionToken: string): Session | undefined {
  const { room, member, sessionExpiresAt, serverURL } = view;
  if (room.roomID !== roomID || room.ended || member.admission !== 'admitted' ||
      !(sessionExpiresAt > Date.now()) || !(room.expiresAt > Date.now())) return;
  return {apiVersion:2, roomID, sessionToken, sessionExpiresAt, serverURL, token:null, inviteCode:null,
    identity:member.identity, hostIdentity:room.hostIdentity, admission:'admitted',
    role:member.role === 'host' ? 'host' : 'participant'};
}
