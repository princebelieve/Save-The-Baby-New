"""Apply progressive objective and blocker pressure once; preserve onboarding."""
import json
import math
import re
from pathlib import Path
REVISION=4
FIRST_BOOSTER_CASE=60
BOOSTER_CASE_INTERVAL=10

def tune(d):
    meta=d.setdefault('metadata',{})
    if int(meta.get('balance_revision',0))>=REVISION: return False
    level=int(d['level_id'])
    if level<=20:return False
    difficulty=str(d.get('difficulty','')).upper()
    # Raise the clear target in readable steps. Route and blocker goals are
    # left intact; scaling their display amount would create false objectives.
    target_factor={'EASY':1.10,'NORMAL':1.10,'MEDIUM':1.15,'HARD':1.25,
                   'VERY_HARD':1.25,'CRITICAL_CASE':1.25}.get(difficulty,1.10)
    objectives=d.get('objectives',[])
    for objective in objectives:
        if objective.get('type')=='COLLECT_ITEMS':
            old=int(meta.get('balance_base_objective_amount', objective.get('amount',0)))
            meta.setdefault('balance_base_objective_amount',old)
            objective['amount']=max(old, math.floor(old*target_factor+0.5))
            if objective['amount'] != old:
                d['description']=re.sub(
                    rf'(?i)(\b(?:collect|recover|gather)\s+){old}\b',
                    lambda match: match.group(1)+str(objective['amount']),
                    str(d.get('description','')))
            break
    # Ordinary blockers gain one visible hit. Special-only blockers retain
    # their authored health so their rule tests special creation and aiming,
    # not extra repeated damage. Tray-only and direct-match rules are intact.
    # This makes target matching and blocker routing compete for moves.
    previous={}
    for entry in meta.get('balance_reinforced_cells_revision_2',[]):
        previous[(int(entry['x']),int(entry['y']))]=int(entry['old_health'])
    changed=[]
    for obstacle in d.get('obstacles',{}).get('items',[]):
        if obstacle.get('inventory_only',False) or obstacle.get('requires_direct_match',False):
            continue
        cell=(int(obstacle['x']),int(obstacle['y']))
        old=previous.get(cell,int(obstacle.get('health',1)))
        if obstacle.get('requires_special',False):
            obstacle['health']=old
            continue
        obstacle['health']=old+1
        changed.append({'x':cell[0],'y':cell[1],'old_health':old,'new_health':old+1})
    milestone = level >= FIRST_BOOSTER_CASE and (level-FIRST_BOOSTER_CASE) % BOOSTER_CASE_INTERVAL == 0
    if milestone and d.get('obstacles',{}).get('items',[]):
        items=d['obstacles']['items']
        gate=next((item for item in items if item.get('inventory_only',False)),items[0])
        for key in ('requires_special','requires_direct_match','required_tile','after_clear'):
            gate.pop(key,None)
        gate['type']='lock'
        gate['health']=1
        gate['inventory_only']=True
        d['obstacles']['required_clears']=len(items)
        case_index=(level-FIRST_BOOSTER_CASE)//BOOSTER_CASE_INTERVAL
        meta['recommended_booster']=['rocket','bomb','thunder'][case_index%3]
        meta['scout_supply']=(level-100)%200==0
        notice='TRAY ONLY seal: use a Rocket, Bomb, or Thunder from the tray. Online connection required to use tray boosters.'
        description=str(d.get('description','')).strip()
        if not description.startswith('Critical Case:'):
            description='Critical Case: '+description
        if 'TRAY ONLY seal:' not in description:
            description += ' '+notice
        d['description']=description
        d['difficulty']='CRITICAL_CASE'
        d.setdefault('rewards',{})['coins']=int(json.loads(Path('configs/endless_progression.json').read_text()).get('coins_by_difficulty',{}).get('CRITICAL_CASE',80))
    meta['balance_revision']=REVISION
    meta['balance_reinforced_cells_revision_2']=changed
    meta['special_blocker_health_policy_revision']=REVISION
    return True
if __name__=='__main__':
    count=0
    for p in sorted(Path('levels').glob('level*.json')):
        d=json.loads(p.read_text())
        if tune(d):
            p.write_text(json.dumps(d,indent=2)+'\n');count+=1
    print('Progressively tuned',count,'levels; levels 1-20 preserved')
