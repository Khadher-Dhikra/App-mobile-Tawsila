#!/usr/bin/env python3
"""Remplace les illustrations par de vraies photographies sous licence libre
(Wikimedia Commons), une par gouvernorat, et génère ATTRIBUTIONS.md.

    pip install pillow          # conseillé (recadrage 1200x750)
    python3 tools/fetch_governorate_photos.py
    python3 tools/fetch_governorate_photos.py --only sousse,sfax

Les illustrations d'origine sont sauvegardées dans tools/illustrations/
(restaurables avec --restore). Vérifiez chaque photo et sa licence avant
publication : les crédits sont listés dans assets/images/governorates/ATTRIBUTIONS.md.
"""
import argparse
import io
import json
import os
import shutil
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
OUT = os.path.join(ROOT, 'assets', 'images', 'governorates')
BACKUP = os.path.join(ROOT, 'tools', 'illustrations')
API = 'https://commons.wikimedia.org/w/api.php'
UA = 'TawsilaStudentProject/1.0 (academic MVP; contact: equipe Tawsila)'

# Sujet emblématique de chaque gouvernorat (requête Commons).
QUERIES = {
    'tunis': 'Sidi Bou Said street',
    'ariana': 'Ariana Tunisia',
    'ben_arous': 'Boukornine Hammam Lif',
    'manouba': 'Tebourba Tunisia',
    'nabeul': 'Hammamet medina beach',
    'zaghouan': 'Zaghouan Water Temple',
    'bizerte': 'Bizerte old port',
    'beja': 'Béja Tunisia',
    'jendouba': 'Bulla Regia',
    'le_kef': 'Kasbah Le Kef',
    'siliana': 'Makthar Tunisia',
    'sousse': 'Ribat of Sousse',
    'monastir': 'Ribat of Monastir',
    'mahdia': 'Amphitheatre of El Jem',
    'sfax': 'Medina of Sfax',
    'kairouan': 'Great Mosque of Kairouan',
    'kasserine': 'Sbeitla temples',
    'sidi_bouzid': 'Sidi Bouzid',
    'gabes': 'Matmata troglodyte',
    'medenine': 'Djerba Houmt Souk',
    'tataouine': 'Ksar Ouled Soltane',
    'gafsa': 'Tamerza oasis',
    'tozeur': 'Chott el Djerid',
    'kebili': 'Douz Sahara dunes',
}


def get(url):
    for attempt in range(8):
        req = urllib.request.Request(url, headers={'User-Agent': UA})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code != 429 or attempt == 7:
                raise
            try:
                wait = int(e.headers.get('Retry-After') or 0)
            except ValueError:
                wait = 0
            wait = max(wait, 20 * (attempt + 1))
            print(f'   429 : attente de {wait} s puis nouvel essai...')
            time.sleep(wait)


def search(query):
    params = {
        'action': 'query', 'format': 'json', 'generator': 'search',
        'gsrsearch': f'{query} filetype:bitmap', 'gsrnamespace': '6', 'gsrlimit': '10',
        'prop': 'imageinfo', 'iiprop': 'url|size|extmetadata', 'iiurlwidth': '1400',
    }
    data = json.loads(get(API + '?' + urllib.parse.urlencode(params)))
    pages = sorted(data.get('query', {}).get('pages', {}).values(), key=lambda p: p.get('index', 99))
    for p in pages:
        info = (p.get('imageinfo') or [{}])[0]
        w, h = info.get('width', 0), info.get('height', 0)
        if w >= 900 and w > h * 1.15 and info.get('thumburl'):
            meta = info.get('extmetadata', {})
            strip = lambda k: urllib.parse.unquote(
                __import__('re').sub('<[^>]+>', '', meta.get(k, {}).get('value', ''))).strip()
            return {
                'title': p['title'], 'url': info['thumburl'], 'page': info.get('descriptionurl', ''),
                'author': strip('Artist') or 'Inconnu', 'license': strip('LicenseShortName') or '?',
            }
    return None


def save(raw, path):
    try:
        from PIL import Image
        im = Image.open(io.BytesIO(raw)).convert('RGB')
        tw, th = 1200, 750
        scale = max(tw / im.width, th / im.height)
        im = im.resize((int(im.width * scale) + 1, int(im.height * scale) + 1), Image.LANCZOS)
        left, top = (im.width - tw) // 2, (im.height - th) // 2
        im.crop((left, top, left + tw, top + th)).save(path, quality=85, optimize=True, progressive=True)
    except ImportError:
        open(path, 'wb').write(raw)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--only', help='identifiants séparés par des virgules')
    ap.add_argument('--restore', action='store_true', help='restaurer les illustrations')
    a = ap.parse_args()

    if a.restore:
        for f in os.listdir(BACKUP):
            shutil.copy(os.path.join(BACKUP, f), os.path.join(OUT, f))
        print('Illustrations restaurées.')
        return

    os.makedirs(BACKUP, exist_ok=True)
    ids = a.only.split(',') if a.only else list(QUERIES)
    credits_path = os.path.join(OUT, 'ATTRIBUTIONS.md')
    credits = {}
    if os.path.exists(credits_path):
        for ln in open(credits_path, encoding='utf-8'):
            if ln.startswith('- **'):
                credits[ln[4:ln.index('**', 4)]] = ln.rstrip('\n')
    failed = []
    for gid in ids:
        target = os.path.join(OUT, f'{gid}.jpg')
        backup = os.path.join(BACKUP, f'{gid}.jpg')
        if os.path.exists(target) and not os.path.exists(backup):
            shutil.copy(target, backup)
        try:
            hit = search(QUERIES[gid])
            if not hit:
                failed.append(gid)
                print(f'✗ {gid} : aucune photo paysage trouvée (illustration conservée)')
                continue
            save(get(hit['url']), target)
            credits[gid] = f"- **{gid}** — [{hit['title']}]({hit['page']}) — {hit['author']} — {hit['license']}"
            print(f"✓ {gid} : {hit['title']} ({hit['license']})")
            time.sleep(4)
        except Exception as e:  # noqa: BLE001
            failed.append(gid)
            print(f'✗ {gid} : {e}')
    ordered = [credits[g] for g in QUERIES if g in credits]
    lines = ['# Crédits photographiques (Wikimedia Commons)', ''] + ordered
    open(credits_path, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
    print(f'\nCrédits : {credits_path}')
    if failed:
        print('À traiter manuellement :', ', '.join(failed))
        sys.exit(1)


if __name__ == '__main__':
    main()
