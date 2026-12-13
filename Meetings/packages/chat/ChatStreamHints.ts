import type {Room, TextStreamReader} from 'livekit-client';
import {isBoundedID} from '../communication-core';

export const CHAT_CHANGED_TOPIC = 'itorah.meetings.chat.changed.v1';
export const CHAT_HINT_MAX_BYTES = 256;
export type ChatChangedHint = {protocolVersion:1;roomID:string};
const byteLength = (value:string) => new TextEncoder().encode(value).byteLength;

export function parseChatChangedHint(value:string, roomID:string):ChatChangedHint|null {
  if (!isBoundedID(roomID) || byteLength(value)>CHAT_HINT_MAX_BYTES) return null;
  let parsed:unknown;
  try { parsed=JSON.parse(value); } catch { return null; }
  if (typeof parsed!=='object' || parsed===null || Array.isArray(parsed)) return null;
  const record=parsed as Record<string,unknown>,keys=Object.keys(record);
  if (keys.length!==2 || !keys.includes('protocolVersion') || !keys.includes('roomID') ||
      record.protocolVersion!==1 || record.roomID!==roomID) return null;
  return {protocolVersion:1,roomID};
}

/** An RTC hint never contains a message, identity, recipient, or mutation ID. */
export function encodeChatChangedHint(roomID:string):string {
  if (!isBoundedID(roomID)) throw new TypeError('Invalid chat room');
  const value=JSON.stringify({protocolVersion:1,roomID});
  if (byteLength(value)>CHAT_HINT_MAX_BYTES) throw new TypeError('Chat hint too large');
  return value;
}

/** Reads a small finite hint and cancels oversized, incomplete, or aborted streams. */
export async function readChatChangedHint(reader:TextStreamReader,roomID:string,signal:AbortSignal):Promise<ChatChangedHint|null> {
  reader.signal=signal;
  const iterator=reader[Symbol.asyncIterator]();
  let complete=false,value='',size=0;
  try {
    if (signal.aborted || reader.info.topic!==CHAT_CHANGED_TOPIC ||
        (reader.info.size!==undefined && (!Number.isSafeInteger(reader.info.size) ||
          reader.info.size<1 || reader.info.size>CHAT_HINT_MAX_BYTES))) return null;
    while (true) {
      const next=await iterator.next();
      if (next.done) { complete=true;break; }
      if (signal.aborted || typeof next.value!=='string') return null;
      size+=byteLength(next.value);
      if (size>CHAT_HINT_MAX_BYTES) return null;
      value+=next.value;
    }
    if (signal.aborted || (reader.info.size!==undefined && size!==reader.info.size)) return null;
    return parseChatChangedHint(value,roomID);
  } catch { return null; }
  finally { if (!complete) await iterator.return?.().catch(()=>{}); }
}

/** Call only with a successful canonical mutation response; private mutations stay on REST. */
export async function publishPublicChatChange(room:Room,roomID:string,identity:string,committed:{roomID:string;recipientIdentity:string|null}):Promise<boolean> {
  if (committed.roomID!==roomID || committed.recipientIdentity!==null ||
      room.state!=='connected' || room.name!==roomID || room.localParticipant.identity!==identity) return false;
  try {
    await room.localParticipant.sendText(encodeChatChangedHint(roomID),{topic:CHAT_CHANGED_TOPIC,compress:false});
    return true;
  } catch { return false; } // A failed hint never reverses a committed message; polling recovers it.
}
