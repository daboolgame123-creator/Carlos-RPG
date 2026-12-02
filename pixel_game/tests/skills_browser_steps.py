"""Extra assertions within the existing real Chrome progression flow."""
import json
import uuid


class SkillsChecks:
    def __init__(self,page,world,view,until,out):
        self.page=page;self.world=world;self.view=view;self.until=until;self.out=out
        self.result={'real_progression_session':True}

    def open(self):
        self.page.locator('#open-skills').click()
        self.until(lambda:self.page.locator('[data-skill]').count()==15 and not self.page.locator('#skill-feedback').inner_text().startswith('جار'))

    def initial(self):
        page=self.page;self.until(lambda:bool(self.view.get('skills')))
        page.locator('#world').focus();page.keyboard.press('KeyK')
        self.until(lambda:page.locator('[data-skill]').count()==15)
        assert page.locator('.skill-edge').count()==12
        assert page.locator('[data-practice]').count()==0
        assert self.view['skills']['points']==0 and self.view['skills']['acquired']==[]
        assert self.view['skills']['survival']=={'level':1,'xp':0}
        assert page.locator('[data-skill][data-state="available"]').count()==0
        for ident in ('forge','hunt','treasure'):
            page.locator(f'[data-skill="{ident}"]').click()
            assert page.locator('#skill-acquire').is_disabled()
            assert page.locator('#skill-reason').inner_text()
        page.keyboard.press('KeyC');assert page.locator('#character-dialog').is_hidden()
        page.screenshot(path=str(self.out/'09b-skills-initial.png'))
        page.keyboard.press('KeyK');assert page.locator('#skills-dialog').is_hidden()
        self.result.update(initial_points=0,initial_mastery_from_practice=True,nodes=15,links=12,no_manual_practice=True)

    def earned(self):
        page=self.page;view=self.view
        assert view['progress']['level']==2 and view['skills']['points']==2
        assert view['development']['points']==3
        self.open();page.locator('[data-skill="arms"]').click()
        self.until(lambda:page.locator('#skill-acquire').is_enabled())
        before=view['gear']['effective']['damage'];requests=[]
        def intercept(route):
            body=route.request.post_data_json
            if body.get('action')!='skill_acquire':route.continue_();return
            requests.append(body);response=route.fetch()
            if len(requests)==1:route.abort('failed')
            else:route.fulfill(response=response)
        page.route('**/api/control',intercept)
        page.locator('#skill-acquire').click()
        self.until(lambda:'arms' in view['skills']['acquired'] and not page.locator('#skill-acquire').inner_text().startswith('جار'))
        page.unroute('**/api/control',intercept)
        assert len(requests)==2 and requests[0]==requests[1]
        assert view['skills']['points']==1 and view['development']['points']==3
        assert view['gear']['effective']['damage']>before
        token=page.locator('meta[name="carlos-read-token"]').get_attribute('content')
        origin=page.url.rstrip('/')
        def hostile(payload):
            return page.request.post(origin+'/api/control',headers={'X-Carlos-Read':token},data={
                'command_id':'hostile-skill-'+uuid.uuid4().hex,**payload}).status
        assert hostile({'action':'skill_acquire','skill_id':'arms','expected_spent':1})==409
        assert hostile({'action':'skill_acquire','skill_id':'forge','expected_spent':1})==409
        assert hostile({'action':'skill_acquire','skill_id':'gather','expected_spent':1,'points':7})==400
        page.locator('[data-skill="gather"]').click();self.until(lambda:page.locator('#skill-acquire').is_enabled())
        page.locator('#skill-acquire').click();self.until(lambda:view['skills']['points']==0)
        assert set(view['skills']['acquired'])=={'arms','gather'}
        assert view['development']['points']==3
        self.until(lambda:not page.locator('#skill-feedback').inner_text().startswith('جار'))
        page.screenshot(path=str(self.out/'09b-skills-earned.png'))
        page.set_viewport_size({'width':390,'height':844})
        page.locator('[data-skill-branch-nav="survival"]').click()
        page.locator('[data-skill="rations"]').click()
        assert page.locator('#skill-acquire').is_disabled()
        assert page.locator('#skills-dialog').evaluate('(e)=>e.scrollWidth<=e.clientWidth+1')
        page.screenshot(path=str(self.out/'09b-skills-mobile.png'))
        page.locator('#skill-back').click()
        assert page.evaluate('document.activeElement.dataset.skill')=='rations'
        page.set_viewport_size({'width':1440,'height':900})
        page.locator('#close-skills').click()
        self.result.update(earned_points=2,spent=2,acquired=['arms','gather'],attribute_points_untouched=3,
                           engine_damage_before=before,engine_damage_after=view['gear']['effective']['damage'],
                           lost_ack_same_payload=True,hostile_and_duplicate_rejected=True,mobile_width=390)

    def finish(self,chrome):
        assert self.view['skills']['points']==0 and set(self.view['skills']['acquired'])=={'arms','gather'}
        self.open()
        assert self.page.locator('[data-skill="arms"]').get_attribute('data-state')=='acquired'
        assert self.page.locator('[data-skill="gather"]').get_attribute('data-state')=='acquired'
        self.page.locator('#close-skills').click()
        self.result.update(chrome=chrome,reload_preserved_skills=True,attribute_points_after_allocation=self.view['development']['points'])
        (self.out/'09b-chrome.json').write_text(json.dumps(self.result,indent=2),encoding='utf8')
        print(json.dumps(self.result),flush=True)
