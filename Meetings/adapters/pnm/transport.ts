import { create } from '@bufbuild/protobuf';
import { ChatMessageSchema, ChatMetaSchema, type ChatMessage } from 'plugnmeet-protocol-js';

type Row = {
  roomID: string;
  id: string;
  text: string;
  revision: number;
  createdAt: number;
  updatedAt: number;
  senderIdentity: string;
  recipientIdentity?: string;
  deleted: boolean;
  replyTo?: string;
};
type Page = {
  nextCursor?: string;
  messages: Row[];
  revisionCursor: number;
  nextRevision: number;
  hasMore: boolean;
};
type Scope = { roomID: string; identity: string; sessionToken: string; sessionExpiresAt: number };
const session = (): Scope => JSON.parse(sessionStorage.getItem('itorah.meeting') || 'null');
const rows = new Map<string, Row>();
const drafts = new Map<string, string>();
let apply: ((row: Row) => Promise<void>) | undefined;

export function transition(token: string) {
  if (!token || location.protocol !== 'https:' || window.top !== window)
    throw Error('Invalid transition');
  sessionStorage.setItem(
    'itorah.transition',
    JSON.stringify({ token, expiry: Date.now() + 15000 }),
  );
  return location.origin + '/pnm/';
}
export function consumeTransition() {
  const raw = sessionStorage.getItem('itorah.transition');
  sessionStorage.removeItem('itorah.transition');
  if (!raw) return undefined;
  const { token, expiry } = JSON.parse(raw);
  if (
    location.protocol !== 'https:' ||
    window.top !== window ||
    location.pathname !== '/pnm/' ||
    !Number.isSafeInteger(expiry) ||
    expiry <= Date.now() ||
    expiry > Date.now() + 15000
  )
    return null;
  return token;
}

async function api(s: Scope, path: string, body?: unknown) {
  const response = await fetch(
    '/api/meetings/v2/rooms/' +
      encodeURIComponent(s.roomID) +
      (path === '/members' ? path : '/chat' + path),
    {
      method: body ? 'POST' : 'GET',
      cache: 'no-store',
      redirect: 'error',
      headers: { Authorization: 'Bearer ' + s.sessionToken, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    },
  );
  if (!response.ok) throw Error('Chat request failed');
  return response.json();
}

export async function send(msg: ChatMessage, room: string, user: string) {
  const s = session();
  if (
    !apply ||
    s.roomID !== room ||
    s.identity !== user ||
    (user !== msg.fromUserId && !msg.meta?.isDeleted)
  )
    throw Error('Chat scope mismatch');
  const template = document.createElement('template');
  template.innerHTML = msg.message.replace(/<br\s*\/?>/gi, '\n');
  const text = template.content.textContent || '';
  const previous = rows.get(msg.id);
  const action = msg.meta?.isDeleted ? 'delete' : msg.meta?.editedAt ? 'edit' : '';
  if (action && !previous) throw Error('Missing chat revision');
  const draft = JSON.stringify([msg.toUserId, msg.meta?.replyToId, text]);
  const clientID = drafts.get(draft) || msg.id;
  if (!action) drafts.set(draft, clientID);
  const row: Row = await api(
    s,
    action ? '/' + encodeURIComponent(msg.id) + '/' + action : '',
    action === 'delete'
      ? {}
      : action === 'edit'
        ? { text, expectedRevision: previous!.revision }
        : {
            clientID,
            text,
            recipientIdentity: msg.toUserId || undefined,
            replyTo: msg.meta?.replyToId || undefined,
          },
  );
  if (
    !action &&
    (row.senderIdentity !== user || (row as Row & { clientID: string }).clientID !== clientID)
  )
    throw Error('Invalid chat receipt');
  await apply(row);
  if (!action) drafts.delete(draft);
}

export async function subscribe(
  room: string,
  user: string,
  closed: () => boolean,
  accept: (msg: ChatMessage) => Promise<void>,
) {
  const s = session();
  if (!s || room !== s.roomID || user !== s.identity) return;
  let cursor: number | undefined;
  const names = new Map<string, string>();
  let lastMembers = 0;
  const name = (id: string) =>
    names.get(id) ||
    (typeof document !== 'undefined' && document.documentElement?.lang?.startsWith('he')
      ? 'משתתף'
      : 'Participant');
  const ingest = async (row: Row) => {
    if (
      closed() ||
      row.roomID !== room ||
      (row.recipientIdentity && row.senderIdentity !== user && row.recipientIdentity !== user)
    )
      throw Error('Invalid chat scope');
    if ((rows.get(row.id)?.revision ?? -1) >= row.revision) return;
    const el = document.createElement('span');
    el.textContent = row.deleted ? '' : row.text;
    const reply = row.replyTo ? rows.get(row.replyTo) : undefined;
    await accept(
      create(ChatMessageSchema, {
        id: row.id,
        fromUserId: row.senderIdentity,
        fromName: name(row.senderIdentity),
        toUserId: row.recipientIdentity || undefined,
        isPrivate: !!row.recipientIdentity,
        sentAt: String(row.createdAt),
        message: el.innerHTML.replace(/\n/g, '<br>'),
        meta: create(ChatMetaSchema, {
          isDeleted: row.deleted,
          replyToId: row.replyTo || undefined,
          replyToName: reply ? name(reply.senderIdentity) : undefined,
          replyToText: reply?.deleted ? '' : reply?.text,
          editedAt: row.updatedAt > row.createdAt ? String(row.updatedAt) : undefined,
        }),
      }),
    );
    rows.set(row.id, row);
  };
  apply = ingest;
  while (!closed()) {
    if (apply !== ingest) return;
    try {
      if (Date.now() - lastMembers > 15000) {
        const roster = await api(s, '/members');
        for (const member of roster.members || []) names.set(member.identity, member.displayName);
        lastMembers = Date.now();
      }
      const page: Page = await api(
        s,
        cursor === undefined ? '?limit=100' : '?limit=100&afterRevision=' + cursor,
      );
      const next: number = cursor === undefined ? page.revisionCursor : page.nextRevision;
      if (!Number.isSafeInteger(next) || next < (cursor ?? 0)) throw Error('Invalid cursor');
      if (cursor === undefined) {
        const visited = new Set<string>();
        let before = page.nextCursor;
        while (before && !closed()) {
          if (visited.has(before)) throw Error('Invalid history cursor');
          visited.add(before);
          const earlier: Page = await api(s, '?limit=100&before=' + encodeURIComponent(before));
          page.messages.unshift(...earlier.messages);
          before = earlier.nextCursor;
        }
      }
      for (const row of page.messages) await ingest(row);
      const more = cursor !== undefined && next > cursor && page.hasMore;
      cursor = next;
      if (more) continue;
    } catch {
      /* Retry the unacknowledged page. */
    }
    await new Promise((resolve) => setTimeout(resolve, 2000));
  }
}
