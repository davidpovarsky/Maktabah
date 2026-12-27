import type {Metadata} from 'next';
import {notFound} from 'next/navigation';
import MeetingsApp from '../../components/MeetingsApp';
import {readMeetingCode} from '@itorah/web/meetingCode';
export const metadata:Metadata={title:'הצטרפות לפגישה · iTorah Meetings'};
/** The link people send: the site's address followed by the meeting code. */
export default async function Page({params}:{params:Promise<{meeting:string}>}){
 const found=readMeetingCode((await params).meeting);
 if(!found||found.oneTime)notFound();
 return <MeetingsApp invited={found.code}/>;
}
