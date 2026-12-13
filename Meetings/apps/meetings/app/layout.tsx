import type {Metadata} from 'next';
import '@livekit/components-styles';
import '@fontsource/heebo/hebrew-400.css';
import '@fontsource/heebo/hebrew-500.css';
import '@fontsource/heebo/hebrew-600.css';
import '@fontsource/heebo/latin-400.css';
import '@fontsource/heebo/latin-500.css';
import '@fontsource/heebo/latin-600.css';
import '@fontsource/noto-serif-hebrew/hebrew-400.css';
import '@fontsource/noto-serif-hebrew/hebrew-500.css';
import './globals.css';
export const metadata:Metadata={title:'iTorah Meetings · בית מדרש, בכל מקום',description:'לימוד משותף עם מקורות, שיחה וצ׳אט. Shared sources, conversation and study.',robots:{index:false,follow:false}};
export default function RootLayout({children}:{children:React.ReactNode}){return <html lang="he" dir="rtl"><body>{children}</body></html>;}
