window.plugNmeetConfig = {
  serverUrl: location.origin + '/pnm',
  staticAssetsPath: '/pnm/assets',
  enableAdaptiveStream: true, enableDynacast: true, enableSimulcast: true
};
try {
  localStorage.setItem('i18nextLng',localStorage.getItem('itorah.locale')==='en'?'en':'he-IL');
} catch {}
window.addEventListener('message', event => {
  if (event.origin !== location.origin || event.data?.type !== 'itorah.study.ready') return;
  const frame=document.querySelector('.external-display-link-wrapper iframe');
  if (!frame || frame.contentWindow !== event.source) return;
  const session=JSON.parse(sessionStorage.getItem('itorah.meeting')||'null');
  if (!session || event.data.roomID !== session.roomID) return;
  const expected=new URL('/study',location.origin);
  expected.searchParams.set('room',session.roomID);
  const language=new URL(frame.src).searchParams.get('lang');
  if(language==='he'||language==='en') expected.searchParams.set('lang',language);
  if(frame.src!==expected.href || frame.contentWindow.location.href!==expected.href) return;
  frame.contentWindow.postMessage({type:'itorah.study.session',session},location.origin);
});
