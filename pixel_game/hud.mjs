// A projection of accepted engine views; no game clock or resource simulation.
const shortcuts=Object.freeze({KeyB:'open-economy',KeyI:'open-equipment',KeyC:'open-character',
  KeyK:'open-skills',KeyM:'open-atlas',KeyR:'open-reputation'});
const panels=Object.freeze({'open-economy':'economy-dialog','open-equipment':'equipment-dialog',
  'open-character':'character-dialog','open-skills':'skills-dialog','open-atlas':'atlas-dialog',
  'open-reputation':'reputation-dialog','open-settings':'settings-dialog',
  'inspect-person':'person-dialog','open-news':'news-dialog','interact-site':'site-dialog','controls':'help'});
const n=new Intl.NumberFormat('ar-IQ',{maximumFractionDigits:1});

export function shortcutButton(code,editing=false){return editing?null:shortcuts[code]??null;}
export function vitalSummary(vitals,combat=false){
  return Object.fromEntries(['hp','st','mp'].map(key=>{
    const value=vitals?.[key];
    if(!value||!Number.isFinite(value.current)||!Number.isFinite(value.max)
      ||value.max<=0||value.current<0||value.current>value.max)return [key,null];
    return [key,{...value,ratio:value.current/value.max,needed:key==='hp'||combat||value.current<value.max}];
  }));
}
export function progressSummary(progress){
  if(!Number.isFinite(progress?.xp_current)||!Number.isFinite(progress?.xp_goal)
    ||progress.xp_goal<=0||progress.xp_current<0||progress.xp_current>progress.xp_goal)return null;
  return {current:progress.xp_current,max:progress.xp_goal};
}

export class CompactHUD{
  constructor({beforeOpen=()=>{},afterClose=()=>{}}={}){
    this.beforeOpen=beforeOpen;this.afterClose=afterClose;
    this.sceneRevision=-1;this.playerRevision=-1;
    this.$=id=>document.getElementById(id);
    this.dialogs=[...document.querySelectorAll('dialog')];
    this.$('open-settings').onclick=()=>this.$('settings-dialog').showModal();
    this.$('close-settings').onclick=()=>this.$('settings-dialog').close();
    this.$('settings-help').onclick=()=>this.$('controls').click();
    // Pause still uses the existing world/combat control; its modal must close.
    this.$('pause-button').addEventListener('click',()=>this.$('settings-dialog').close(),true);
    for(const dialog of this.dialogs){
      dialog.addEventListener('beforetoggle',event=>{
        if(event.newState==='open')this.prepareOpen(dialog.id);
      });
      dialog.addEventListener('close',()=>{this.syncPanels();this.afterClose();});
    }
    document.addEventListener('click',event=>{
      const button=event.target.closest?.('button');
      const target=button&&!button.disabled?panels[button.id]:null;
      if(target)this.prepareOpen(target);
    },true);
    // Also covers a panel opened by another panel's own action or refresh.
    this.observer=new MutationObserver(()=>this.syncPanels());
    for(const dialog of this.dialogs)this.observer.observe(dialog,{attributes:true,attributeFilter:['open']});
    window.addEventListener('keydown',event=>{
      const current=this.dialogs.find(dialog=>dialog.open);
      if(!current)return;
      if(current.id==='settings-dialog'&&event.code==='Escape'){
        event.preventDefault();event.stopImmediatePropagation();current.close();return;
      }
      if(!['economy-dialog','equipment-dialog','character-dialog','skills-dialog',
        'atlas-dialog','reputation-dialog','settings-dialog'].includes(current.id))return;
      if(event.repeat||event.ctrlKey||event.metaKey||event.altKey||document.body.dataset.screen!=='village')return;
      const editing=Boolean(event.target.closest?.('input,textarea,select,[contenteditable="true"]'));
      const button=shortcutButton(event.code,editing);
      if(!button)return;
      event.preventDefault();event.stopImmediatePropagation();
      const target=panels[button];
      if(current.id===target)current.close();
      else this.$(button).click();
    },true);
    this.syncPanels();
  }
  get settingsOpen(){return this.$('settings-dialog').open;}
  prepareOpen(id){
    for(const dialog of this.dialogs)if(dialog.id!==id&&dialog.open)dialog.close();
    this.beforeOpen();
  }
  syncPanels(){
    const opened=this.dialogs.filter(dialog=>dialog.open);
    // MutationObserver fallback for browsers without dialog.beforetoggle.
    for(const dialog of opened.slice(0,-1))dialog.close();
    const active=opened.at(-1)?.id;
    document.body.dataset.panelOpen=String(Boolean(active));
    for(const [button,id]of Object.entries(panels))this.$(button)?.setAttribute('aria-expanded',String(active===id));
  }
  consumeScene(scene){
    if(!scene||scene.revision<this.sceneRevision)return;
    this.sceneRevision=scene.revision;
    this.$('hud-clock-state').hidden=!scene.simulation?.paused;
    if(scene.combat_view)this.consumePlayer(scene.combat_view);
    else this.updateVitals(scene.economy?.vitals,false);
  }
  consumePlayer(view){
    if(!view||view.revision<this.playerRevision)return;
    this.playerRevision=view.revision;
    const combat=Boolean(view.combat&&view.combat.status!=='village');
    this.updateVitals(view.vitals,combat);
    const progress=progressSummary(view.progress);
    this.$('hud-xp-row').hidden=!progress;
    if(progress){
      this.$('hud-xp-meter').max=progress.max;this.$('hud-xp-meter').value=progress.current;
      this.$('hud-xp-value').textContent=`${n.format(progress.current)} / ${n.format(progress.max)}`;
    }
    const points=view.development?.points;
    this.$('open-character').dataset.points=Number.isSafeInteger(points)&&points>0?String(points):'';
  }
  updateVitals(vitals,combat){
    const values=vitalSummary(vitals,combat);
    const hp=values.hp;
    this.$('hud-hp-value').textContent=hp?`${n.format(hp.current)} / ${n.format(hp.max)}`:'—';
    document.querySelector('.hud-hp').hidden=!hp;
    if(hp){
      document.querySelector('.health-track i').style.width=`${hp.ratio*100}%`;
      this.$('hud-health').textContent=`صحة المحرك ${hp.current} / ${hp.max}`;
    }
    for(const key of ['st','mp']){
      const value=values[key];
      this.$(`hud-${key}-row`).hidden=!value?.needed;
      if(!value)continue;
      this.$(`hud-${key}-meter`).max=value.max;this.$(`hud-${key}-meter`).value=value.current;
      this.$(`hud-${key}-value`).textContent=`${n.format(value.current)} / ${n.format(value.max)}`;
    }
  }
}
