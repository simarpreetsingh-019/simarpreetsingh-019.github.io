// msh site: theme switch, copy buttons, on-screen helper. Shared by every page.
(function(){
  var r=document.documentElement,t=document.getElementById('theme');
  try{var s=localStorage.getItem('msh-theme');if(s)r.dataset.theme=s;}catch(e){}
  function isDark(){return r.dataset.theme?r.dataset.theme==='dark':matchMedia('(prefers-color-scheme: dark)').matches}
  function label(){if(t)t.setAttribute('aria-label','Switch to '+(isDark()?'light':'dark')+' theme')}
  label();
  if(t)t.onclick=function(){r.dataset.theme=isDark()?'light':'dark';try{localStorage.setItem('msh-theme',r.dataset.theme);}catch(e){}label()};
  document.querySelectorAll('[data-copy]').forEach(function(b){b.onclick=function(){
    (navigator.clipboard?navigator.clipboard.writeText(b.dataset.copy):Promise.reject()).then(function(){b.textContent='Copied';setTimeout(function(){b.textContent='Copy'},1400)}).catch(function(){b.textContent='Select it'});}});
  window.mshVisible=function(el,cb){if(!('IntersectionObserver' in window)){cb(true);return}new IntersectionObserver(function(e){cb(e[0].isIntersecting)},{threshold:.35}).observe(el)};
})();

(function(){var b=document.querySelectorAll('.totop,.tohome');function f(){var s=scrollY>600;for(var i=0;i<b.length;i++)b[i].classList.toggle('show',s)}addEventListener('scroll',f,{passive:true});f()})();

(function(){var b=document.getElementById('mbtn'),m=document.getElementById('mmenu');if(!b)return;
function set(o){m.hidden=!o;b.setAttribute('aria-expanded',o);b.textContent=o?'✕':'☰'}
b.addEventListener('click',function(){set(m.hidden)});
m.addEventListener('click',function(e){if(e.target.closest('a'))set(false)});
addEventListener('keydown',function(e){if(e.key==='Escape')set(false)})})();
(function(){var u='https://github.com/simarpreetsingh-019/modelshelf';
[].forEach.call(document.querySelectorAll('[data-sendmac]'),function(b){b.addEventListener('click',function(){
if(navigator.share){navigator.share({title:'msh (modelshelf)',text:'Install msh on my Mac',url:u}).catch(function(){});return}
(navigator.clipboard?navigator.clipboard.writeText(u):Promise.reject()).then(function(){b.textContent='Link copied ✓'},function(){b.textContent=u})})})})();

(function(){[].forEach.call(document.querySelectorAll('[data-share]'),function(b){b.addEventListener('click',function(){var u=location.href.split('#')[0];
if(navigator.share){navigator.share({title:document.title,url:u}).catch(function(){});return}
(navigator.clipboard?navigator.clipboard.writeText(u):Promise.reject()).then(function(){b.textContent='Link copied ✓';setTimeout(function(){b.textContent='Share'},1800)},function(){})})})})();
