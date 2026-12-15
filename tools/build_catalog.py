"""Build fully attributed recipe/nutrient snapshots from verified USDA CSV and reference formulas.

Sources are pinned and cached under .validation. No AI-estimated nutrient numbers are used.
The emitted FoodCatalog is CC0 data; adapted HowToCook formulas retain source links.
"""
from __future__ import annotations
import csv, hashlib, json, math, re, sys, urllib.parse
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'data'))
from catalog_formulas import INGREDIENTS, FORMULAS, COMMON_FOOD_NAMES

def build():
    cache=ROOT/'.validation/usda'
    raw={int(r['fdc_id']):r for r in csv.DictReader((cache/'food.csv').open(encoding='utf-8-sig'))}
    values={}
    wanted={1008:'energy',1003:'protein',1005:'carbs',1004:'fat'}
    for r in csv.DictReader((cache/'food_nutrient.csv').open(encoding='utf-8-sig')):
        nutrient=int(r['nutrient_id'])
        if nutrient in wanted and r['amount']:
            values.setdefault(int(r['fdc_id']),{})[wanted[nutrient]]=float(r['amount'])
    complete={i:n for i,n in values.items() if set(n)==set(wanted.values()) and all(math.isfinite(v) and v>=0 for v in n.values())}
    foods=[]
    localized={v[1]:v[0]+('（生）' if 'raw' in raw[v[1]]['description'].lower() and not any(state in v[0] for state in ('生','干')) else '') for v in INGREDIENTS.values()}
    localized.update(COMMON_FOOD_NAMES)
    for ident,n in sorted(complete.items()):
        foods.append(dict(id=ident,name=localized.get(ident,raw[ident]['description']),originalName=raw[ident]['description'],localized=ident in localized,nutrition=n))
    reference={}
    for key,(name,ident,price,basis) in INGREDIENTS.items():
        assert ident in complete,(key,ident)
        reference[key]=dict(key=key,name=name,fdcID=ident,originalName=raw[ident]['description'],per100g=complete[ident],pricePerKg=price,priceBasis=basis+f'；计算参数：{price:g}元/公斤')
    source_root=ROOT/'.validation/howtocook'
    source=json.loads((source_root/'tree.json').read_text(encoding='utf-8'))
    source_paths={Path(v['path']).stem:v['path'] for v in source['files'] if '/template/' not in v['path']}
    allergy_keys={'egg':['egg'],'milk':['milk','yogurt'],'soy':['soy','soybeans','tofu','oil'],'wheat':['flour','noodles','soy'],'fish':['carp','salmon'],'shellfish':['shrimp'],'nuts':['peanut']}
    def nutrition(parts):
        return {key:round(sum(reference[p['key']]['per100g'][key]*p['grams']/100 for p in parts)) for key in wanted.values()}
    def cost(parts):return round(sum(reference[p['key']]['pricePerKg']*p['grams']/1000 for p in parts),2)
    def allergens(parts):return sorted(a for a,keys in allergy_keys.items() if any(p['key'] in keys for p in parts))
    def steps(method,note,parts):
        keys={p['key'] for p in parts}
        meat=next((reference[k]['name'] for k in ('pork','belly','beef','chicken','thigh','carp','salmon','shrimp') if k in keys),None)
        greens=[reference[p['key']]['name'] for p in parts if p['key'] in {'tomato','cabbage','broccoli','cauliflower','carrot','onion','eggplant','pepper','cucumber','radish','spinach','lettuce','bokchoy','celery','greenbeans','sprouts','mushroom','shiitake','oyster','enoki','lotus','wintermelon','bittermelon','zucchini','yam','pumpkin'}]
        names='、'.join(reference[p['key']]['name'] for p in parts if p['key'] not in {'oil','soy','salt','sugar','water','starch','vinegar'})
        prep=f'按清单称量本次的食材：{names}。生熟食材分别处理，蔬菜洗净。'
        if method in {'meat','stir'}:
            middle='肉类切成薄片或小块，鸡蛋打散；先用清单中的油将肉、蛋做至中心全熟，再放入蔬菜炒熟。淀粉如有列出，用少量水调开后加入。'
        elif method=='egg':middle='鸡蛋打散，用清单中的油炒至完全凝固后盛出；蔬菜炒熟后再放回鸡蛋拌匀。'
        elif method=='beans':middle='四季豆去筋切段，先煮至完全熟透、没有生硬感，再用清单中的油与蒜炒匀。不要以短时快炒代替煮熟。'
        elif method=='veg':middle='将根茎、菌菇和较硬的菜梗先煮熟或炒熟，再放入易熟的叶菜；使用清单中的油，避免额外随手加油。'
        elif method=='cold':middle='黄瓜等可生食蔬菜洗净；豆腐、菌菇等必须先加热至熟透，再与清单中的调味料拌匀。及时食用。'
        elif method in {'braise','stew'}:middle='肉类如有列出，先煎炒或煮至全熟，再加水焖炖；较难煮软的肉与根茎先下锅，易熟蔬菜随后加入，炖至食材软熟。'
        elif method=='steam':middle='食材切成适合蒸制的大小，放进耐热容器。蒸至中心完全熟透；鸡蛋必须完全凝固，鱼虾肉不再透明。'
        elif method=='pan':middle='用清单中的油小火煎制，必要时翻面并盖盖；肉和蛋都应煎至中心全熟，不以表面上色代替熟透。'
        elif method=='stuff':middle='猪肉剁细，与清单中的调味料拌匀后摊薄或酿入蔬菜。蒸至馅心完全熟透，较厚肉馅需要更长时间。'
        elif method=='chickencold':middle='鸡肉先在锅中充分煮熟，确认中心熟透后再冷却切丝或切块，与洗净的配菜和调味料拌匀。不要使用生鸡肉的砧板处理熟食。'
        elif method in {'rice','beansrice','riceplain'}:middle='大米按米种及锅具说明煮熟、焖透；肉、蛋、蔬菜分别做熟后再搭配或合炒。生米重量是本页营养计算的依据，不把同重熟饭替代生米。'
        elif method=='noodles':middle='面条按包装说明煮至无干芯，肉蛋和蔬菜另行做至全熟，再与面条及清单中的调味料拌匀。汤面按清单加入饮用水。'
        elif method=='dumpling':middle='面粉和水制成面皮，肉菜处理成馅后包好。水烧开后下饺子，煮至面皮熟透、肉馅中心完全熟透。'
        elif method=='filledpan':middle='面粉和水和成面团，肉菜处理成馅后包入面皮，压成薄饼。用清单中的油小火分面煎熟，确认肉馅中心完全熟透。'
        elif method=='pancake':middle=('将泡软的燕麦与清单中的牛奶、蛋液拌匀。' if 'oats' in keys else '用清单中的面粉和水和成面团，静置片刻后擀薄。')+'用清单中的油小火分面煎至无生面。'+('含鸡蛋的饼须加热至中心完全凝固。' if 'egg' in keys else '')
        elif method=='steamflour':middle='按面粉和酵母产品说明和面、发酵并整形；在蒸具中蒸至熟透。发酵等待时间另计。'
        elif method=='boilegg':middle='鸡蛋在锅中水煮至蛋白、蛋黄完全凝固。不要把带壳鸡蛋放进微波炉，也不要加热密闭容器。'
        elif method=='porridge':middle='谷物淘洗后按清单加入水或奶，煮开后小火煮至软熟，注意搅拌防溢。清单中的鸡蛋另行做至全熟后搭配。'
        elif method=='shrimp':middle='虾肉处理干净后放入煮开的水中，加热至虾肉中心完全不透明，再加入清单中的调味料。'
        elif method=='boil':middle='将主料放入水中煮至完全熟透。营养按本页可食部重量核算，玉米芯、果皮等不可食部分不计入。'
        else:middle='将根茎和菌菇先煮熟，肉片如有列出需分散煮至全熟，蛋液最后淋入并煮至完全凝固。淀粉用水调开后加入。'
        # Tailor actions to the actual ingredient list; do not ask a beginner to add unlisted foods.
        if method in {'meat','stir'}:
            actions=[]
            if meat:actions.append(f'{meat}切薄片或小块，用清单中的油做至中心全熟')
            if 'egg' in keys:actions.append('鸡蛋打散并炒至完全凝固')
            if greens:actions.append('将'+ '、'.join(greens)+'洗净切好并炒熟，再与已做熟的食材合炒')
            middle='；'.join(actions)+'。'+('淀粉用清单内的少量水调开后加入。' if 'starch' in keys else '')
        elif method=='egg':
            middle=('先将'+meat+'炒至全熟。' if meat else '')+'鸡蛋打散，用清单中的油小火炒至完全凝固。'+('将'+ '、'.join(greens)+'炒熟后与鸡蛋合炒。' if greens else '')
        elif method=='cold':
            cooked=[reference[k]['name'] for k in ('tofu','enoki','shiitake','mushroom') if k in keys]
            middle=('将'+ '、'.join(cooked)+'充分煮熟，再冷却沥水。' if cooked else '')+'可生食的蔬菜洗净切好，按清单中的调味料拌匀，现拌现吃。'
        elif method in {'braise','stew'}:
            middle=(f'先将{meat}煎炒或煮至中心全熟，再加水焖炖至软熟。' if meat else '将清单中的主料切成便于熟透的小块，加水焖至软熟。')+('较难煮软的根茎先放，易熟蔬菜随后加入。' if greens else '')
        elif method=='steam':
            middle='将主料放进适合蒸制的耐热容器。'+('蛋液与清单中的水搅匀后过筛，蒸至蛋白蛋黄完全凝固。' if 'egg' in keys else (f'{meat}切小块，与配料一起蒸至中心完全熟透，鱼虾肉不再透明。' if meat else '蒸至主料软熟、筷子能够轻松穿透。'))
        elif method=='pan':
            middle=('用清单中的油小火煎制，适时翻面。' if 'oil' in keys else '不另外加油，小火煎制并适时翻面。')+(f'{meat}须煎至中心全熟。' if meat else '')+('鸡蛋须加热至蛋白和蛋黄完全凝固。' if 'egg' in keys else '')+('豆腐煎至两面定型并热透。' if 'tofu' in keys else '')
        elif method=='riceplain':middle='米洗净后，按米种与锅具说明加水煮熟、焖透。清单按生米重量计算，不将同重熟饭替代生米。'
        elif method in {'rice','beansrice'}:
            middle='先按米种和锅具说明将清单中的生米煮熟。'+(f'{meat}另行做至中心全熟。' if meat else '')+('鸡蛋炒至完全凝固。' if 'egg' in keys else '')+('蔬菜分别炒熟后，与熟饭搭配或合炒。' if greens else '')
        elif method=='onepotrice':middle='将生米洗净，与切好的鱼肉和蔬菜放入支持炊饭的电饭煲，按设备说明加入适量水完成程序。出锅前确认鱼肉中心全熟。'
        elif method=='noodles':
            middle='面条按包装说明煮至无干芯。'+(f'{meat}另行做至中心全熟。' if meat else '')+('鸡蛋做至完全凝固。' if 'egg' in keys else '')+('蔬菜炒熟后，与面条及清单中的调味料搭配。' if greens else '将煮好的面条与清单中的调味料拌匀。')
        elif method=='porridge':
            middle='谷物按包装说明加水或清单中的奶煮开，小火煮至软熟，搅拌防溢。'+('鸡蛋另行做至全熟后搭配食用。' if 'egg' in keys else '')
        elif method=='soup':
            middle=('将'+ '、'.join(greens)+'先煮熟。' if greens else '将水煮开。')+(f'{meat}切薄片后分散下锅，煮至全熟。' if meat else '')+('豆腐加热至熟透。' if 'tofu' in keys else '')+('蛋液淋入汤中，煮至完全凝固。' if 'egg' in keys else '')+('淀粉用清单内的少量水调开后加入。' if 'starch' in keys else '')
        finish='按清单中的调味料用量完成调味。' if keys & {'soy','salt','sugar','vinegar','chili','blackpepper','cumin'} else '按本页一人份清单盛盘，不额外添加清单外配料。'
        return [prep,note,middle,finish+'这里是一人份参考配方；实际加料、留汤或剩油会改变营养，请按实际吃下的份量记录。']
    recipes=[]
    for row in FORMULAS:
        original,category,minutes,method,formula,note,*rename=row
        assert original in source_paths,original
        name=rename[0] if rename else original
        parts=[dict(key=key,grams=float(amount)) for key,amount in (p.split(':') for p in formula.split())]
        if any(p['key']=='starch' for p in parts) and not any(p['key']=='water' for p in parts):
            parts.append(dict(key='water',grams=20.0))
        for p in parts: assert p['key'] in reference and 0<p['grams']<=2000
        ident='recipe-'+hashlib.sha1(name.encode()).hexdigest()[:16]
        path=source_paths[original]
        source_url='https://github.com/Anduin2017/HowToCook/blob/'+source['commit']+'/'+urllib.parse.quote(path,safe='/')
        kinds=['早餐','加餐'] if category=='早餐' else ['午餐','晚餐']
        if name in {'小米粥','米粥'}:kinds=['早餐','午餐','晚餐']
        recipe=dict(id=ident,name=name,category=category,minutes=minutes,mealKinds=kinds,ingredients=parts,nutrition=nutrition(parts),cost=cost(parts),allergens=allergens(parts),steps=steps(method,note,parts),sourceURL=source_url,sourceTitle=original,isCompleteMeal=False)
        recipes.append(recipe)
    assert len({r['id'] for r in recipes})==len(recipes)
    # Daily plans use real, separately calculated compositions; these do not inflate recipe counts.
    plans=[]
    cereal={'rice','flour','noodles','vermicelli','oats','corn','sweetpotato','potato','millet'}
    proteins={'egg','chicken','thigh','pork','belly','beef','tofu','shrimp','carp','salmon','soybeans','redbeans'}
    produce={'tomato','cabbage','broccoli','cauliflower','carrot','onion','eggplant','pepper','cucumber','radish','spinach','lettuce','bokchoy','celery','greenbeans','sprouts','mushroom','shiitake','oyster','enoki','lotus','wintermelon','bittermelon','zucchini','yam','pumpkin','banana','apple'}
    for recipe in recipes:
        parts=[p.copy() for p in recipe['ingredients']]
        additions=[]
        breakfast='早餐' in recipe['mealKinds'] and '午餐' not in recipe['mealKinds']
        if not any(p['key'] in cereal and p['grams']>=35 for p in parts):
            key,grams=('oats',45) if breakfast else ('rice',75)
            additions.append(dict(key=key,grams=grams))
        if not any(p['key'] in proteins and p['grams']>=70 for p in parts):
            additions.append(dict(key='egg' if breakfast else 'tofu',grams=100 if breakfast else 180))
        if sum(p['grams'] for p in parts if p['key'] in produce)<120:
            additions.append(dict(key='apple' if breakfast else 'bokchoy',grams=120 if breakfast else 180))
        parts.extend(additions)
        combined={}
        for part in parts: combined[part['key']]=combined.get(part['key'],0)+part['grams']
        parts=[dict(key=key,grams=grams) for key,grams in combined.items()]
        names=[reference[p['key']]['name'].split('（')[0] for p in additions]
        plan={**recipe,'id':'plan-'+recipe['id'],'name':recipe['name']+(' · 配'+ '、'.join(names) if names else ' · 一餐搭配'),'ingredients':parts,'nutrition':nutrition(parts),'cost':cost(parts),'allergens':allergens(parts),'minutes':max(recipe['minutes'],30 if any(p['key']=='rice' for p in additions) else 20 if additions else 0),'isCompleteMeal':True,'steps':recipe['steps']+[('另外搭配：'+ '；'.join(f"{reference[p['key']]['name']} {p['grams']:g}克，米/燕麦煮熟、豆腐和蛋充分做熟、蔬菜焯熟、水果洗净" for p in additions)) if additions else '清单已包含本餐的搭配食材。']}
        plans.append(plan)
    metadata=dict(version='2026-12-10.3',sourceCommit=source['commit'],recipeCount=len(recipes),foodCount=len(foods),nutritionBasis='USDA FoodData Central SR Legacy，按食宜一人份可食部生重配方汇总；并非实验室检测值。',priceBasis='按公开地区监测价与明确标注的采购预算计算；跨地区、日期和部位会有差异，不代表商家报价。',sources=[dict(title='HowToCook · The Unlicense',url='https://github.com/Anduin2017/HowToCook/blob/'+source['commit']+'/LICENSE'),dict(title='USDA FoodData Central · CC0',url='https://fdc.nal.usda.gov/api-guide/'),dict(title='烟台2026-12-03零售监测',url='https://www.yantai.gov.cn/col/col43963/art/2026/art_9e411dee90f34adfb5dea3d471e14926.html'),dict(title='武汉2026-08-31至09-06零售监测',url='https://sw.wuhan.gov.cn/zfxxgk/fdzdgknr/sjfb/jgjczb/202609/t20260911_2846915.shtml'),dict(title='淮北中瑞2026-12-09批发参考',url='https://futures.stockstar.com/IG2026120900019366.shtml')])
    output=ROOT/'Shiyi'
    for filename,payload in [('RecipeCatalog.json',dict(**metadata,ingredients=list(reference.values()),recipes=recipes,plans=plans)),('FoodCatalog.json',dict(version='USDA-SR-Legacy-2018',foods=foods))]:
        (output/filename).write_text(json.dumps(payload,ensure_ascii=False,separators=(',',':'))+'\n',encoding='utf-8')
    # DataSources.txt also covers weather. Keep all existing notices intact.
    print(json.dumps(dict(recipes=len(recipes),balanced_plans=len(plans),foods=len(foods),ingredient_references=len(reference),source_documents=len(source_paths)),ensure_ascii=False))

if __name__=='__main__':build()
