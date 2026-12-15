/* Test-only generated-media driver. No camera or microphone is requested.
 * Uses the installed pristine official livekit-client browser distribution. */
(() => {
  const L = window.LivekitClient;
  L.setLogLevel('error');
  const state = {room:null, startedAt:0, joinedMs:null, publishedMs:null,
    events:[], videoFrames:{}, firstVideoMs:null, firstAudioMs:null,
    timer:null, stream:null, audio:null, oscillator:null, receiverAudio:null, analysers:{}, errors:[],
    receiverAudioResumeFailures:0};
  const contextInfo=context=>context?{state:context.state,currentTimeSeconds:context.currentTime,
    sampleRate:context.sampleRate,baseLatencySeconds:context.baseLatency??null,
    outputLatencySeconds:context.outputLatency??null}:null;
  const peak=analyser=>{
    const values=new Float32Array(analyser.fftSize);
    analyser.getFloatTimeDomainData(values);
    let value=0;for(const sample of values)value=Math.max(value,Math.abs(sample));
    return value;
  };
  const event = (type, value) => state.events.push({type, atMs:Math.round(performance.now()-state.startedAt), value});
  window.mediaAcceptance = {
    async start({url, token, index}) {
      state.startedAt = performance.now();
      state.room = new L.Room({adaptiveStream:false, dynacast:false,
        publishDefaults:{simulcast:false,videoCodec:'vp8',
          videoEncoding:{maxBitrate:80000,maxFramerate:5},audioPreset:{maxBitrate:16000},dtx:false}});
      const room=state.room;
      for (const name of ['Reconnecting','SignalReconnecting','Reconnected','Disconnected','ConnectionStateChanged']) {
        room.on(L.RoomEvent[name], value=>event(name, typeof value==='string'||typeof value==='number'?value:null));
      }
      room.on(L.RoomEvent.TrackSubscriptionFailed,()=>state.errors.push('track_subscription_failed'));
      room.on(L.RoomEvent.TrackSubscribed,(track, publication, participant)=>{
        const element=track.attach();
        element.muted=true;
        if (track.kind==='audio') {
          if(!state.receiverAudio)state.receiverAudio=new AudioContext({sampleRate:48000});
          state.receiverAudio.resume().catch(()=>{state.receiverAudioResumeFailures++;});
          const input=state.receiverAudio.createMediaStreamSource(new MediaStream([track.mediaStreamTrack]));
          const analyser=state.receiverAudio.createAnalyser(), silence=state.receiverAudio.createGain();
          analyser.fftSize=1024; silence.gain.value=0;
          input.connect(analyser);analyser.connect(silence);silence.connect(state.receiverAudio.destination);
          state.analysers[publication.trackSid]={analyser,input,silence};
        }
        element.autoplay=true;
        element.style.width='160px'; element.style.height=track.kind==='video'?'90px':'1px';
        if (track.kind==='video') {
          element.playsInline=true;
          const id=publication.trackSid;
          const frame=()=>{
            state.videoFrames[id]=(state.videoFrames[id]||0)+1;
            if(state.firstVideoMs===null)state.firstVideoMs=Math.round(performance.now()-state.startedAt);
            if(element.isConnected)element.requestVideoFrameCallback(frame);
          };
          if(element.requestVideoFrameCallback)element.requestVideoFrameCallback(frame);
        }
        document.body.append(element);
        element.play().catch(()=>{});
      });
      room.on(L.RoomEvent.TrackUnsubscribed,track=>track.detach().forEach(el=>el.remove()));
      await room.connect(url,token,{autoSubscribe:true,maxRetries:1,websocketTimeout:10000});
      state.joinedMs=Math.round(performance.now()-state.startedAt);
      const canvas=document.createElement('canvas');canvas.width=160;canvas.height=90;
      const ctx=canvas.getContext('2d');let frame=0;
      const draw=()=>{
        frame++;
        ctx.fillStyle='hsl('+((index*37+frame*3)%360)+' 65% 35%)';ctx.fillRect(0,0,160,90);
        ctx.fillStyle='white';ctx.font='14px sans-serif';ctx.fillText('Generated '+index,8,28);
        ctx.fillRect((frame*5)%150,55,10,10);
      };
      draw();state.timer=setInterval(draw,200);
      const video=canvas.captureStream(5).getVideoTracks()[0];
      const audio=new AudioContext({sampleRate:48000});await audio.resume();
      const oscillator=audio.createOscillator(), gain=audio.createGain(), destination=audio.createMediaStreamDestination();
      oscillator.frequency.value=300+index*20;gain.gain.value=.05;
      oscillator.connect(gain);gain.connect(destination);oscillator.start();
      state.audio=audio;state.oscillator=oscillator;
      state.stream=new MediaStream([video,destination.stream.getAudioTracks()[0]]);
      await room.localParticipant.publishTrack(video,{source:L.Track.Source.Camera,name:'generated-video',
        simulcast:false,videoCodec:'vp8',videoEncoding:{maxBitrate:80000,maxFramerate:5}});
      await room.localParticipant.publishTrack(state.stream.getAudioTracks()[0],
        {source:L.Track.Source.Microphone,name:'generated-audio',audioPreset:{maxBitrate:16000},dtx:false,red:false});
      state.publishedMs=Math.round(performance.now()-state.startedAt);
      return {joinMs:state.joinedMs,publishMs:state.publishedMs};
    },
    async snapshot(){
      const snapshotStarted=performance.now(), room=state.room, tracks=[];
      for(const participant of room.remoteParticipants.values()){
        for(const publication of participant.trackPublications.values()){
          if(!publication.track)continue;
          const report=await publication.track.getRTCStatsReport();
          let packets=0,bytes=0,frames=0,samples=0,energy=0;
          const inboundDiagnostics={};
          if(report)for(const item of report.values()){
            if(item.type!=='inbound-rtp'||item.isRemote)continue;
            packets+=item.packetsReceived||0;bytes+=item.bytesReceived||0;
            frames+=item.framesDecoded||0;samples+=item.totalSamplesReceived||0;
            energy+=item.totalAudioEnergy||0;
            for(const key of ['concealedSamples','silentConcealedSamples','concealmentEvents',
              'packetsDiscarded','packetsLost','jitterBufferDelay','jitterBufferEmittedCount','totalSamplesDuration'])
              if(Number.isFinite(item[key]))inboundDiagnostics[key]=(inboundDiagnostics[key]??0)+item[key];
            if(Number.isFinite(item.jitter))inboundDiagnostics.maximumReportedJitterSeconds=
              Math.max(inboundDiagnostics.maximumReportedJitterSeconds??0,item.jitter);
            if(Number.isFinite(item.timestamp))inboundDiagnostics.latestStatsTimestampMs=
              Math.max(inboundDiagnostics.latestStatsTimestampMs??0,item.timestamp);
          }
          let decodedAmplitude=0;
          const analyzer=state.analysers[publication.trackSid];
          if(analyzer){
            const values=new Float32Array(analyzer.analyser.fftSize);
            analyzer.analyser.getFloatTimeDomainData(values);
            for(const value of values)decodedAmplitude=Math.max(decodedAmplitude,Math.abs(value));
          }
          if(publication.kind==='audio'&&packets>0&&decodedAmplitude>0.0001&&state.firstAudioMs===null)
            state.firstAudioMs=Math.round(performance.now()-state.startedAt);
          tracks.push({kind:publication.kind,trackSid:publication.trackSid,participantIdentity:participant.identity,
            packets,bytes,framesDecoded:frames,samples,energy,decodedAmplitude,
            waveformSampleAtMs:Math.round(performance.now()-state.startedAt),inboundDiagnostics,
            mediaStreamTrack:{readyState:publication.track.mediaStreamTrack.readyState,
              muted:publication.track.mediaStreamTrack.muted,enabled:publication.track.mediaStreamTrack.enabled},
            displayedFrames:state.videoFrames[publication.trackSid]||0});
        }
      }
      return {state:room.state,remoteParticipants:room.remoteParticipants.size,
        localPublications:room.localParticipant.trackPublications.size,tracks,
        joinMs:state.joinedMs,publishMs:state.publishedMs,
        firstAudioMs:state.firstAudioMs,firstVideoMs:state.firstVideoMs,
        snapshotStartedAtMs:Math.round(snapshotStarted-state.startedAt),
        snapshotCollectionMs:Math.round(performance.now()-snapshotStarted),
        publisherAudioContext:contextInfo(state.audio),receiverAudioContext:contextInfo(state.receiverAudio),
        receiverAudioResumeFailures:state.receiverAudioResumeFailures,
        events:[...state.events],errors:[...state.errors]};
    },
    // Diagnostics only, after an acceptance failure. Never supplies decodedAmplitude to the gate.
    // A peak observed anywhere in this window must not turn a failed instantaneous check into PASS.
    async sampleAmplitudeWindow(durationMs){
      if(durationMs!==1000)throw new Error('Only the fixed one-second diagnostic window is allowed');
      const selected=[];
      for(const participant of state.room.remoteParticipants.values())
        for(const publication of participant.trackPublications.values())
          if(publication.kind==='audio'&&publication.track)
            selected.push({trackSid:publication.trackSid,participantIdentity:participant.identity,
              analyser:state.analysers[publication.trackSid]?.analyser,track:publication.track.mediaStreamTrack});
      const began=performance.now(), windows=[], contextStates=[];
      let prior=began, maximumObserverGapMs=0;
      while(windows.length<80){
        const now=performance.now();
        maximumObserverGapMs=Math.max(maximumObserverGapMs,now-prior);prior=now;
        contextStates.push(state.receiverAudio?.state??'missing');
        windows.push([Math.round((now-began)*1000)/1000,state.receiverAudio?.currentTime??null,
          ...selected.map(item=>item.analyser?peak(item.analyser):null)]);
        if(now-began>=durationMs)break;
        await new Promise(resolve=>setTimeout(resolve,Math.min(25,durationMs-(now-began))));
      }
      const tracks=selected.map((item,index)=>{
        const observed=windows.map(row=>row[index+2]).filter(value=>value!==null);
        return {trackSid:item.trackSid,participantIdentity:item.participantIdentity,
          observedWindows:observed.length,nonzeroWindows:observed.filter(value=>value>0.0001).length,
          maximumAmplitude:Math.max(0,...observed),minimumAmplitude:observed.length?Math.min(...observed):null,
          mediaStreamTrack:{readyState:item.track.readyState,muted:item.track.muted,enabled:item.track.enabled}};
      });
      return {durationMs:Math.round(performance.now()-began),requestedDurationMs:durationMs,
        thresholdExclusiveMinimum:0.0001,analyserFrames:1024,requestedSamplingIntervalMs:25,
        maximumObserverGapMs:Math.round(maximumObserverGapMs*1000)/1000,
        receiverAudioContext:contextInfo(state.receiverAudio),contextStates,tracks,
        windowColumns:['elapsedMs','receiverContextCurrentTimeSeconds',...selected.map(item=>item.trackSid)],
        windows};
    },
    async reconnect(){await state.room.simulateScenario('full-reconnect');},
    async stop(){
      if(state.timer)clearInterval(state.timer);
      if(state.room)await state.room.disconnect();
      if(state.oscillator)state.oscillator.stop();
      if(state.stream)state.stream.getTracks().forEach(t=>t.stop());
      if(state.audio)await state.audio.close();
      if(state.receiverAudio)await state.receiverAudio.close();
    }
  };
})();
