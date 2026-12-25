/* JengaEdu partner advertising ticker. Public website only. */
(function(){
  'use strict';
  const campaigns = [
    {brand:'Banking partners',message:'Promote secure school banking, collections and financial literacy with JengaEdu.'},
    {brand:'Education partners',message:'Reach school leaders with books, learning resources, training and education services.'},
    {brand:'Technology & connectivity',message:'Showcase internet, devices and digital-learning solutions for schools.'},
    {brand:'Community sponsors',message:'Support better learning environments through responsible school partnerships.'}
  ];
  function makeTicker(){
    const strip=document.createElement('section');
    strip.className='jenga-advert-strip';
    strip.setAttribute('aria-label','Sponsored partner announcements');
    strip.innerHTML='<span class="jenga-ad-label">PARTNER SPOTLIGHT</span><div class="jenga-ad-window"><div class="jenga-ad-track"></div></div><a class="jenga-ad-cta" href="index.html#partnerships">Advertise with us ↗</a>';
    const track=strip.querySelector('.jenga-ad-track');
    campaigns.concat(campaigns).forEach((item)=>{
      const a=document.createElement('a'); a.className='jenga-ad-item'; a.href='index.html#partnerships';
      a.innerHTML='<span class="jenga-ad-dot"></span><strong></strong><span></span>';
      a.querySelector('strong').textContent=item.brand;
      a.querySelector('span:last-child').textContent=item.message;
      track.appendChild(a);
    });
    return strip;
  }
  function mount(){
    // Opt-in only: the public homepage explicitly sets data-public-site="true".
    if(document.body?.dataset?.publicSite !== 'true') return;
    const header=document.querySelector('body>header');
    if(header && !document.querySelector('body>header+.jenga-advert-strip')) header.insertAdjacentElement('afterend',makeTicker());
  }
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',mount,{once:true});
  else mount();
})();
