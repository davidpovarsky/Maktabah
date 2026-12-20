import {notFound} from 'next/navigation';
import {BoardProof} from '../../components/board/RoomBoard';

// Local browser harness. The Playwright test intercepts authenticated requests.
export default async function Proof({searchParams}:{searchParams:Promise<{room?:string;identity?:string;guest?:string}>}){
  if(process.env.NODE_ENV!=='development'||process.env.BOARD_PROOF!=='1')notFound();
  const {room,identity,guest}=await searchParams;
  return <main style={{height:'95vh',display:'flex',flexDirection:'column'}}><BoardProof session={{
    roomID:room??'class',identity:identity??'teacher',hostIdentity:'teacher',role:guest?'participant':'host',admission:'admitted',
    apiVersion:2,sessionToken:'local-fixture',sessionExpiresAt:0,serverURL:'',token:null,inviteCode:null
  }}/></main>;
}
