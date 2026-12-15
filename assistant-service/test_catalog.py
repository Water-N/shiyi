import http.client
import json
from pathlib import Path
import tempfile
import threading
import unittest

from catalog import load_catalog
from server import AssistantServer, Config

ROOT=Path(__file__).resolve().parents[1]
CATALOG=ROOT/'Shiyi/RecipeCatalog.json'

class CatalogTests(unittest.TestCase):
    def test_all_published_recipes_recompute_from_referenced_ingredients(self):
        payload=json.loads(CATALOG.read_text(encoding='utf-8'))
        self.assertEqual(payload['recipeCount'],115)
        self.assertEqual(len(payload['plans']),115)
        refs={r['key']:r for r in payload['ingredients']}
        foods={r['id']:r for r in json.loads((ROOT/'Shiyi/FoodCatalog.json').read_text(encoding='utf-8'))['foods']}
        self.assertEqual(len(foods),7793)
        for ref in refs.values():
            self.assertEqual(ref['per100g'],foods[ref['fdcID']]['nutrition'])
            self.assertTrue(ref['priceBasis'])
        for recipe in payload['recipes']+payload['plans']:
            for key in ('energy','protein','carbs','fat'):
                expected=round(sum(refs[p['key']]['per100g'][key]*p['grams']/100 for p in recipe['ingredients']))
                self.assertEqual(recipe['nutrition'][key],expected,(recipe['name'],key))
            expected=round(sum(refs[p['key']]['pricePerKg']*p['grams']/1000 for p in recipe['ingredients']),2)
            self.assertEqual(recipe['cost'],expected)
            self.assertTrue(recipe['sourceURL'].startswith('https://github.com/Anduin2017/HowToCook/blob/'))
            keys={p['key'] for p in recipe['ingredients']}
            instructions=''.join(recipe['steps'])
            if 'noodles' not in keys:
                self.assertNotIn('面条',instructions,recipe['name'])
            if 'oil' not in keys:
                self.assertNotIn('清单中的油',instructions,recipe['name'])

    def test_bad_or_private_files_are_never_published_as_catalog(self):
        self.assertIsNone(load_catalog('does-not-exist'))
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/'invalid.json'
            path.write_text('{"AI_API_KEY":"private-test-key"}')
            self.assertIsNone(load_catalog(str(path)))
            payload=json.loads(CATALOG.read_text(encoding='utf-8'))
            payload['recipes'][0]['nutrition']['protein']=-1
            path.write_text(json.dumps(payload))
            self.assertIsNone(load_catalog(str(path)))

    def test_catalog_is_public_cacheable_and_does_not_use_ai_quota(self):
        gateway=AssistantServer(Config(token='test-operator-secret-long',port=0,catalog_path=str(CATALOG)))
        thread=threading.Thread(target=gateway.serve_forever,daemon=True)
        thread.start()
        try:
            connection=http.client.HTTPConnection('127.0.0.1',gateway.server_port,timeout=3)
            connection.request('GET','/catalog')
            response=connection.getresponse()
            self.assertEqual(response.status,200)
            data=response.read()
            self.assertEqual(json.loads(data)['recipeCount'],115)
            self.assertNotIn(b'test-operator-secret-long',data)
            etag=response.getheader('ETag')
            self.assertIn('public',response.getheader('Cache-Control'))
            connection.close()
            second=http.client.HTTPConnection('127.0.0.1',gateway.server_port,timeout=3)
            second.request('GET','/catalog',headers={'If-None-Match':etag})
            response=second.getresponse()
            self.assertEqual(response.status,304)
            self.assertEqual(response.read(),b'')
            second.close()
            self.assertEqual(gateway.usage.database.execute('SELECT COUNT(*) FROM usage').fetchone()[0],0)
        finally:
            gateway.shutdown();gateway.server_close();thread.join()
