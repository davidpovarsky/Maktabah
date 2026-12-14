// Test diagnostics only: never records candidate strings, SDP, IPs, IDs, URLs or credentials.
export function installRTCStatsMetadata() {
  const Native=window.RTCPeerConnection,records=[];
  const number=value=>Number.isFinite(value)&&value>=0?value:null;
  const choice=(value,allowed)=>allowed.includes(value)?value:null;
  const addressClass=value=>{
    if(typeof value!=='string'||value.length>256)return 'unavailable';
    const address=value.toLowerCase();
    if(address==='::1'||/^127\./.test(address))return 'loopback';
    if(address.endsWith('.local'))return 'mdns';
    if(/^10\.|^192\.168\.|^172\.(1[6-9]|2[0-9]|3[01])\.|^(?:fc|fd)[0-9a-f]{2}:|^fe80:/i.test(address))return 'private-or-local';
    if(address==='0.0.0.0'||address==='::')return 'unspecified';
    return 'other';
  };
  const candidate=item=>item?{
    type:choice(item.candidateType,['host','srflx','prflx','relay']),
    protocol:choice(item.protocol,['udp','tcp']),
    tcpType:choice(item.tcpType,['active','passive','so']),
    addressClass:addressClass(item.address??item.ip)
  }:null;
  async function sample(record) {
    if(record.pending)return record.latest;
    record.pending=true;
    try {
      const stats=await record.pc.getStats(),rows=[...stats.values()],selected=new Set();
      for(const row of rows)if(row.type==='transport'&&row.selectedCandidatePairId)selected.add(row.selectedCandidatePairId);
      record.latest={
        local:rows.filter(row=>row.type==='local-candidate').slice(0,32).map(candidate),
        remote:rows.filter(row=>row.type==='remote-candidate').slice(0,32).map(candidate),
        pairs:rows.filter(row=>row.type==='candidate-pair').slice(0,32).map(row=>({
          state:choice(row.state,['frozen','waiting','in-progress','failed','succeeded']),
          nominated:row.nominated===true,selected:selected.has(row.id)||row.selected===true,
          local:candidate(stats.get(row.localCandidateId)),remote:candidate(stats.get(row.remoteCandidateId)),
          requestsSent:number(row.requestsSent),requestsReceived:number(row.requestsReceived),
          responsesSent:number(row.responsesSent),responsesReceived:number(row.responsesReceived),
          bytesSent:number(row.bytesSent),bytesReceived:number(row.bytesReceived)
        })),failed:false
      };
    }catch{record.statsFailures++;}
    finally{record.pending=false;}
    return record.latest;
  }
  if(Native)window.RTCPeerConnection=new Proxy(Native,{construct(target,args,newTarget){
    const pc=Reflect.construct(target,args,newTarget);
    if(records.length<8){
      const record={pc,pending:false,latest:null,statsFailures:0};records.push(record);
      for(const event of ['iceconnectionstatechange','connectionstatechange','icegatheringstatechange'])
        pc.addEventListener(event,()=>{void sample(record);});
    }
    return pc;
  }});
  window.__studyRTCStatsMetadata=async()=>{
    await Promise.all(records.map(sample));
    return records.map(record=>({connection:choice(record.pc.connectionState,['new','connecting','connected','disconnected','failed','closed']),
      ice:choice(record.pc.iceConnectionState,['new','checking','connected','completed','disconnected','failed','closed']),
      statsFailures:record.statsFailures,snapshot:record.latest}));
  };
}
