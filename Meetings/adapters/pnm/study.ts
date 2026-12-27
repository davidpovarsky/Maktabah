import { RoomEvent, type Room } from 'livekit-client';
import { create, toBinary } from '@bufbuild/protobuf';
import { ExternalDisplayLinkReqSchema, ExternalDisplayLinkTask } from 'plugnmeet-protocol-js';
import { attachCards } from './cards';
import { encodeStudyEvent, parseStudyEvent, STUDY_TOPIC } from './studyCore';

const v1 = 'itorah.study.anchor.v1';
const utf8 = new TextEncoder();
export function packets(state: any, user: string, room: string, requested: unknown) {
  const event = parseStudyEvent(state.study?.event);
  const request = parseStudyEvent(requested);
  if (
    !event.ok ||
    !request.ok ||
    state.ended ||
    state.roomID !== room ||
    state.self?.identity !== user ||
    state.self?.admission !== 'admitted' ||
    state.presenterIdentity !== user ||
    event.value.presenterID !== user ||
    event.value.roomID !== room ||
    state.presenterEpoch !== event.value.presenterEpoch ||
    state.studySequence !== event.value.sequence ||
    encodeStudyEvent(request.value) !== encodeStudyEvent(event.value)
  )
    return [];
  const out = [{ topic: STUDY_TOPIC, data: utf8.encode(encodeStudyEvent(event.value)) }];
  const { bookID, locationID } = event.value.anchor;
  const sequence = Number(event.value.sequence);
  if (
    Number.isSafeInteger(sequence) &&
    utf8.encode(bookID).length <= 256 &&
    utf8.encode(locationID).length <= 512
  )
    out.push({
      topic: v1,
      data: utf8.encode(JSON.stringify({ version: 1, bookID, locationID, sequence })),
    });
  return out;
}
// Upstream reads the whole room metadata and writes it back for every change. While a room starts,
// its room_started webhook and whiteboard button do that too, and either can undo a link that has
// just started. Start it again until it has stayed active for `settled` checks in a row.
export async function keepStarted(
  isActive: () => unknown,
  start: () => Promise<unknown>,
  { checks = 60, settled = 12, delay = 250 } = {},
) {
  for (let i = 0, quiet = 0; i < checks && quiet < settled; i++) {
    if (isActive()) quiet++;
    else {
      quiet = 0;
      await start();
    }
    await new Promise((resolve) => setTimeout(resolve, delay));
  }
}
export function attachStudy(room: Room) {
  const session = JSON.parse(sessionStorage.getItem('itorah.meeting') || 'null');
  if (!session) return;
  const { roomID, identity, sessionToken } = session;
  const url = new URL('/study', location.origin);
  url.searchParams.set('room', roomID);
  const active = () =>
    room.name === roomID &&
    room.localParticipant.identity === identity &&
    room.state === 'connected';
  const state = async () => {
    const res = await fetch('/api/meetings/v2/rooms/' + encodeURIComponent(roomID) + '/state', {
      headers: { Authorization: 'Bearer ' + sessionToken },
      redirect: 'error',
      cache: 'no-store',
    });
    if (!res.ok) throw Error('Study authorization failed');
    return res.json();
  };
  const launch = async () => {
    if (!active() || session.role !== 'host') return;
    const { store } = await import('../store');
    const current = store.getState().session.currentRoom;
    const features = current.metadata?.roomFeatures?.displayExternalLinkFeatures;
    if (current.roomId !== roomID || !features?.isAllow || features.isActive) return;
    const confirmed = await state();
    if (
      confirmed.ended ||
      confirmed.self?.identity !== identity ||
      confirmed.self?.role !== 'host' ||
      confirmed.self?.admission !== 'admitted' ||
      !active()
    )
      return;
    const { default: api } = await import('./api/plugNmeetAPI');
    const body = create(ExternalDisplayLinkReqSchema, {
      task: ExternalDisplayLinkTask.START_EXTERNAL_LINK,
      url: url.href,
    });
    const payload = toBinary(ExternalDisplayLinkReqSchema, body);
    await keepStarted(
      () =>
        !active() ||
        store.getState().session.currentRoom.metadata?.roomFeatures?.displayExternalLinkFeatures
          ?.isActive,
      () => api('externalDisplayLink', payload, false, 'application/protobuf', 'arraybuffer'),
    );
  };
  const publish = async (e: MessageEvent) => {
    if (
      !active() ||
      e.origin !== location.origin ||
      e.data?.type !== 'itorah.study.publish' ||
      e.data.roomID !== roomID
    )
      return;
    const frame = document.querySelector<HTMLIFrameElement>(
      '.external-display-link-wrapper iframe',
    );
    if (
      !frame?.contentWindow ||
      frame.contentWindow !== e.source ||
      frame.src !== url.href ||
      frame.contentWindow.location.href !== url.href
    )
      return;
    const current = await state();
    for (const packet of packets(current, identity, roomID, e.data.event)) {
      if (!active()) return;
      await room.localParticipant.publishData(packet.data, { reliable: true, topic: packet.topic });
    }
  };
  const receive = (e: MessageEvent) => {
    void publish(e).catch(() => console.warn('Study publication unavailable'));
  };
  room.once(RoomEvent.Connected, () => {
    void launch().catch(() => console.warn('Study launch unavailable'));
  });
  window.addEventListener('message', receive);
  const detachCards = attachCards(room, session, active);
  room.once(RoomEvent.Disconnected, () => {
    window.removeEventListener('message', receive);
    detachCards();
  });
  let last = 0;
  room.on(RoomEvent.DataReceived, (_data, participant, _kind, topic) => {
    if (
      !active() ||
      !participant ||
      (topic !== v1 && topic !== STUDY_TOPIC) ||
      Date.now() - last < 200
    )
      return;
    last = Date.now();
    // An RTC packet is only an invalidation hint. The reader loads its own authenticated snapshot.
    const frame = document.querySelector<HTMLIFrameElement>(
      '.external-display-link-wrapper iframe',
    );
    if (frame?.src === url.href)
      frame.contentWindow?.postMessage({ type: 'itorah.study.refresh', roomID }, location.origin);
  });
}
