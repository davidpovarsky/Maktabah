import {sameSource,type StudyAnchorV2} from '../communication-core';
import type {Share,Message} from './api';

export function chatSource(share:Share,anchor:StudyAnchorV2,identity:string,clientID:string){
  if(!share.rights.canShare || !(share.expiresAt>Date.now()) ||
    (share.recipientIdentity && share.ownerIdentity!==identity) ||
    !sameSource(share.anchor,anchor) || share.anchor.contentType!==anchor.contentType ||
    share.anchor.fileID!==anchor.fileID)return;
  return {clientID,text:share.title,source:{shareID:share.id,anchor},
    ...(share.fileID?{attachments:[share.fileID]}:{}),
    ...(share.recipientIdentity?{recipientIdentity:share.recipientIdentity}:{})};
}

export function matchesChatReceipt(row:Message, body:NonNullable<ReturnType<typeof chatSource>>,roomID:string,identity:string){
  return !!row.id && row.clientID===body.clientID && row.roomID===roomID && row.senderIdentity===identity &&
    row.recipientIdentity===(body.recipientIdentity??null) && row.source?.shareID===body.source.shareID &&
    sameSource(row.source.anchor,body.source.anchor) && row.source.anchor.locationID===body.source.anchor.locationID &&
    row.attachments.length===(body.attachments?.length??0) && row.attachments[0]===body.attachments?.[0];
}
