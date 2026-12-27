#!/usr/bin/env python3
# fetches a song's cover and timed lyrics, for the player in the film.
# python3 song.py "beginners luck" "niko b"
# lyrics come from lrclib.net, where the app gets them too. the cover comes from apple's public search, or deezer's.
# both belong to whoever made them, so they're kept in build/song, which git ignores.
import json, os, re, sys, urllib.parse, urllib.request
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'build', 'song')

def get(url, **q):
    if q: url += '?' + urllib.parse.urlencode(q)
    with urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'potassium-film'}), timeout=30) as r: return r.read()
def plain(s): return re.sub(r'[^a-z0-9 ]', '', re.sub(r'\(.*?\)|\[.*?\]', '', s.lower())).strip()
def same(title, artist, t, a): return plain(t) == plain(title) and plain(artist) in plain(a)

def lyrics(title, artist):
    hits = json.loads(get('https://lrclib.net/api/search', track_name=title, artist_name=artist))
    hits = [h for h in hits if h.get('syncedLyrics') and same(title, artist, h['trackName'], h['artistName'])]
    if not hits: raise LookupError('no timed lyrics for that song')
    return hits[0]

def cover(title, artist):
    "a picture's address, the biggest there is, and the song it's for"
    why = []
    try:
        for h in json.loads(get('https://itunes.apple.com/search', term=artist + ' ' + title, entity='song', limit=25))['results']:
            if same(title, artist, h['trackName'], h['artistName']):
                return re.sub(r'/\d+x\d+bb', '/1500x1500bb', h['artworkUrl100']), h['trackName'], h['artistName'], h['trackTimeMillis'] / 1000
        why.append('apple: not found')
    except OSError as e: why.append('apple: %s' % e)
    try:
        for h in json.loads(get('https://api.deezer.com/search', q=artist + ' ' + title))['data']:
            if same(title, artist, h['title'], h['artist']['name']): return h['album']['cover_xl'], h['title'], h['artist']['name'], h['duration']
        why.append('deezer: not found')
    except OSError as e: why.append('deezer: %s' % e)
    raise LookupError('no cover. ' + ', '.join(why))

def main():
    if len(sys.argv) != 3: sys.exit('usage: song.py "title" "artist"')
    title, artist = sys.argv[1:]; os.makedirs(OUT, exist_ok=True); bad = []; about = {'title': title, 'artist': artist}
    try:
        url, t, a, n = cover(title, artist); about.update(title=t, artist=a, length=n, cover=url)
        open(os.path.join(OUT, 'cover.jpg'), 'wb').write(get(url)); print('cover:', url)
    except (OSError, LookupError) as e: bad.append(str(e))
    try:
        l = lyrics(title, artist); about.setdefault('length', l['duration'])
        open(os.path.join(OUT, 'lyrics.lrc'), 'w').write(l['syncedLyrics']); print('lyrics: %d timed lines, lrclib id %s' % (l['syncedLyrics'].count('\n') + 1, l['id']))
    except (OSError, LookupError) as e: bad.append('lyrics: %s' % e)
    json.dump(about, open(os.path.join(OUT, 'about.json'), 'w'), indent=1)
    if bad: sys.exit('\n'.join(bad))
if __name__ == '__main__': main()
