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
  source?: { shareID: string; anchor: unknown };
  attachments?: string[];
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

class Ended extends Error {}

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
  if (!response.ok) {
    const reason = await response.json().catch(() => ({}));
    const code = reason.error?.code || reason.error || reason.code;
    if (
      response.status === 401 ||
      response.status === 410 ||
      (response.status === 403 &&
        ['membership_revoked', 'room_forbidden', 'admission_required'].includes(code))
    )
      throw new Ended(
        response.status === 410
          ? 'notifications.room-disconnected-room-ended'
          : 'notifications.room-disconnected-participant-removed',
      );
    throw Error('Chat request failed');
  }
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
  template.innerHTML = msg.message.replace(/<\/p>\n$/i, '</p>').replace(/<br\s*\/?>/gi, '\n');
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

export function sourceLinks(row: Row) {
  if (row.deleted) return '';
  const he = document.documentElement?.lang?.startsWith('he');
  const ids = (row.attachments || []).map((_, i) => String(i));
  if (row.source) ids.unshift('source');
  return ids
    .map((id) => {
      const a = document.createElement('a');
      a.className = 'attachment-message';
      a.href = '/pnm/#study/' + encodeURIComponent(row.id) + '/' + id;
      a.textContent =
        id === 'source'
          ? he
            ? 'פתיחת מקור'
            : 'Open source'
          : (he ? 'פתיחת קובץ' : 'Open file') + ' ' + (Number(id) + 1);
      return '<br>' + a.outerHTML;
    })
    .join('');
}

async function openSource(link: HTMLAnchorElement) {
  const s = session();
  const [, key, index] = link.hash.slice(1).split('/');
  const row = rows.get(decodeURIComponent(key));
  if (!s || !row || row.deleted || row.roomID !== s.roomID) return;
  const res = await fetch('/api/meetings/v2/rooms/' + encodeURIComponent(s.roomID) + '/shares', {
    headers: { Authorization: 'Bearer ' + s.sessionToken },
    redirect: 'error',
    cache: 'no-store',
  });
  if (!res.ok || rows.get(row.id) !== row) return;
  const fileID = index === 'source' ? undefined : row.attachments?.[Number(index)];
  const { shares } = await res.json();
  const share = shares.find((entry: { id: string; fileID?: string }) =>
    index === 'source' ? entry.id === row.source?.shareID : !!fileID && entry.fileID === fileID,
  );
  const frame = document.querySelector<HTMLIFrameElement>('.external-display-link-wrapper iframe');
  const url = new URL('/study', location.origin);
  url.searchParams.set('room', s.roomID);
  if (!share || frame?.src !== url.href || frame.contentWindow?.location.href !== url.href) return;
  frame.contentWindow.postMessage(
    {
      type: 'itorah.study.open',
      roomID: s.roomID,
      shareID: share.id,
      anchor: index === 'source' ? row.source?.anchor : share.anchor,
    },
    location.origin,
  );
}

if (typeof document !== 'undefined')
  document.addEventListener(
    'click',
    (event) => {
      const link =
        event.target instanceof Element ? event.target.closest('a.attachment-message') : null;
      if (
        !(link instanceof HTMLAnchorElement) ||
        link.origin !== location.origin ||
        link.pathname !== '/pnm/' ||
        !/^#study\/[a-zA-Z0-9_-]+\/(source|[0-7])$/.test(link.hash)
      )
        return;
      event.preventDefault();
      void openSource(link).catch(() => console.warn('Study link unavailable'));
    },
    true,
  );

let refresh: (() => void) | undefined;
export function requestChatSync() {
  refresh?.();
}

export async function subscribe(
  room: string,
  user: string,
  closed: () => boolean,
  accept: (msg: ChatMessage) => Promise<void>,
  onEnd: (reason: string) => Promise<void>,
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
        message: el.innerHTML.replace(/\n/g, '<br>') + sourceLinks(row),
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
  let pending = false;
  let wake: (() => void) | undefined;
  refresh = () => {
    if (closed() || apply !== ingest) return;
    if (wake) wake();
    else pending = true;
  };
  apply = ingest;
  while (!closed()) {
    if (apply !== ingest) return;
    pending = false;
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
    } catch (error) {
      if (error instanceof Ended) {
        if (apply === ingest) {
          apply = undefined;
          refresh = undefined;
          drafts.clear();
          rows.clear();
          if (session()?.sessionToken === s.sessionToken) {
            sessionStorage.removeItem('itorah.meeting');
            sessionStorage.removeItem('itorah.transition');
          }
          await onEnd(error.message);
        }
        return;
      }
      /* Retry the unacknowledged page. */
    }
    if (pending || closed() || apply !== ingest) continue;
    await new Promise<void>((resolve) => {
      wake = () => {
        clearTimeout(timer);
        wake = undefined;
        resolve();
      };
      const timer = setTimeout(wake, 2000);
    });
  }
  if (apply === ingest) {
    apply = undefined;
    refresh = undefined;
  }
}

export function offerAttachment(files: File[], audience: string, roomID: string, user?: string) {
  const s = session();
  if (
    !s ||
    !user ||
    user !== s.identity ||
    roomID !== s.roomID ||
    files.length !== 1 ||
    !audience ||
    audience === user ||
    files[0].size < 1 ||
    files[0].size > 20 * 1024 * 1024 ||
    !['text/plain', 'image/jpeg', 'image/png', 'image/webp', 'application/pdf'].includes(
      files[0].type,
    )
  )
    return false;
  const frame = document.querySelector<HTMLIFrameElement>('.external-display-link-wrapper iframe');
  const url = new URL('/study', location.origin);
  url.searchParams.set('room', roomID);
  if (
    !frame?.contentWindow ||
    frame.src !== url.href ||
    frame.contentWindow.location.href !== url.href
  )
    return false;
  frame.contentWindow.postMessage(
    {
      type: 'itorah.study.attachment',
      roomID,
      file: files[0],
      ...(audience === 'public' ? {} : { recipientIdentity: audience }),
    },
    location.origin,
  );
  return true;
}
