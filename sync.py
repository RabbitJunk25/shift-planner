# Copies the web app into the iOS app: python3 sync.py path/to/index.html
import sys,re
s=open(sys.argv[1]).read()
def r(a,b):
    global s
    assert s.count(a)==1,(s.count(a),a);s=s.replace(a,b)
r('<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Figtree:wght@400;500;600;700;800&family=Unbounded:wght@600&display=swap">',
"<style>@font-face{font-family:Figtree;font-weight:300 900;src:url(figtree.woff2) format('woff2')}@font-face{font-family:Unbounded;font-weight:200 900;src:url(unbounded.woff2) format('woff2')}</style>")
s=re.sub(r'<link rel="(preconnect|manifest|icon|apple-touch-icon)"[^>]*>\n?','',s)
r("if('serviceWorker' in navigator)navigator.serviceWorker.register('sw.js').catch(()=>{}); // lets the app open without a connection\n",'')
assert 'googleapis' not in s and 'sw.js' not in s
open('App/Web/index.html','w').write(s)
