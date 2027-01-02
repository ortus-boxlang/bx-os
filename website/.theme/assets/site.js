// The BxOS home and marketing pages (landing.bxm): theme switcher, tour, demos, app filters.
const $=s=>document.querySelector(s), still=matchMedia('(prefers-reduced-motion: reduce)').matches;
const root=document.documentElement,nav=$('header nav'),mb=$('#menu');
$('#mode').onclick=()=>{const d=root.dataset.theme!=='dark';root.dataset.theme=d?'dark':'light';try{localStorage.setItem('bxsites-theme',root.dataset.theme)}catch(e){}};
mb.onclick=()=>mb.setAttribute('aria-expanded',nav.classList.toggle('open'));
nav.querySelectorAll('a').forEach(a=>{if(a.pathname.split('/').filter(Boolean).pop()===nav.dataset.current)a.setAttribute('aria-current','page')});
nav.addEventListener('click',()=>{nav.classList.remove('open');mb.setAttribute('aria-expanded',false)});
document.querySelectorAll('.copy').forEach(b=>b.onclick=()=>navigator.clipboard.writeText('curl -fsSL https://downloads.ortussolutions.com/ortussolutions/bxos/install.sh | bash').then(()=>{b.firstChild.className='ph-bold ph-check';setTimeout(()=>b.firstChild.className='ph ph-copy',1500)}).catch(()=>{}));
if($('#sw')){
/* themes */
const T=[["bxos-colorblind", "#56b4e9", "#14171f", "#f2f2f2"], ["bxos-contrast-dark", "#ffd400", "#000000", "#ffffff"], ["bxos-contrast-light", "#0033cc", "#ffffff", "#000000"], ["bxos-cyan", "#00dbff", "#24273a", "#cad3f5"], ["bxos-dawn", "#e8673f", "#fdf6ee", "#3d2c29"], ["bxos-ember", "#ff7a3d", "#1a1414", "#e6d5c8"], ["bxos-forest", "#7bc47f", "#1c2420", "#d3dccf"], ["bxos-light", "#00a34d", "#eff1f5", "#4c4f69"], ["bxos-midnight", "#00ff78", "#0b0e14", "#cdd6f4"], ["bxos-mint", "#0f9d8a", "#f2fbf8", "#1d3330"], ["bxos-paper", "#2a5bd7", "#f7f5f0", "#1f2330"], ["bxos-retro", "#ff2ec4", "#1a1033", "#f2e9ff"], ["bxos-sky", "#3b7ddd", "#eef5fc", "#1c2a3d"], ["bxos", "#00ff78", "#303446", "#c6d0f5"], ["catppuccin-latte", "#1e66f5", "#eff1f5", "#4c4f69"], ["catppuccin", "#89b4fa", "#1e1e2e", "#cdd6f4"], ["everforest", "#7fbbb3", "#2d353b", "#d3c6aa"], ["flexoki-light", "#205EA6", "#FFFCF0", "#100F0F"], ["gruvbox", "#7daea3", "#282828", "#d4be98"], ["kanagawa", "#dcd7ba", "#1f1f28", "#dcd7ba"], ["matte-black", "#e68e0d", "#121212", "#bebebe"], ["nord", "#81a1c1", "#2e3440", "#d8dee9"], ["rose-pine", "#56949f", "#faf4ed", "#575279"], ["tokyo-night", "#7aa2f7", "#1a1b26", "#a9b1d6"]];
const order=['bxos','bxos-cyan','bxos-retro','bxos-forest','bxos-midnight','bxos-ember','bxos-light','bxos-dawn','bxos-paper','bxos-mint','bxos-sky','tokyo-night','catppuccin','catppuccin-latte','gruvbox','nord','rose-pine','kanagawa','everforest','matte-black','flexoki-light','bxos-contrast-dark','bxos-contrast-light','bxos-colorblind'];
T.sort((a,b)=>order.indexOf(a[0])-order.indexOf(b[0]));
T.forEach(([id,acc,bg,fg],n)=>{const b=document.createElement('button');b.innerHTML=`<s style="background:${acc}"></s>${id}`;b.setAttribute('aria-pressed',!n);
b.onclick=()=>{const d=$('#desk');$('#wp').src=`/assets/site/wall/${id}.webp`;d.style.setProperty('--acc',acc);d.style.setProperty('--tb',bg);d.style.setProperty('--tf',fg);$('#tname').textContent=$('#tcmd').textContent=id;
document.querySelectorAll('#sw button').forEach(x=>x.setAttribute('aria-pressed',x===b))};$('#sw').append(b)});
addEventListener('keydown',e=>{if(e.key.toLowerCase()!=='t'||e.ctrlKey||e.metaKey||e.altKey||/INPUT|TEXTAREA/.test(e.target.tagName))return;const b=[...$('#sw').children],i=b.findIndex(x=>x.getAttribute('aria-pressed')==='true');b[(i+1)%b.length].click()});
}
if($('#tabs')){
/* tour */
const P=[['magnifying-glass','Launcher','apps, actions, math, Boxy','launcher-answer'],['squares-four','App grid','themed icons','apps-grid-theme-icons'],['keyboard','Shortcuts','search every key','keys-viewer-filter'],['sliders-horizontal','Quick settings','tiles and layouts','quick-tiles'],['camera','Capture','shots, OCR, recording','capture-panel'],['monitor','Displays','arrange and cast','displays-screens'],['code','Developer','ports, containers, VMs','dev-ports'],['shield-check','VPN','Tailscale and others','vpn-tailscale'],['music-notes','Media','player in the bar','media-mini'],['bell','Reminders','clock and tasks','clock-reminders'],['smiley','Emoji','find and copy','emoji-picker'],['puzzle-piece','Plugins','a switch for everything they use','plugins-permissions'],['clock-counter-clockwise','BxTimeMachine','your files on any day','backup-timemachine'],['arrow-counter-clockwise','Restore','a new machine, your setup','restore-choose']];
let cur=0;const tour=$('#tour');
function show(n){cur=n;const i=$('#shot'),c=i.cloneNode();c.src=`/assets/site/img/${P[n][3]}.webp`;c.alt=`BxOS ${P[n][1]} panel`;i.replaceWith(c);
[...$('#tabs').children].forEach((t,k)=>t.setAttribute('aria-selected',k===n));const t=$('#tabs').children[n];if($('#tabs').scrollWidth>$('#tabs').clientWidth)$('#tabs').scrollTo({left:t.offsetLeft-$('#tabs').offsetLeft,behavior:'smooth'})}
P.forEach(([ic,n,d],k)=>{const b=document.createElement('button');b.className='tab';b.role='tab';b.setAttribute('aria-selected',!k);b.innerHTML=`<i class="ph ph-${ic}"></i>${n}<span>${d}</span><em></em>`;b.onclick=()=>{tour.classList.remove('run');show(k)};$('#tabs').append(b)});
$('#tabs').addEventListener('animationend',()=>show((cur+1)%P.length));
if(still)tour.classList.remove('run');
}
if($('#cmds')){
/* terminal */
const C=[['bxos init','Checking your system\nPlan: toolchains, desktop shell, apps\nContinue? [y/N]'],['bxos db start postgres --yes','Starting postgres in a container\nReady.'],['bxos vm create linux dev','Plan: create a Linux VM named "dev"\nRun again with --yes to apply.'],['bxos theme set tokyo-night','Plan: switch the desktop theme to tokyo-night\nRun again with --yes to apply.'],['bxos skills install --yes','Installing agent skills\nDone.'],['bxos timemachine','Opening BxTimeMachine']];
let timer;function type(n){clearInterval(timer);const [c,o]=C[n],el=$('#out');let k=0;[...$('#cmds').children].forEach((b,i)=>b.setAttribute('aria-pressed',i===n));
const draw=()=>{el.innerHTML=`<span class="p">$</span> ${c.slice(0,k)}${k>=c.length?`\n<span class="d">${o}</span>`:'▌'}`};
if(still){k=c.length;return draw()}draw();timer=setInterval(()=>{k++;draw();if(k>=c.length)clearInterval(timer)},38)}
C.forEach(([c],n)=>{const b=document.createElement('button');b.textContent=c.replace('bxos ','').replace(' --yes','');b.onclick=()=>type(n);$('#cmds').append(b)});type(0);
}
if($('#chat')){
/* boxy */
const M=[['me','Start a Postgres database for this project.'],['bot','Here is the plan. Shall I run it?<code>bxos db start postgres --yes</code>'],['me','Yes, go ahead.'],['bot','Done. Postgres is running.']];
let played=false;function play(){if(played)return;played=true;M.forEach(([w,t],n)=>setTimeout(()=>{const d=document.createElement('div');d.className='m '+w;d.innerHTML=t;$('#chat').append(d)},still?0:n*1100))}
play();
}
if($('#grid')){
/* horizon grid */
const cv=$('#grid'),x=cv.getContext('2d');let W,H;
function size(){W=cv.width=cv.offsetWidth;H=cv.height=cv.offsetHeight;frame(0)}
function frame(t){x.clearRect(0,0,W,H);const hz=Math.min(560,H*.5);const g=x.createRadialGradient(W/2,hz,0,W/2,hz,W*.55);g.addColorStop(0,'rgba(0,219,255,.22)');g.addColorStop(1,'rgba(0,219,255,0)');x.fillStyle=g;x.fillRect(0,0,W,H);
x.strokeStyle='rgba(0,255,120,.16)';x.beginPath();for(let i=-14;i<=14;i++){x.moveTo(W/2+i*40,hz);x.lineTo(W/2+i*260,H)}for(let i=0;i<16;i++){const p=((i+(t/1400)%1)/16)**2.2,y=hz+p*(H-hz);x.moveTo(0,y);x.lineTo(W,y)}x.stroke()}
addEventListener('resize',size);size();if(!still)(function loop(t){frame(t);requestAnimationFrame(loop)})(0);
}
const io=new IntersectionObserver(es=>es.forEach(e=>{if(e.isIntersecting){e.target.classList.add('in');io.unobserve(e.target)}}),{threshold:.12});document.querySelectorAll('.rv').forEach(e=>io.observe(e));
document.addEventListener('click',e=>{const b=e.target.closest('[data-j]');if(b)document.getElementById(b.dataset.j).scrollIntoView()});
/* apps */
if($('#alist')){let group='',processor='';const cards=[...$('#alist').children];
const filter=()=>{const q=$('#aq').value.trim().toLowerCase();cards.forEach(c=>c.hidden=!((!group||c.dataset.g===group)&&(!processor||processor in c.dataset)&&c.textContent.toLowerCase().includes(q)))};
const pick=(box,set)=>$(box).onclick=e=>{const b=e.target.closest('button');if(!b)return;set(b);[...$(box).children].forEach(x=>x.setAttribute('aria-pressed',x===b));filter()};
$('#aq').oninput=filter;pick('#acpu',b=>processor=b.dataset.c);pick('#afilt',b=>group=b.dataset.g)}
document.querySelectorAll('.show').forEach(w=>{const bs=[...w.querySelectorAll('button')],im=w.querySelector('figure img'),bar=w.querySelector('.bar');let i=0,hold=false;
const go=n=>{i=n;bs.forEach((b,k)=>b.setAttribute('aria-pressed',k===n));im.src=bs[n].dataset.img;im.alt=bs[n].querySelector('b').textContent;for(const e of[im,bar]){e.style.animation='none';e.offsetWidth;e.style.animation=''}};
bs.forEach((b,k)=>b.onclick=()=>{hold=true;w.classList.add('held');go(k)});if(!still)setInterval(()=>{if(!hold&&w.offsetParent&&!w.matches(':hover'))go((i+1)%bs.length)},4500)});
const vo=new IntersectionObserver(es=>es.forEach(e=>{e.isIntersecting&&!still?e.target.play().catch(()=>{}):e.target.pause()}),{threshold:.5});document.querySelectorAll('video').forEach(v=>vo.observe(v));
const co=new IntersectionObserver(es=>es.forEach(e=>{if(!e.isIntersecting||still)return;co.unobserve(e.target);const n=+e.target.dataset.n,t0=performance.now();const f=t=>{const k=Math.min(1,(t-t0)/1400);e.target.textContent=Math.round(n*(1-(1-k)**3));k<1&&requestAnimationFrame(f)};requestAnimationFrame(f)}));document.querySelectorAll('[data-n]').forEach(e=>co.observe(e));
/* a feed button next to each blog category */
document.querySelectorAll('.blog-category-links li a').forEach(a=>{const f=document.createElement('a');f.className='bfeed';f.href=a.getAttribute('href').replace(/(index\.html)?$/,'feed.xml');f.title=f.ariaLabel=a.textContent+' feed';f.innerHTML='<i class="ph ph-rss"></i>';a.parentNode.append(f)});
