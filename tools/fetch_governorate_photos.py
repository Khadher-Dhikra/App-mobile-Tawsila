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
    'tunis': ['Sidi Bou Said street', 'Medina of Tunis', 'Carthage Antonine Baths'],
    'ariana': ['Ariana Tunisia city', 'La Soukra Tunisia', 'Ariana Governorate'],
    'ben_arous': ['Boukornine Hammam Lif', 'Hammam Lif beach', 'Ben Arous Tunisia'],
    'manouba': ['Tebourba Tunisia', 'Manouba Tunisia', 'Manouba Governorate'],
    'nabeul': ['Hammamet medina beach', 'Kelibia fort', 'Nabeul Tunisia'],
    'zaghouan': ['Zaghouan Water Temple', 'Zaghouan Tunisia'],
    'bizerte': ['Bizerte old port', 'Bizerte Tunisia', 'Ghar El Melh'],
    'beja': ['Testour mosque', 'Béja Tunisia', 'Dougga Roman theatre'],
    'jendouba': ['Bulla Regia', 'Tabarka Genoese fort', 'Ain Draham forest'],
    'le_kef': ['Kasbah Le Kef', 'Le Kef Tunisia', 'Dahmani Tunisia'],
    'siliana': ['Makthar ruins', 'Siliana Tunisia', 'Kesra Tunisia'],
    'sousse': ['Ribat of Sousse', 'Sousse medina', 'Port El Kantaoui'],
    'monastir': ['Ribat of Monastir', 'Mausoleum of Habib Bourguiba', 'Monastir Tunisia'],
    'mahdia': ['Amphitheatre of El Jem', 'Mahdia Tunisia port', 'Skifa el Kahla Mahdia'],
    'sfax': ['Medina of Sfax', 'Sfax Tunisia', 'Kerkennah islands'],
    'kairouan': ['Great Mosque of Kairouan', 'Aghlabid Basins Kairouan', 'Kairouan Tunisia'],
    'kasserine': ['Sbeitla temples', 'Sbeitla Roman ruins', 'Kasserine Tunisia'],
    'sidi_bouzid': ['Sidi Bouzid Tunisia', 'Meknassy Tunisia', 'Sidi Bouzid Governorate'],
    'gabes': ['Matmata troglodyte', 'Gabes oasis', 'Chenini Gabes'],
    'medenine': ['Djerba Houmt Souk', 'Djerba Erriadh', 'Zarzis Tunisia'],
    'tataouine': ['Ksar Ouled Soltane', 'Chenini Tataouine', 'Ksar Hadada'],
    'gafsa': ['Gafsa Roman baths', 'Metlaoui Lezard Rouge', 'Gafsa Tunisia'],
    'tozeur': ['Chott el Djerid', 'Tamerza canyon', 'Tozeur medina'],
    'kebili': ['Douz Sahara dunes', 'Douz camel Tunisia', 'Kebili Tunisia'],
}

# Titres à écarter (cartes, drapeaux, logos…).
BAD_WORDS = ('map', 'carte', 'flag', 'logo', 'coat of arms', 'blason', 'locator',
             'svg', 'diagram', 'poster', 'stamp', 'portrait')


def get(url):
    """GET avec nouvelles tentatives si Wikimedia répond 429 (trop de requêtes)."""
    req = urllib.request.Request(url, headers={'User-Agent': UA})
    for attempt in range(6):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return r.read()
        except urllib.error.HTTPError as e:
            if e.code not in (429, 503) or attempt == 5:
                raise
            wait = int(e.headers.get('Retry-After') or 0) or 15 * (attempt + 1)
            print(f'   … limite atteinte, nouvelle tentative dans {wait}s')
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
        title = p.get('title', '').lower()
        if any(b in title for b in BAD_WORDS):
            continue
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
        for line in open(credits_path, encoding='utf-8'):
            if line.startswith('- **'):
                credits[line[4:line.index('**', 4)]] = line.rstrip('\n')
    failed = []
    for i, gid in enumerate(ids):
        if i:
            time.sleep(4)  # évite le blocage 429
        target = os.path.join(OUT, f'{gid}.jpg')
        backup = os.path.join(BACKUP, f'{gid}.jpg')
        if os.path.exists(target) and not os.path.exists(backup):
            shutil.copy(target, backup)
        try:
            hit = None
            for q in QUERIES[gid]:
                hit = search(q)
                if hit:
                    break
            if not hit:
                failed.append(gid)
                print(f'✗ {gid} : aucune photo paysage trouvée (illustration conservée)')
                continue
            save(get(hit['url']), target)
            credits[gid] = (f"- **{gid}** — [{hit['title']}]({hit['page']}) — "
                            f"{hit['author']} — {hit['license']}")
            print(f"✓ {gid} : {hit['title']} ({hit['license']})")
        except Exception as e:  # noqa: BLE001
            failed.append(gid)
            print(f'✗ {gid} : {e}')
    lines = ['# Crédits photographiques (Wikimedia Commons)', ''] + [
        credits[k] for k in QUERIES if k in credits]
    open(credits_path, 'w', encoding='utf-8').write('\n'.join(lines) + '\n')
    print(f'\nCrédits : {credits_path}')
    if failed:
        print('À traiter manuellement :', ', '.join(failed))
        sys.exit(1)


if __name__ == '__main__':
    main()
