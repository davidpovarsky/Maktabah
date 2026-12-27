window.plugNmeetConfig = {
  serverUrl: location.origin + '/pnm',
  staticAssetsPath: '/pnm/assets',
  enableAdaptiveStream: true, enableDynacast: true, enableSimulcast: true,
  // Branding uses only the customization options of the original client.
  customLogo: {
    main_logo_light: location.origin + '/pnm/assets/itorah/logo-light.svg',
    main_logo_dark: location.origin + '/pnm/assets/itorah/logo-dark.svg'
  },
  designCustomization: {
    primary_color: '#2e6855', secondary_color: '#215341',
    primary_btn_bg_color: '#2e6855', primary_btn_text_color: '#fffefa',
    background_color: '#f6f5f0', header_bg_color: '#fffefa',
    footer_bg_color: '#fffefa', side_panel_bg_color: '#fffefa'
  }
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
