#!/usr/bin/env python3
"""Bulk-upload activity photos to Supabase Storage and link them to activities.

Uses ONLY the public anon key plus an ADMIN user's own login (RLS decides what
is allowed). The service-role key is never needed or used.

File naming: <activity-slug>.jpg|jpeg|png|webp   e.g. communication-01.jpg
(see tools/activity_manifest.csv for all 321 slugs).

  pip install pillow requests
  python3 tools/import_activity_images.py ./photos            # dry run
  python3 tools/import_activity_images.py ./photos --apply    # upload + link

Each image is centre-cropped to a square, resized to 720px and re-encoded as
JPEG (quality 80), which keeps it well under the bucket's 1 MB limit.
Existing activities, ids, translations, favourites and progress are untouched:
only activities.image_path is updated.
"""
import argparse, getpass, io, os, sys
import requests
from PIL import Image, ImageOps

URL = os.environ.get('SUPABASE_URL', 'https://uatppfqdxzuwxmtpogmq.supabase.co')
KEY = os.environ.get('SUPABASE_ANON_KEY', 'sb_publishable_EFcDTkpSAWpGJ5pcDt-J7w_qp6__NvI')
EXTS = {'.jpg', '.jpeg', '.png', '.webp'}
SIZE = 720


def prepare(path):
    im = ImageOps.exif_transpose(Image.open(path)).convert('RGB')
    im = ImageOps.fit(im, (SIZE, SIZE), Image.LANCZOS, centering=(0.5, 0.4))
    buf = io.BytesIO()
    im.save(buf, 'JPEG', quality=80, optimize=True, progressive=True)
    return buf.getvalue()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('folder')
    ap.add_argument('--apply', action='store_true')
    ap.add_argument('--email')
    ap.add_argument('--overwrite', action='store_true', help='also replace activities that already have image_path')
    a = ap.parse_args()

    files = {}
    for f in sorted(os.listdir(a.folder)):
        stem, ext = os.path.splitext(f)
        if ext.lower() in EXTS:
            files[stem.strip().lower()] = os.path.join(a.folder, f)
    if not files:
        sys.exit('No images found.')

    H = {'apikey': KEY}
    email = a.email or input('Admin email: ')
    r = requests.post(f'{URL}/auth/v1/token?grant_type=password', headers=H,
                      json={'email': email, 'password': getpass.getpass('Password: ')})
    if r.status_code != 200:
        sys.exit(f'Login failed: {r.text}')
    H['Authorization'] = 'Bearer ' + r.json()['access_token']

    rows = requests.get(f'{URL}/rest/v1/activities?select=id,slug,image_path&limit=1000', headers=H).json()
    by_slug = {x['slug']: x for x in rows}
    unknown = [s for s in files if s not in by_slug]
    todo = [(s, by_slug[s]) for s in files if s in by_slug and (a.overwrite or not by_slug[s]['image_path'])]
    missing = [s for s, x in by_slug.items() if s not in files and not x['image_path']]
    print(f'{len(files)} files | {len(todo)} to upload | {len(unknown)} unknown names | {len(missing)} activities still without photo')
    for s in unknown:
        print('  unknown file name (no such activity):', s)
    if not a.apply:
        print('Dry run. Re-run with --apply to upload.')
        return

    ok = 0
    for s, row in todo:
        data = prepare(files[s])
        obj = f'{s}.jpg'
        up = requests.post(f'{URL}/storage/v1/object/activity-images/{obj}', data=data,
                           headers={**H, 'Content-Type': 'image/jpeg', 'x-upsert': 'true', 'Cache-Control': 'max-age=31536000'})
        if up.status_code not in (200, 201):
            print('  upload failed', s, up.text)
            continue
        pr = requests.patch(f'{URL}/rest/v1/activities?id=eq.{row["id"]}', headers={**H, 'Content-Type': 'application/json', 'Prefer': 'return=minimal'},
                            json={'image_path': f'activity-images/{obj}'})
        if pr.status_code >= 300:
            print('  link failed', s, pr.text)
            continue
        ok += 1
        print('  ok', s, f'{len(data)//1024} KB')
    print(f'Done: {ok}/{len(todo)} linked.')


if __name__ == '__main__':
    main()
