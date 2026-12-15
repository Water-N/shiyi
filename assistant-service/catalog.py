"""Read-only public recipe snapshots. No user records or provider credentials."""
from pathlib import Path
import hashlib
import json
import math

def load_catalog(path: str):
    try:
        source=Path(path)
        if source.stat().st_size > 4_000_000: return None
        raw=source.read_bytes()
        payload=json.loads(raw)
        expected={'version','sourceCommit','recipeCount','foodCount','nutritionBasis','priceBasis','sources','ingredients','recipes','plans'}
        if set(payload)!=expected or not isinstance(payload['recipes'],list) or not 1<=len(payload['recipes'])<=5000: return None
        if len(payload['recipes'])!=payload['recipeCount']: return None
        refs={r['key']:r for r in payload['ingredients']}
        if len(refs)!=len(payload['ingredients']): return None
        recipe_keys={'id','name','category','minutes','mealKinds','ingredients','nutrition','cost','allergens','steps','sourceURL','sourceTitle','isCompleteMeal'}
        all_recipes=payload['recipes']+payload['plans']
        if len({r['id'] for r in all_recipes})!=len(all_recipes): return None
        for r in all_recipes:
            if set(r)!=recipe_keys or not r['name'] or not r['ingredients'] or not r['steps']: return None
            if set(r['nutrition'])!={'energy','protein','carbs','fat'} or any(type(v) is not int or v<0 for v in r['nutrition'].values()): return None
            if r['nutrition']['energy']<=0 or not math.isfinite(r['cost']) or r['cost']<0: return None
            for part in r['ingredients']:
                if set(part)!={'key','grams'} or part['key'] not in refs or not math.isfinite(part['grams']) or not 0<part['grams']<=2000:return None
        return raw, '"'+hashlib.sha256(raw).hexdigest()+'"'
    except (OSError,ValueError,TypeError,KeyError):
        return None
