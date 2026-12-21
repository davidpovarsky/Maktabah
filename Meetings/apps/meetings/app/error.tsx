'use client';
export default function ErrorBoundary({reset}:{reset:()=>void}){return <main className="fatal"><h1>לא הצלחנו לפתוח את החדר</h1><p>אפשר לנסות שוב. המצלמה והמיקרופון לא יופעלו בלי בחירתך.</p><button onClick={reset}>ניסיון חוזר · Try again</button></main>;}
