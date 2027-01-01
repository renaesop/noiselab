"""Check GitHub Pages offline. Use --sync-text to update the alternate sitemap."""
import argparse
from html import unescape
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urljoin, urlsplit
from xml.etree import ElementTree

SITE = "https://renaesop.github.io/noiselab/"
ROOT = Path("docs")
STORE = "https://apps.apple.com/app/id6852619992"
LANGS = {"en", "zh-Hans", "zh-Hant", "ja"}


class Page(HTMLParser):
    def __init__(self, path):
        super().__init__()
        self.tags = []
        self.source = path.read_text(encoding="utf-8")
        self.feed(self.source)
        self.close()

    def handle_starttag(self, tag, attrs):
        self.tags.append((tag, dict(attrs)))

    def select(self, tag, **attrs):
        return [a for name, a in self.tags if name == tag and
                all(a.get(k) == v for k, v in attrs.items())]

    def one(self, tag, **attrs):
        hits = self.select(tag, **attrs)
        assert len(hits) == 1, (tag, attrs, len(hits))
        return hits[0]


def check_site(sync_text=False):
    entries = ElementTree.parse(ROOT / "sitemap.xml").findall(".//{*}loc")
    urls = {n.text for n in entries}
    pages = {}
    titles = set()
    for path in sorted(ROOT.rglob("index.html")):
        page = Page(path)
        url = page.one("link", rel="canonical")["href"]
        assert url.startswith(SITE) and url in urls, (path, url)
        assert url not in pages, url
        assert ROOT / urlsplit(url).path.removeprefix("/noiselab/") / "index.html" == path
        assert page.one("html")["lang"] in LANGS
        page.one("h1")
        page.one("title")
        if "/guides/" in url or "/tools/" in url:
            page.one("ol", itemtype="https://schema.org/BreadcrumbList")
            prefix = url.split("/tools/")[0].split("/guides/")[0] + "/"
            path = [prefix if prefix != SITE else SITE + "?lang=zh-Hans"]
            if not url.endswith("/guides/"):
                path.append(prefix + "guides/")
            assert [urljoin(url, a["href"]) for a in page.select("a", itemprop="item")] == path, url
            count = len(path) + 1
            assert len(page.select("li", itemprop="itemListElement", itemtype="https://schema.org/ListItem")) == count
            assert len(page.select("span", itemprop="name")) == count
            assert [int(a["content"]) for a in page.select("meta", itemprop="position")] == list(range(1, count+1))
        title = page.source.split("<title>")[1].split("</title>")[0]
        title = unescape(title)
        assert title and title not in titles, title
        assert len(title) <= 70, (url, "Title too long", len(title))
        if "/tools/" in url:
            assert page.one("meta", property="og:title")["content"] == title, url
        titles.add(title)
        if "location.replace" in page.source:
            assert url.endswith("?lang=zh-Hans") and "if (!location.search)" in page.source, url
        if "/privacy/" not in url:
            banner = page.one("meta", name="apple-itunes-app")
            assert banner["content"] == "app-id=" + STORE.split("/id")[-1], url
            assert page.source.index('name="apple-itunes-app"') < page.source.index("<nav>"), url
            assert page.one("meta", name="description")["content"], url
            assert page.one("meta", property="og:url")["content"] == url
            image = page.one("meta", property="og:image")["content"]
            assert image.startswith(SITE) and (ROOT / image[len(SITE):]).is_file(), url
            assert page.select("a", href=STORE), url
        pages[url] = page
    assert set(pages) == urls and len(pages) == len(entries)
    graph = {}
    for url, page in pages.items():
        alts = page.select("link", rel="alternate")
        links = {a["hreflang"]: a["href"] for a in alts}
        assert len(alts) == 5 and set(links) == LANGS | {"x-default"}, url
        assert links["x-default"] == links["en"]
        language = page.one("html")["lang"]
        assert links[language] == url
        for lang in LANGS:
            other = pages[links[lang]]
            assert other.one("html")["lang"] == lang
            assert other.one("link", rel="alternate", hreflang=language)["href"] == url
            assert urljoin(url, page.one("a", hreflang=lang)["href"]) == links[lang]
        graph[url] = set()
        for tag, attrs in page.tags:
            target = attrs.get("href") or attrs.get("src")
            if not target:
                continue
            href = urljoin(url, target)
            if urlsplit(href).netloc != urlsplit(SITE).netloc:
                continue
            assert href.startswith(SITE), href
            if href in urls:
                if tag == "a":
                    graph[url].add(href)
            else:
                assert (ROOT / urlsplit(href).path.removeprefix("/noiselab/")).is_file(), (url, href)
    for prefix in ("", "en/", "ja/", "zh-Hant/"):
        home = SITE + (prefix or "?lang=zh-Hans")
        tool = SITE + prefix + "tools/decibel-calculator/"
        guides = SITE + prefix + "guides/"
        assert tool in graph[home] and tool in graph[guides], home
        for topic in ("measure-noise-iphone/", "speaker-interference/"):
            assert guides + topic in graph[tool] and tool in graph[guides + topic], tool
        scope = SITE + prefix + "tools/spectrum-analyzer/"
        for referrer in (home, guides, tool, guides + "find-a-hum/", guides + "read-a-spectrum/"):
            assert scope in graph[referrer], referrer
        assert {guides + "find-a-hum/", guides + "read-a-spectrum/"} <= graph[scope]
        meter = SITE + prefix + "tools/decibel-meter/"
        demo = SITE + prefix + "tools/noise-map/"
        for referrer in (home, guides):
            assert {meter, demo} <= graph[referrer], referrer
        for referrer in (scope, guides + "negative-dbfs/", guides + "measure-noise-iphone/"):
            assert meter in graph[referrer] and referrer in graph[meter], referrer
        assert demo in graph[guides + "noise-map/"] and guides + "noise-map/" in graph[demo]
        assert demo in graph[meter] and meter in graph[demo]
        for url, scripts in [(scope, ["microphone", "spectrum"]), (meter, ["microphone", "meter"]),
                             (demo, ["noise-map"])]:
            page = pages[url]
            assert [s["src"] for s in page.select("script")] == [f"/noiselab/{s}.js" for s in scripts]
            assert all("defer" in s for s in page.select("script"))
            policy = page.one("meta", **{"http-equiv": "Content-Security-Policy"})["content"]
            assert "connect-src 'none'" in policy and "media-src 'none'" in policy
            if url != demo:
                assert "disabled" in page.one("button", id="microphone")
            else:
                assert not page.select("button", id="microphone")
    ElementTree.parse(ROOT / "neighborhood.svg")
    seen, pending = set(), [SITE+"en/"]
    while pending:
        url = pending.pop()
        if url not in seen:
            seen.add(url)
            pending.extend(graph[url] - seen)
    assert seen == urls, urls - seen
    text_map = ROOT / "sitemap.txt"
    plain_urls = "".join(node.text + "\n" for node in entries)
    if sync_text:
        text_map.write_text(plain_urls, encoding="utf-8")
    assert text_map.read_text(encoding="utf-8") == plain_urls, "Run check.py --sync-text"
    print(f"{len(seen)} pages, 4 languages, reciprocal alternates and internal links verified")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sync-text", action="store_true", help="Rebuild docs/sitemap.txt from sitemap.xml")
    check_site(parser.parse_args().sync_text)
