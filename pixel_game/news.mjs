import {simulationTime} from './bridge.mjs';
import {htmlText as esc, itemName} from './market.mjs';

export const canReadBoard = (player, board, notices,previous=false) =>
  Array.isArray(notices) && Math.hypot(player.x-board.x,player.y-board.y)<=(previous?46:34);

export function activeNotices(rows){
  return rows.filter(row=>row.kind==='available'||row.kind==='restocked'||(row.kind==='work'&&row.active));
}

function copy(row){
  const item=row.resource==='food'?'الخبز':itemName(row.resource);
  const buy='افتح قسم الشراء في الحقيبة للاطلاع على العرض.';
  switch(row.kind){
  case 'available':
    return ['shop',`يتوفر ${item} لدى ${row.seller}`,'السلعة معروضة للبيع.',buy];
  case 'restocked':
    return ['supply',`عاد ${item} إلى بسطة ${row.seller}`,'يمكن شراء السلعة مجددًا.',buy];
  case 'depleted':
    return ['supply',`نفد عرض ${item} لدى ${row.seller}`,'لا يمكن شراء السلعة من هذا العرض الآن.',
      'راجع اللوحة عندما يظهر عرض جديد.',row.reason==='sold_out'?'بيعت كل وحدات العرض.':
        row.reason==='stock_empty'?'أصبح المخزون الذي يغذي العرض فارغًا.':''];
  case 'price':
    return ['trade',`تغيّر سعر ${item} لدى ${row.seller}`,
      `سعر الوحدة في العرض الجديد ${row.price} نحاسية، وكان ${row.before}.`,buy];
  case 'work':
    return row.active
      ? ['work','فرصة عمل في المخبز',
        `ينتج العقد ${row.quantity} خبز خلال ${row.duration} ثانية. الأجر المتفق عليه ${row.wage} نحاسية.`,
        'توجّه إلى المخبز وافتح تبويب الورشة والعمل.']
      : ['work','انتهت فرصة العمل في المخبز','العقد المعلن غير متاح حاليًا.','راجع اللوحة لفرص أخرى.'];
  case 'production':
    return ['work','اكتمل عملك في المخبز',`أُضيف إلى مخزون الورشة ${row.quantity} خبز.`,
      'اطّلع على إيصال العمل في تبويب الورشة والعمل.'];
  }
}

export function noticeMarkup(row,siteName){
  const [icon,title,impact,action,reason]=copy(row);
  return `<article class="news-letter" data-news-kind="${row.kind}"${row.kind==='work'? ` data-active="${row.active}"`:''}>
    <h3><img src="/news-art/${icon}.png" width="32" height="32" alt=""><span>${esc(title)}</span></h3>
    <small>${esc(siteName)} · <bdi>${esc(simulationTime(row.at))}</bdi></small>
    <p>${esc(impact)}</p>
    ${reason?`<p>${esc(reason)}</p>`:''}
    <p class="news-action">${esc(action)}</p>
  </article>`;
}

export class NewsPanel{
  constructor(){
    this.dialog=document.getElementById('news-dialog');
    this.content=document.getElementById('news-letters');
    this.tabs=this.dialog.querySelectorAll('[data-news-tab]');
    this.activeOnly=false;
    this.signature=null;
    for(const button of this.tabs) button.onclick=()=>{
      this.activeOnly=button.dataset.newsTab==='active';
      this.render();
    };
    document.getElementById('close-news').onclick=()=>this.dialog.close();
  }
  update(rows,sites){
    this.rows=rows;
    this.sites=sites;
    if(!this.dialog.open)return;
    if(!Array.isArray(rows)){this.dialog.close();return;}
    this.render();
  }
  open(){
    if(!Array.isArray(this.rows))return;
    this.render();
    this.dialog.showModal();
  }
  render(){
    const rows=this.activeOnly?activeNotices(this.rows):this.rows;
    const signature=JSON.stringify(rows);
    for(const button of this.tabs)button.setAttribute('aria-pressed',
      String((button.dataset.newsTab==='active')===this.activeOnly));
    if(signature===this.signature)return;
    this.signature=signature;
    this.content.innerHTML=rows.length
      ? rows.map(row=>noticeMarkup(row,this.sites.find(site=>site.id===row.site_id)?.name??'عين الصفا')).join('')
      : '<p class="news-empty">لا إعلانات في هذا القسم الآن.</p>';
  }
}
