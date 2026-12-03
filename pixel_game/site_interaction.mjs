import {htmlText as esc} from './market.mjs';

export const SITE_SERVICES=Object.freeze({
  market:{role:'ساحة البيع والشراء ولقاء أهل القرية.',actions:[['buy','شراء من العروض المحلية'],['sell','عرض موادك للبيع'],['bag','الحقيبة والاستراحة']]},
  bakery:{role:'يحوّل الخباز القمح إلى خبز بعمل ومواد وأجور محدودة.',actions:[['work','العمل في المخبز'],['buy','شراء الخبز المتاح']]},
  home:{role:'منزل القرية ومكان للاستراحة. لا توجد خدمة بناء أو تملك مساكن في هذه النسخة.',actions:[['bag','الاحتياجات والاستراحة']]},
  farm:{role:'تزرع نورا المحاصيل وتستقبل الإمدادات الفعلية. لا عقد زراعة للاعب مسجل هنا حاليًا.',actions:[['buy','العروض الزراعية المتاحة'],['bag','المواد التي تحملها']]},
  well:{role:'يمد البئر سلسلة الزراعة بالماء، وينقله العاملون عبر طرق فعلية. لا خدمة سحب ماء للاعب مسجلة حاليًا.',actions:[]},
  iron_mine:{role:'مصدر خام محدود، بمعاول وأجور حقيقية. ناتج التعدين للمنجم ويُشترى بعرض محلي.',actions:[['work','ابدأ عقد التعدين'],['buy','شراء الخام المنتج'],['sell','عروضك المحلية']]},
  smithy:{role:'يصنع الحداد مشغولات من خام الحديد والفحم. أودع المواد المملوكة في عقد الورشة، ثم اشتر الناتج. الإصلاح يحتاج مادة وأداة أو حدادًا حاضرًا.',actions:[['work','الإيداع والصناعة'],['buy','شراء المشغولات'],['repair','المعدات والإصلاح']]},
  charcoal_kiln:{role:'يشتري عامل الفحم الخشب ويحمله ويستهلكه لإنتاج الفحم. لا عقد لاعب مسجل هنا حاليًا.',actions:[['buy','شراء الفحم المنتج'],['sell','عرض موادك محليًا']]},
  lumberyard:{role:'قطع أخشاب من أشجار محدودة بأداة وأجر ممولين، دون إعادة ملء خفية.',actions:[['work','العمل في قطع الأخشاب'],['buy','شراء الخشب المنتج']]},
});

export function siteReady(scene,site,point){
  return Boolean(scene&&site&&point&&!scene.player_travel&&!scene.navigation?.pending&&!scene.player_activity
    &&scene.location_id===site.id&&Math.hypot(point.x-site.x,point.y-site.y)<=64);
}

export class SitePanel{
  constructor(getScene,getPoint,arrive,openService){
    this.getScene=getScene;this.getPoint=getPoint;this.arrive=arrive;this.openService=openService;
    this.dialog=document.getElementById('site-dialog');this.site=null;
    document.getElementById('close-site').onclick=()=>this.dialog.close();
    document.getElementById('site-actions').onclick=event=>{
      const button=event.target.closest('button[data-site-service]');
      if(button&&!button.disabled&&siteReady(this.getScene(),this.site,this.getPoint())){
        this.dialog.close();this.openService(button.dataset.siteService);
      }
    };
  }
  open(site){
    this.site=site;this.render();this.dialog.showModal();
    if(!siteReady(this.getScene(),site,this.getPoint()))this.arrive(site.id);
  }
  render(){
    if(!this.site)return;
    const scene=this.getScene(),definition=SITE_SERVICES[this.site.id]??{role:'موقع من عالم القرية.',actions:[]};
    document.getElementById('site-title').textContent=this.site.name;
    document.getElementById('site-role').textContent=definition.role;
    const ready=siteReady(scene,this.site,this.getPoint());
    document.getElementById('site-status').textContent=ready?'الحضور مؤكد؛ يراجع المحرك المخزون والأجر والمدخلات عند كل فعل.':
      scene?.player_activity?'أكمل نشاطك الحالي أولًا.':`بانتظار الوصول الفعلي إلى ${this.site.name}${scene?.simulation.paused?' · استأنف الزمن لإكمال الطريق':''}.`;
    document.getElementById('site-actions').innerHTML=definition.actions.map(([id,label])=>
      `<button data-site-service="${esc(id)}"${ready?'':' disabled'}>${esc(label)}</button>`).join('')||'<p>الدور موضح أعلاه؛ لا خدمة لاعب متاحة هنا حاليًا.</p>';
  }
}
