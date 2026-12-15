const {chromium}=require('playwright');const fs=require('fs');
const d=__dirname+'/';
const S={
ICON:'<svg viewBox="0 0 100 100" class="ico"><rect width="100" height="100" rx="24" fill="#0E6B47"/><rect x="26" y="18" width="50" height="64" rx="7" fill="#fff"/><rect x="26" y="18" width="10" height="64" rx="4" fill="#cfe3d8"/><rect x="44" y="32" width="24" height="5" rx="2.5" fill="#0E6B47"/><rect x="44" y="45" width="24" height="5" rx="2.5" fill="#0E6B47"/><rect x="44" y="58" width="16" height="5" rx="2.5" fill="#F2A007"/></svg>',
I1:'<svg viewBox="0 0 24 24"><path d="M12 2l8 3v6c0 5-3.4 9.4-8 11-4.6-1.6-8-6-8-11V5z" fill="#0E6B47"/><path d="M8 12l3 3 5-6" stroke="#fff" stroke-width="2.2" fill="none" stroke-linecap="round"/></svg>',
I2:'<svg viewBox="0 0 24 24"><path d="M3 21l1.6-4.8A9 9 0 1 1 8.2 19.6z" fill="#25a366"/><path d="M8.5 8.5c.5 3 3 5.8 6.5 7" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round"/></svg>',
I3:'<svg viewBox="0 0 24 24"><path d="M2 9a15 15 0 0 1 20 0M5.5 12.5a10 10 0 0 1 13 0M9 16a5 5 0 0 1 6 0" stroke="#0E6B47" stroke-width="2.2" fill="none" stroke-linecap="round"/><circle cx="12" cy="19.5" r="1.6" fill="#0E6B47"/><path d="M3 3l18 18" stroke="#B3261E" stroke-width="2.2" stroke-linecap="round"/></svg>',
I4:'<svg viewBox="0 0 24 24"><text x="12" y="16.5" font-size="11" font-weight="900" text-anchor="middle" fill="#0E6B47" font-family="Cairo">ع F</text></svg>'};
for(const f of ['flyer','autocollant','panneau']){let h=fs.readFileSync(d+f+'.html','utf8');for(const k in S)h=h.split('%'+k+'%').join(S[k]);fs.writeFileSync(d+f+'.out.html',h);}
(async()=>{const b=await chromium.launch();const p=await b.newPage();
for(const [f,w,h] of [['flyer',148,210],['autocollant',100,100],['panneau',400,300]]){await p.goto('file://'+d+f+'.out.html');await p.evaluate(()=>document.fonts.ready);
await p.pdf({path:d+f+'.pdf',width:w+'mm',height:h+'mm',printBackground:true});}
const q=await b.newPage({deviceScaleFactor:2,viewport:{width:560,height:794}});
await q.goto('file://'+d+'flyer.out.html');await q.evaluate(()=>document.fonts.ready);
const pg=await q.$$('.page');await pg[0].screenshot({path:d+'flyer-ar.png'});await pg[1].screenshot({path:d+'flyer-fr.png'});
await q.goto('file://'+d+'autocollant.out.html');await q.evaluate(()=>document.fonts.ready);await (await q.$('.s')).screenshot({path:d+'autocollant.png',omitBackground:true});
const r=await b.newPage({deviceScaleFactor:1,viewport:{width:1512,height:1134}});await r.goto('file://'+d+'panneau.out.html');await r.evaluate(()=>document.fonts.ready);await (await r.$('.b')).screenshot({path:d+'panneau.png'});await b.close()})();
