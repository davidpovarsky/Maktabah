'use client';
import React from 'react';
import {Track} from 'livekit-client';
import {
 ParticipantTile,VideoTrack,TrackMutedIndicator,ConnectionQualityIndicator,
 ParticipantPlaceholder,isTrackReference,type TrackReferenceOrPlaceholder
} from '@livekit/components-react';
import {MonitorUp} from 'lucide-react';
import type {Locale} from '@itorah/web/api';
import {tr} from '../../../packages/design-system/i18n';

/** Downstream composition only: LiveKit owns tracks, mute state, quality and tile behavior. */
export default function StudyParticipantTile({track,displayName,locale}:{track:TrackReferenceOrPlaceholder;displayName?:string;locale:Locale}){
 const candidate=displayName?.trim()||(track.participant.name?.trim()!==track.participant.identity?track.participant.name?.trim():undefined);
 const name=candidate||tr(locale,'participant');
 const initials=candidate?.split(/\s+/u).slice(0,2).map(word=>Array.from(word).find(letter=>/\p{L}|\p{N}/u.test(letter))??'').join('').toLocaleUpperCase();
 const camera=track.source===Track.Source.Camera;
 const cameraOff=locale==='he'?'המצלמה כבויה':'Camera off';
 const microphoneOff=locale==='he'?'המיקרופון כבוי':'Microphone off';
 const quality=locale==='he'?'איכות החיבור':'Connection quality';
 const screen=locale==='he'?'שיתוף מסך':'Screen share';
 return <ParticipantTile trackRef={track} data-testid="participant-tile" aria-label={name}>
  {isTrackReference(track)&&<VideoTrack trackRef={track}/>}
  <div className="lk-participant-placeholder study-participant-placeholder" aria-hidden="true">
   <span className="participant-avatar">{initials||<ParticipantPlaceholder/>}</span>
   <span className="participant-camera-state">{cameraOff}</span>
  </div>
  <div className="lk-participant-metadata">
   <div className="lk-participant-metadata-item participant-caption">
    {camera?<TrackMutedIndicator trackRef={{participant:track.participant,source:Track.Source.Microphone}} show="muted" title={microphoneOff} aria-label={microphoneOff}/>:<MonitorUp size={15} aria-label={screen}/>}
    <span className="lk-participant-name" data-testid="participant-display-name" title={name}>
     <bdi>{name}</bdi>{track.participant.isLocal&&<span className="participant-self"> · {tr(locale,'you')}</span>}
    </span>
   </div>
   <ConnectionQualityIndicator className="lk-participant-metadata-item" title={quality} aria-label={quality}/>
  </div>
 </ParticipantTile>;
}
