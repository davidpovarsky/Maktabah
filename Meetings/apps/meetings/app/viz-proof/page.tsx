import {notFound} from 'next/navigation';
import {SceneProof} from '../../components/viz/RoomScene';

export default async function Proof({searchParams}:{searchParams:Promise<{room:string;identity:string;guest?:string}>}){
  if(process.env.NODE_ENV!=='development'||process.env.VIZ_PROOF!=='1')notFound();
  const {room,identity,guest}=await searchParams;
  return <main style={{height:'94vh',display:'flex',flexDirection:'column'}}>
    <SceneProof session={{
      roomID:room,identity,hostIdentity:'teacher',role:guest?'participant':'host',admission:'admitted',
      apiVersion:2,sessionToken:'local-fixture',sessionExpiresAt:0,serverURL:'',token:null,inviteCode:null
    }}/>
  </main>;
}
