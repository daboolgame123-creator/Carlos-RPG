"""PIXEL-09B: finite skill choices from real character levels and practice.

The prototype supplies layout/icons, never points, mastery or authority.
"""
from collections.abc import Mapping

POINTS_PER_LEVEL = 2
DOMAINS = {'combat': 'القتال', 'craft': 'المهن', 'survival': 'الاستكشاف والبقاء'}


def node(domain, row, lane, name, cost, requires=(), mastery=0, benefit='', system='', class_id=None):
    return dict(domain=domain,row=row,lane=lane,name=name,cost=cost,requires=requires,
                mastery=mastery,benefit=benefit,system=system,class_id=class_id)


CATALOG = {
    'arms': node('combat',0,0,'إتقان الأسلحة',1,benefit='يزيد ضرر السلاح الأساسي ٥٪، دون اللكم أو تغيير قدرات الفئة.'),
    'combo': node('combat',1,0,'ضربة متتابعة',2,('arms',),2,system='لم يُنفذ نظام الضربات المركبة؛ لا يمكن إنفاق النقاط عليه.'),
    'dodge': node('combat',1,1,'خطوة مراوغة',1,('arms',),benefit='تخفض تكلفة مراوغة الرامي من ٢٥ إلى ٢٢ نقطة تحمل.',class_id='ranger'),
    'rune': node('combat',2,0,'نبضة سحرية',3,('combo',),4,system='لم يُنفذ مسار إطلاق قدرات المهارات؛ قدرة الساحر الحالية محفوظة.'),
    'guard': node('combat',2,1,'صدّ محسوب',2,('arms',),3,benefit='تخفض تكلفة الصد الناجح للمحارب من ١٤ إلى ١٠ نقاط تحمل.',class_id='warrior'),
    'tools': node('craft',0,0,'أساسيات الحرفة',1,benefit='يرفع إتقان الخبز المكتسب لكل عمل مكتمل من ٢٠ إلى ٢٥، دون تغيير الأجر أو المنتج.'),
    'forge': node('craft',1,0,'حدادة ميدانية',1,('tools',),system='صناعة الأسلحة ليست منفذة في اللعبة الحالية.'),
    'trade': node('craft',1,1,'فطنة تاجر',1,('tools',),system='المقارنة المحلية متاحة أصلًا؛ لا توجد فائدة إضافية منفذة لشرائها.'),
    'repair': node('craft',2,0,'صيانة متقنة',2,('tools',),3,benefit='يقل تلف السلاح من ٢ إلى ١ والدرع من ٣ إلى ٢، وتزداد فرصة الإصلاح الذاتي ١٠ نقاط مئوية بحد ٩٢٪.'),
    'deal': node('craft',2,1,'صفقة رابحة',2,('trade',),4,system='لا توجد رسوم صفقات فعلية لتخفيضها؛ الأسعار والملكية محفوظة.'),
    'gather': node('survival',0,0,'تدبير الموارد',1,benefit='يزيد تخفيف الجوع للطعام المملوك من ٣٥ إلى ٣٨. وعند توفر مصدر غذاء بري حقيقي يقل زمن البحث من ٦٠ إلى ٤٨ ثانية.'),
    'hunt': node('survival',1,0,'تعقّب الطرائد',2,('gather',),2,system='نظام الصيد وآثار الطرائد غير منفذ.'),
    'traces': node('survival',1,1,'قراءة الآثار',1,('gather',),system='لا يوجد نظام آثار مستقل؛ أطلس الطرق الحالي متاح دون شراء هذه المهارة.'),
    'rations': node('survival',2,0,'مؤونة الطريق',2,('gather',),3,benefit='يرفع تخفيف الجوع من الطعام المملوك المستهلك من ٣٥ إلى ٤٢؛ لا يمنح طعامًا.'),
    'treasure': node('survival',2,1,'حاسة الكنوز',3,('traces',),4,system='نظام الكنوز والأدلة المؤدية إليها غير منفذ.'),
}


def has(profile, ident):
    return ident in profile.get('skills', {}).get('acquired', ())


def enable(profile):
    if 'skills' not in profile:
        if not {'armory','durability','development','combat'} <= set(profile):
            raise ValueError('Skills require authoritative character equipment')
        profile['skills'] = dict(version=1,points=(profile['level']-1)*POINTS_PER_LEVEL,
                                 acquired=[],survival={'level':1,'xp':0})


def level_gained(profile):
    if 'skills' in profile:
        profile['skills']['points'] += POINTS_PER_LEVEL


def survival_practiced(profile):
    if not profile or 'skills' not in profile:
        return
    track=profile['skills']['survival']
    if track['level'] == 10:
        return
    track['xp'] += 1
    if track['xp'] >= track['level']+1:
        track['xp']=0;track['level']+=1


def mastery(profile, domain, *, class_id=None):
    if domain=='combat':
        return profile['development']['combat'][class_id or profile['combat']['class_id']]['level']
    if domain=='craft':
        return profile['development']['baker']['level']
    return profile['skills']['survival']['level']


def ready(state, who):
    from .market import _seller_present
    p=state['rpg_profiles'][who]
    return ('skills' in p and p['combat']['status']=='village' and p['vitals']['hp']['current']>0
            and _seller_present(state,who,state['entities'][who]['location_id']))


def system_reason(state, who, ident):
    spec=CATALOG[ident];p=state['rpg_profiles'][who]
    if spec['system']:
        return spec['system']
    if ident=='tools':
        from .pixel_progression import BAKER_RECIPE
        if BAKER_RECIPE not in state['production_recipes']:
            return 'وصفة عمل الخبز الفعلية غير مسجلة في هذا العالم.'
    if ident=='repair' and 'durability' not in p:
        return 'نظام المتانة غير مهيأ.'
    if ident in ('gather','rations') and who not in state['player_needs']:
        return 'حاجات اللاعب والبحث عن الغذاء غير مهيأة في هذا العالم.'
    return ''


def requirements(state, who, ident):
    p=state['rpg_profiles'][who];spec=CATALOG[ident];s=p['skills']
    rows=[dict(kind='skill',id=req,met=has(p,req),label=CATALOG[req]['name']) for req in spec['requires']]
    if spec['mastery']:
        value=mastery(p,spec['domain'],class_id=spec['class_id'])
        rows.append(dict(kind='mastery',met=value>=spec['mastery'],current=value,required=spec['mastery'],label='الإتقان الفعلي'))
    if spec['class_id']:
        from .pixel_combat import CLASSES
        rows.append(dict(kind='class',met=p['combat']['class_id']==spec['class_id'],label='الفئة: '+CLASSES[spec['class_id']]['name']))
    reason=system_reason(state,who,ident)
    rows.append(dict(kind='system',met=not reason,label=reason or 'الأثر منفذ في المحرك'))
    rows.append(dict(kind='points',met=s['points']>=spec['cost'],current=s['points'],required=spec['cost'],label='نقاط المهارات'))
    rows.append(dict(kind='presence',met=ready(state,who),label='وجود متفرغ في القرية'))
    return rows


def acquire(state, who, ident, expected_spent):
    if (type(ident) is not str or ident not in CATALOG or type(expected_spent) is not int
            or 'skills' not in state['rpg_profiles'][who]):
        raise ValueError('Invalid skill command')
    p=state['rpg_profiles'][who];s=p['skills']
    spent=sum(CATALOG[i]['cost'] for i in s['acquired'])
    if has(p,ident) or spent!=expected_spent or any(not row['met'] for row in requirements(state,who,ident)):
        raise ValueError('Skill already acquired, unavailable, unmet or stale')
    s['points']-=CATALOG[ident]['cost'];s['acquired'].append(ident)


def weapon_damage(profile, damage, family):
    return (damage*105+99)//100 if has(profile,'arms') and family!='unarmed' else damage


def apply_stats(profile, kind, result):
    if kind=='ranger' and has(profile,'dodge'):
        result['utility_cost']-=3
    if kind=='warrior' and has(profile,'guard'):
        result['block_cost']=10
    return result


def validate(profile):
    if 'skills' not in profile:
        return
    s=profile['skills']
    if (not isinstance(s,Mapping) or set(s)!={'version','points','acquired','survival'}
            or type(s['version']) is not int or s['version']!=1
            or not {'armory','durability','development','combat'} <= set(profile)
            or type(s['points']) is not int or s['points']<0
            or not isinstance(s['acquired'],(list,tuple)) or len(s['acquired'])>7
            or any(type(i) is not str or i not in CATALOG or CATALOG[i]['system'] for i in s['acquired'])
            or len(set(s['acquired']))!=len(s['acquired'])
            or s['points']+sum(CATALOG[i]['cost'] for i in s['acquired'])!=(profile['level']-1)*POINTS_PER_LEVEL):
        raise ValueError('Invalid independent skill budget or ownership')
    track=s['survival']
    if (not isinstance(track,Mapping) or set(track)!={'level','xp'}
            or type(track['level']) is not int or not 1<=track['level']<=10
            or type(track['xp']) is not int or not 0<=track['xp']<(track['level']+1 if track['level']<10 else 1)):
        raise ValueError('Invalid real survival practice')
    seen=set()
    for ident in s['acquired']:
        spec=CATALOG[ident]
        if (not set(spec['requires'])<=seen or spec['mastery'] and spec['mastery']>mastery(profile,spec['domain'],class_id=spec['class_id'])):
            raise ValueError('Invalid skill prerequisites or recorded mastery')
        seen.add(ident)


def view(state, who):
    p=state['rpg_profiles'][who]
    if 'skills' not in p:
        return None
    s=p['skills'];rows=[]
    for ident,spec in CATALOG.items():
        req=requirements(state,who,ident);owned=has(p,ident)
        if owned:
            req=[r for r in req if r['kind']!='presence']
            for r in req:
                if r['kind']=='points':r.update(met=True,current=spec['cost'],label='التكلفة المدفوعة')
        rows.append(dict(spec,id=ident,requires=list(spec['requires']),requirements=req,
                         status='acquired' if owned else 'available' if all(r['met'] for r in req) else 'locked',
                         active=owned and (not spec['class_id'] or p['combat']['class_id']==spec['class_id']),
                         reason='؛ '.join(r['label'] for r in req if not r['met'])))
    return dict(format='carlos-skills-v1',points=s['points'],spent=sum(CATALOG[i]['cost'] for i in s['acquired']),
                earned=(p['level']-1)*POINTS_PER_LEVEL,points_per_level=POINTS_PER_LEVEL,
                acquired=list(s['acquired']),domains=dict(DOMAINS),items=rows,
                mastery={d:mastery(p,d) for d in DOMAINS},survival=dict(s['survival']),
                survival_goal=s['survival']['level']+1 if s['survival']['level']<10 else 0,
                can_acquire=ready(state,who))
