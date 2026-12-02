// Presentation only. The engine owns availability, points and requirements.
const $=id=>document.getElementById(id);
const n=value=>new Intl.NumberFormat('ar-IQ',{maximumFractionDigits:2}).format(value);
const labels={acquired:'مكتسبة',available:'متاحة',locked:'مقفلة'};
export function skillPayload(view,id,command_id){
  return {action:'skill_acquire',skill_id:id,expected_spent:view.skills.spent,command_id};
}
export function requirementLabel(row){
  return row.label+(row.required===undefined?'':' · '+n(row.current)+' / '+n(row.required));
}
export function segments(from,to,lane){
  if(lane!==undefined){
    const top=from.bottom+12,bottom=to.top-12;
    return [[from.center,from.bottom,2,12],
      [Math.min(from.center,lane),top,Math.abs(from.center-lane)+2,2],
      [lane,top,2,Math.max(0,bottom-top)],
      [Math.min(to.center,lane),bottom,Math.abs(to.center-lane)+2,2],
      [to.center,bottom,2,12]];
  }
  const bend=Math.round((from.bottom+to.top)/2);
  return [[from.center,from.bottom,2,Math.max(0,bend-from.bottom)],
    [Math.min(from.center,to.center),bend,Math.abs(to.center-from.center)+2,2],
    [to.center,bend,2,Math.max(0,to.top-bend)]];
}
export class SkillRequest{
  constructor(send,changed=()=>{},refresh=async()=>{}){this.send=send;this.changed=changed;this.refresh=refresh;this.busy=false;this.loading=true;}
  consume(view){if(this.view&&view.revision<this.view.revision)return;this.view=view;this.loading=false;this.changed();}
  can(id){return !this.loading&&!this.busy&&this.view?.skills?.items.some(s=>s.id===id&&s.status==='available');}
  async acquire(id){
    if(!this.can(id))return false;
    this.busy=true;this.message='جارٍ تأكيد اكتساب المهارة…';this.changed();
    const payload=skillPayload(this.view,id,crypto.randomUUID());
    try{
      let ok=await this.send(payload);
      if(!ok)ok=await this.send(payload); // Same durable identity after a lost acknowledgement.
      this.message=ok?'أكد المحرك اكتساب المهارة.':'تعذر تأكيد الاكتساب؛ حدّث بياناتك قبل المحاولة.';
      if(!ok){this.loading=true;await this.refresh();}
      return ok;
    }finally{this.busy=false;this.changed();}
  }
}
export class SkillsPanel{
  constructor(send,refresh){
    this.dialog=$('skills-dialog');this.nodes=new Map();this.edges=[];this.selected='arms';this.built=false;
    this.request=new SkillRequest(send,()=>{if(this.dialog.open)this.render();},refresh);
    this.observer=new ResizeObserver(()=>this.drawLinks());
    $('close-skills').onclick=()=>this.dialog.close();
    $('skill-acquire').onclick=()=>this.request.acquire(this.selected);
    $('skill-back').onclick=()=>this.nodes.get(this.selected)?.focus();
  }
  consume(view){this.request.consume(view);}
  open(){this.request.loading=true;this.dialog.showModal();this.render();}
  unavailable(){this.request.loading=true;this.request.message='تعذر تحديث المهارات؛ انتظر تأكيد الاتصال.';this.render();}
  select(id,jump=false){
    this.selected=id;this.render();
    if(jump&&matchMedia('(max-width:680px)').matches)$('skill-details').scrollIntoView({block:'nearest'});
  }
  build(tree){
    for(const [id,name] of Object.entries(tree.domains)){
      const nav=document.createElement('button');nav.type='button';nav.dataset.skillBranchNav=id;nav.textContent=name;
      nav.onclick=()=>this.select(tree.items.find(s=>s.domain===id).id);$('skills-branches-nav').append(nav);
      const branch=document.createElement('article');branch.className='skill-branch';branch.dataset.skillBranch=id;
      const heading=document.createElement('h3');heading.textContent=name;
      const mastery=document.createElement('p');mastery.dataset.skillMastery=id;
      const graph=document.createElement('div');graph.className='skill-graph';
      branch.append(heading,mastery,graph);$('skills-branches').append(branch);this.observer.observe(graph);
      for(const skill of tree.items.filter(s=>s.domain===id)){
        const button=document.createElement('button');button.type='button';button.className='skill-node';button.dataset.skill=skill.id;
        button.style.gridRow=String(skill.row+1);button.style.gridColumn=skill.row?String(skill.lane+1):'1 / 3';
        const icon=document.createElement('img');icon.src='/skill-art/'+encodeURIComponent(skill.id)+'.png';icon.alt='';icon.width=32;icon.height=32;
        const title=document.createElement('strong');title.textContent=skill.name;const status=document.createElement('span');
        button.append(icon,title,status);button.onclick=()=>this.select(skill.id,true);graph.append(button);this.nodes.set(skill.id,button);
      }
      for(const skill of tree.items.filter(s=>s.domain===id))for(const from of skill.requires){
        const edge=document.createElement('div');edge.className='skill-edge';edge.setAttribute('aria-hidden','true');
        for(let i=0;i<5;i++)edge.append(document.createElement('i'));
        graph.prepend(edge);this.edges.push({edge,from,to:skill.id,graph,jump:skill.row-tree.items.find(s=>s.id===from).row>1});
      }
    }
    this.built=true;
  }
  drawLinks(){
    if(!this.dialog.open)return;
    for(const {edge,from,to,graph,jump} of this.edges){
      const box=graph.getBoundingClientRect();if(!box.width)continue;
      const a=this.nodes.get(from).getBoundingClientRect(),b=this.nodes.get(to).getBoundingClientRect();
      const target={center:Math.round(b.left+b.width/2-box.left),top:Math.round(b.top-box.top)};
      const geometry=segments({center:Math.round(a.left+a.width/2-box.left),bottom:Math.round(a.bottom-box.top)},
        target,jump?(target.center>box.width/2?box.width+5:-5):undefined);
      for(const line of edge.children)line.hidden=true;
      geometry.forEach(([x,y,w,h],i)=>{edge.children[i].style.cssText=`left:${x}px;top:${y}px;width:${w}px;height:${h}px`;});
      for(let i=0;i<geometry.length;i++)edge.children[i].hidden=false;
    }
  }
  render(){
    const view=this.request.view,tree=view?.skills;
    $('skill-acquire').disabled=true;
    if(!tree){$('skills-budget').textContent='اختر فئتك لتهيئة شجرة المهارات.';return;}
    if(!this.built)this.build(tree);
    const skill=tree.items.find(s=>s.id===this.selected)??tree.items[0];this.selected=skill.id;
    $('skills-budget').textContent='نقاط المهارات '+n(tree.points)+' · المكتسب '+n(tree.earned)+' · المنفق '+n(tree.spent);
    $('skills-source').textContent='نقطتان لكل مستوى جديد للشخصية؛ مستقلة عن نقاط الإحصائيات. الإتقان من الممارسة الفعلية.';
    for(const row of tree.items){
      const button=this.nodes.get(row.id);button.dataset.state=row.status;button.setAttribute('aria-pressed',String(row.id===skill.id));
      button.lastElementChild.textContent=labels[row.status]+' · '+n(row.cost)+' نقطة';
    }
    for(const branch of $('skills-branches').children){
      branch.classList.toggle('chosen',branch.dataset.skillBranch===skill.domain);
      const sources={combat:'قتال الفئة الحالية',craft:'أعمال الخبز المكتملة',survival:'الطعام والبحث الناجح'};
      branch.querySelector('[data-skill-mastery]').textContent=sources[branch.dataset.skillBranch]+' · الإتقان '+n(tree.mastery[branch.dataset.skillBranch]);
    }
    for(const button of $('skills-branches-nav').children)button.setAttribute('aria-pressed',String(button.dataset.skillBranchNav===skill.domain));
    for(const {edge,from,to}of this.edges){
      edge.dataset.state=tree.acquired.includes(to)?'acquired':tree.acquired.includes(from)?'available':'locked';
    }
    $('skill-name').textContent=skill.name;$('skill-icon').src='/skill-art/'+skill.id+'.png';
    $('skill-domain').textContent=tree.domains[skill.domain];
    $('skill-state').textContent=labels[skill.status]+(skill.status==='acquired'&&!skill.active?' · تخص فئة أخرى حاليًا':'');
    $('skill-benefit').textContent=skill.benefit||skill.system;
    $('skill-requirements').replaceChildren(...skill.requirements.map(row=>{
      const li=document.createElement('li');li.dataset.met=String(row.met);li.textContent=(row.met?'✓ ':'• ')+requirementLabel(row);return li;
    }));
    $('skill-reason').textContent=skill.status==='acquired'?'المهارة مسجلة في شخصيتك.':skill.reason||'متطلبات الاكتساب مستوفاة.';
    $('skill-acquire').textContent=this.request.busy?'جارٍ التأكيد…':skill.status==='acquired'?'مكتسبة':'اكتساب · '+n(skill.cost)+' نقطة';
    $('skill-acquire').disabled=!this.request.can(skill.id);
    $('skill-feedback').textContent=this.request.loading?'جارٍ تحديث بيانات المهارات…':this.request.message??'';
    requestAnimationFrame(()=>this.drawLinks());
  }
}
